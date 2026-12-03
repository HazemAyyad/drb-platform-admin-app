package com.application.doctorbike

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import com.thingclips.smart.android.user.api.ILoginCallback
import com.thingclips.smart.android.user.bean.User
import com.thingclips.smart.home.sdk.ThingHomeSdk
import com.thingclips.smart.home.sdk.bean.HomeBean
import com.thingclips.smart.home.sdk.callback.IThingHomeResultCallback
import com.thingclips.smart.sdk.api.IResultCallback
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

class SmartDeviceWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        Log.d(TAG, "onUpdate widgetIds=${appWidgetIds.joinToString()}")
        appWidgetIds.forEach { widgetId ->
            if (readWidgetData(context, widgetId) == null) {
                configurePendingWidget(context, widgetId, updateNow = false)
            }
            updateWidget(context, appWidgetManager, widgetId)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH_STATUS) {
            refreshDeviceStatus(context, intent)
            return
        }
        if (intent.action != ACTION_TOGGLE_SWITCH) return

        val index = intent.getIntExtra(EXTRA_SWITCH_INDEX, -1)
        val widgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        )
        val data = readWidgetData(context, widgetId) ?: legacyWidgetData(context) ?: return
        Log.d(
            TAG,
            "toggle widgetId=$widgetId deviceId=${data.optInt(KEY_DEVICE_ID)} index=$index",
        )
        val tuyaDeviceId = data.optString(KEY_TUYA_DEVICE_ID)
        val tuyaHomeId = data.optString(KEY_TUYA_HOME_ID)
        val switches = data.optJSONArray(KEY_SWITCHES) ?: JSONArray()
        val toggleAll = index == ALL_SWITCHES_INDEX
        if (switches.length() == 0 || tuyaDeviceId.isBlank()) return
        if (!toggleAll && index !in 0 until switches.length()) return

        val selectedItem = if (toggleAll) null else switches.optJSONObject(index)
        if (!toggleAll && selectedItem == null) return
        val anyActive = (0 until switches.length()).any {
            switches.optJSONObject(it)?.optBoolean("active", false) == true
        }
        val explicitTarget = if (intent.hasExtra(EXTRA_TARGET_STATE)) {
            intent.getBooleanExtra(EXTRA_TARGET_STATE, false)
        } else null
        val nextValue = SmartWidgetPresentation.desiredState(
            if (toggleAll) anyActive else selectedItem!!.optBoolean("active", false),
            explicitTarget,
        )
        val payload = JSONObject()
        if (toggleAll) {
            for (itemIndex in 0 until switches.length()) {
                val item = switches.optJSONObject(itemIndex) ?: continue
                val dpId = item.optString("dp_id")
                if (dpId.isNotBlank()) payload.put(dpId, nextValue)
            }
        } else {
            val dpId = selectedItem!!.optString("dp_id")
            if (dpId.isBlank()) return
            payload.put(dpId, nextValue)
        }
        if (payload.length() == 0) return
        val operationVersion = bumpActionVersion(widgetId)
        val pendingResult = goAsync()

        data.put(KEY_STATUS, "جاري التنفيذ...")
        data.put(KEY_STATE_CONFIRMED, false)
        saveWidgetData(context, widgetId, data)
        refreshWidget(context, widgetId)

        val countryCode = data.optString(KEY_TUYA_COUNTRY_CODE)
        val uid = data.optString(KEY_TUYA_UID)
        val password = data.optString(KEY_TUYA_PASSWORD)
        if (countryCode.isBlank() || uid.isBlank() || password.isBlank()) {
            publishToggle(
                context,
                tuyaDeviceId,
                tuyaHomeId,
                payload.toString(),
                nextValue,
                switches,
                if (toggleAll) null else index,
                widgetId,
                operationVersion,
                pendingResult::finish,
            )
            return
        }

        ThingHomeSdk.getUserInstance().loginOrRegisterWithUid(
            countryCode,
            uid,
            password,
            object : ILoginCallback {
                override fun onSuccess(user: User) {
                    Log.d(TAG, "Tuya login succeeded widgetId=$widgetId")
                    publishToggle(
                        context,
                        tuyaDeviceId,
                        tuyaHomeId,
                        payload.toString(),
                        nextValue,
                        switches,
                        if (toggleAll) null else index,
                        widgetId,
                        operationVersion,
                        pendingResult::finish,
                    )
                }

                override fun onError(code: String?, error: String?) {
                    Log.e(TAG, "Tuya login failed widgetId=$widgetId code=$code error=$error")
                    val current = readWidgetData(context, widgetId) ?: data
                    current.put(KEY_STATUS, "تعذر تسجيل Tuya")
                    current.put(KEY_STATE_CONFIRMED, false)
                    current.remove(KEY_REQUESTED_DPS)
                    saveWidgetData(context, widgetId, current)
                    refreshWidget(context, widgetId)
                    pendingResult.finish()
                }
            },
        )
    }

    private fun refreshDeviceStatus(context: Context, intent: Intent) {
        val widgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        )
        val data = readWidgetData(context, widgetId) ?: legacyWidgetData(context) ?: return
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return
        if (!refreshingWidgets.add(widgetId)) {
            if (intent.getBooleanExtra(EXTRA_VERIFY_COMMAND, false)) {
                pendingVerifications.add(widgetId)
            }
            return
        }

        val version = actionVersions[widgetId] ?: 0L
        val pending = goAsync()
        val finished = AtomicBoolean(false)
        val handler = Handler(Looper.getMainLooper())
        var timeout: Runnable? = null
        val finish = {
            if (finished.compareAndSet(false, true)) {
                timeout?.let { handler.removeCallbacks(it) }
                refreshingWidgets.remove(widgetId)
                refreshWidget(context, widgetId)
                pending.finish()
                if (pendingVerifications.remove(widgetId) &&
                    readWidgetData(context, widgetId) != null) {
                    requestStatusVerification(context, widgetId)
                }
            }
        }
        val fail = { message: String ->
            if (!finished.get()) {
                // A later toggle owns its status; never overwrite it with an
                // older refresh, or replace the last successful timestamp.
                if ((actionVersions[widgetId] ?: 0L) == version) {
                    readWidgetData(context, widgetId)?.let { current ->
                        current.put(KEY_STATUS, message)
                        current.put(KEY_STATE_CONFIRMED, false)
                        saveWidgetData(context, widgetId, current)
                    }
                }
                finish()
            }
        }
        timeout = Runnable { fail("انتهت مهلة التحديث") }
        handler.postDelayed(timeout, 9_000L)
        data.put(KEY_STATUS, "جاري تحديث الحالة...")
        data.put(KEY_STATE_CONFIRMED, false)
        saveWidgetData(context, widgetId, data)
        refreshWidget(context, widgetId)

        val deviceId = data.optString(KEY_TUYA_DEVICE_ID)
        val homeId = data.optString(KEY_TUYA_HOME_ID).toLongOrNull()
        if (deviceId.isBlank() || homeId == null || homeId <= 0L) {
            fail("أعد إضافة التطبيق المصغر لتحديث حالته")
            return
        }
        val fetch = fetch@{
            if (finished.get()) return@fetch
            val home = ThingHomeSdk.newHomeInstance(homeId)
            home.getHomeDetail(object : IThingHomeResultCallback {
                override fun onSuccess(bean: HomeBean) {
                    try {
                        if (finished.get()) return
                        if ((actionVersions[widgetId] ?: 0L) != version) {
                            finish()
                            return
                        }
                        // Read the fetched home, never the widget's saved state.
                        val device = (bean.deviceList.orEmpty() + bean.sharedDeviceList.orEmpty())
                            .firstOrNull { it.devId == deviceId }
                        if (device == null) {
                            fail("الجهاز غير موجود في المنزل")
                            return
                        }
                        val current = readWidgetData(context, widgetId)
                        if (current == null) {
                            finish()
                            return
                        }
                        val switches = current.optJSONArray(KEY_SWITCHES) ?: JSONArray()
                        if (device.isOnline == true) {
                            val values = (0 until switches.length()).map { index ->
                                val dpId = switches.optJSONObject(index)?.optString("dp_id")
                                SmartWidgetPresentation.switchBoolean(device.dps?.get(dpId))
                            }
                            if (values.any { it == null }) {
                                fail("تعذر قراءة حالة المفاتيح")
                                return
                            }
                            values.forEachIndexed { index, value ->
                                switches.optJSONObject(index)?.put("active", value)
                            }
                        }
                        val expectedJson = current.optJSONObject(KEY_REQUESTED_DPS)
                        val commandMatches = expectedJson == null ||
                            SmartWidgetPresentation.requestedStatesMatch(
                                expectedJson.keys().asSequence().associateWith {
                                    expectedJson.getBoolean(it)
                                },
                                device.dps.orEmpty(),
                            )
                        val online = device.isOnline == true
                        current.put(KEY_SWITCHES, switches)
                        current.put(KEY_STATE_CONFIRMED, online && commandMatches)
                        current.put(KEY_STATUS, when {
                            !online -> "غير متصل"
                            !commandMatches -> "لم يؤكد الجهاز تنفيذ الأمر"
                            else -> "متصل"
                        })
                        if (online) {
                            current.put(KEY_LAST_UPDATED_AT, System.currentTimeMillis())
                            current.remove(KEY_REQUESTED_DPS)
                        }
                        saveWidgetData(context, widgetId, current)
                        finish()
                    } catch (error: Exception) {
                        Log.e(TAG, "widget refresh failed widgetId=$widgetId", error)
                        fail("تعذر تحديث الحالة")
                    } finally {
                        home.onDestroy()
                    }
                }

                override fun onError(code: String?, error: String?) {
                    Log.e(TAG, "widget refresh failed widgetId=$widgetId code=$code error=$error")
                    home.onDestroy()
                    fail("تعذر تحديث الحالة")
                }
            })
        }
        val countryCode = data.optString(KEY_TUYA_COUNTRY_CODE)
        val uid = data.optString(KEY_TUYA_UID)
        val password = data.optString(KEY_TUYA_PASSWORD)
        try {
            if (countryCode.isBlank() || uid.isBlank() || password.isBlank()) {
                fetch()
            } else {
                ThingHomeSdk.getUserInstance().loginOrRegisterWithUid(
                    countryCode, uid, password,
                    object : ILoginCallback {
                        override fun onSuccess(user: User) { fetch() }
                        override fun onError(code: String?, error: String?) {
                            fail("تعذر تسجيل Tuya")
                        }
                    },
                )
            }
        } catch (error: Exception) {
            fail("تعذر تحديث الحالة")
        }
    }

    private fun publishToggle(
        context: Context,
        tuyaDeviceId: String,
        tuyaHomeId: String,
        payload: String,
        nextValue: Boolean,
        switches: JSONArray,
        switchIndex: Int?,
        widgetId: Int,
        operationVersion: Long,
        onDone: () -> Unit,
    ) {
        if ((actionVersions[widgetId] ?: 0L) != operationVersion) { onDone(); return }
        val publish = {
            publishToggleToDevice(
                context,
                tuyaDeviceId,
                payload,
                nextValue,
                switches,
                switchIndex,
                widgetId,
                operationVersion,
                onDone,
            )
        }
        if (ThingHomeSdk.getDataInstance().getDeviceBean(tuyaDeviceId) != null) {
            publish()
            return
        }
        val homeId = tuyaHomeId.toLongOrNull()
        if (homeId == null || homeId <= 0L) {
            Log.e(TAG, "publish failed widgetId=$widgetId: device cache empty and homeId missing")
            markToggleFailure(context, widgetId)
            onDone()
            return
        }
        val home = ThingHomeSdk.newHomeInstance(homeId)
        home.getHomeDetail(object : IThingHomeResultCallback {
            override fun onSuccess(bean: HomeBean) {
                Log.d(TAG, "home refresh succeeded widgetId=$widgetId homeId=$homeId")
                if (ThingHomeSdk.getDataInstance().getDeviceBean(tuyaDeviceId) == null) {
                    Log.e(TAG, "publish failed widgetId=$widgetId: device absent after home refresh")
                    markToggleFailure(context, widgetId)
                    onDone()
                } else {
                    publish()
                }
                home.onDestroy()
            }

            override fun onError(code: String?, error: String?) {
                Log.e(TAG, "home refresh failed widgetId=$widgetId homeId=$homeId code=$code error=$error")
                markToggleFailure(context, widgetId)
                onDone()
                home.onDestroy()
            }
        })
    }

    private fun publishToggleToDevice(
        context: Context,
        tuyaDeviceId: String,
        payload: String,
        nextValue: Boolean,
        switches: JSONArray,
        switchIndex: Int?,
        widgetId: Int,
        operationVersion: Long,
        onDone: () -> Unit,
    ) {
        if ((actionVersions[widgetId] ?: 0L) != operationVersion) { onDone(); return }
        val device = ThingHomeSdk.newDeviceInstance(tuyaDeviceId)
        device.publishDps(
            payload,
            object : IResultCallback {
                override fun onSuccess() {
                    if ((actionVersions[widgetId] ?: 0L) != operationVersion) { device.onDestroy(); onDone(); return }
                    bumpActionVersion(widgetId)
                    Log.d(TAG, "publish succeeded widgetId=$widgetId deviceId=$tuyaDeviceId")
                    val data = readWidgetData(context, widgetId) ?: JSONObject()
                    val latestSwitches = data.optJSONArray(KEY_SWITCHES) ?: switches
                    if (switchIndex == null) {
                        for (index in 0 until latestSwitches.length()) {
                            latestSwitches.optJSONObject(index)?.put("active", nextValue)
                        }
                    } else {
                        latestSwitches.optJSONObject(switchIndex)?.put("active", nextValue)
                    }
                    data.put(KEY_SWITCHES, latestSwitches)
                    data.put(KEY_STATUS, "تم إرسال الأمر؛ جارٍ التأكد")
                    data.put(KEY_STATE_CONFIRMED, false)
                    data.put(KEY_REQUESTED_DPS, JSONObject(payload))
                    saveWidgetData(context, widgetId, data)
                    refreshWidget(context, widgetId)
                    device.onDestroy()
                    onDone()
                    requestStatusVerification(context, widgetId)
                }

                override fun onError(code: String?, error: String?) {
                    Log.e(TAG, "publish failed widgetId=$widgetId deviceId=$tuyaDeviceId code=$code error=$error")
                    markToggleFailure(context, widgetId)
                    device.onDestroy()
                    onDone()
                }
            },
        )
    }

    private fun markToggleFailure(context: Context, widgetId: Int) {
        val data = readWidgetData(context, widgetId) ?: JSONObject()
        data.put(KEY_STATUS, "تعذر التنفيذ")
        data.put(KEY_STATE_CONFIRMED, false)
        data.remove(KEY_REQUESTED_DPS)
        saveWidgetData(context, widgetId, data)
        refreshWidget(context, widgetId)
    }

    private fun updateWidget(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
    ) {
        val data = readWidgetData(context, widgetId) ?: legacyWidgetData(context)
        Log.d(
            TAG,
            "render widgetId=$widgetId source=${if (readWidgetData(context, widgetId) != null) "instance" else "legacy"} " +
                "deviceId=${data?.optInt(KEY_DEVICE_ID)} name=${data?.optString(KEY_NAME)}",
        )
        val name = data?.optString(KEY_NAME)?.takeIf { it.isNotBlank() } ?: "جهاز ذكي"
        val room = data?.optString(KEY_ROOM).orEmpty()
        val status = data?.optString(KEY_STATUS)?.takeIf { it.isNotBlank() } ?: "غير معروف"
        val confirmed = data?.optBoolean(KEY_STATE_CONFIRMED, false) == true
        val deviceId = data?.optInt(KEY_DEVICE_ID) ?: 0
        val switches = data?.optJSONArray(KEY_SWITCHES) ?: JSONArray()
        val switchViewIds = intArrayOf(
            R.id.smart_device_widget_switch_1,
            R.id.smart_device_widget_switch_2,
            R.id.smart_device_widget_switch_3,
            R.id.smart_device_widget_switch_4,
        )

        val views = RemoteViews(context.packageName, R.layout.smart_device_widget).apply {
            setTextViewText(R.id.smart_device_widget_name, name)
            val updatedAt = data?.optLong(KEY_LAST_UPDATED_AT, 0L) ?: 0L
            val updatedLabel = SmartWidgetPresentation.formatLastRead(updatedAt)
            setTextViewText(R.id.smart_device_widget_last_updated, "آخر قراءة: $updatedLabel")
            setOnClickPendingIntent(R.id.smart_device_widget_refresh, statusRefreshIntent(context, widgetId))
            setInt(R.id.smart_device_widget_refresh, "setImageAlpha", if (refreshingWidgets.contains(widgetId)) 90 else 255)
            setTextViewText(
                R.id.smart_device_widget_subtitle,
                listOf(
                    if (confirmed) "آخر حالة معروفة" else "الحالة غير مؤكدة",
                    status, room,
                ).filter { it.isNotBlank() }.joinToString(" • "),
            )
            val openIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("doctorbike://smart_device?id=$deviceId&homeWidget=true"),
            )
            setOnClickPendingIntent(R.id.smart_device_widget_container, openIntent)
            if (switches.length() > 0) {
                val target = !(0 until switches.length()).any {
                    switches.optJSONObject(it)?.optBoolean("active", false) == true
                }
                setContentDescription(R.id.smart_device_widget_power,
                    if (target) "تشغيل كل المفاتيح" else "إطفاء كل المفاتيح")
                setOnClickPendingIntent(
                    R.id.smart_device_widget_power,
                    toggleIntent(context, widgetId, ALL_SWITCHES_INDEX, target),
                )
            }

            switchViewIds.forEachIndexed { index, viewId ->
                val item = switches.optJSONObject(index)
                if (item == null) {
                    setViewVisibility(viewId, View.INVISIBLE)
                } else {
                    val active = item.optBoolean("active", false)
                    val target = !active
                    val action = if (target) "تشغيل" else "إطفاء"
                    val label = item.optString("label", "مفتاح ${index + 1}")
                    setViewVisibility(viewId, View.VISIBLE)
                    setTextViewText(viewId, "$action • $label")
                    setContentDescription(viewId, "$action، $label، " +
                        if (confirmed) "آخر حالة معروفة" else "الحالة غير مؤكدة")
                    setTextColor(viewId, Color.parseColor(if (confirmed && active) "#148B69" else "#5E6878"))
                    setInt(
                        viewId,
                        "setBackgroundResource",
                        when {
                            !confirmed -> R.drawable.widget_smart_switch_unknown
                            active -> R.drawable.widget_smart_switch_on
                            else -> R.drawable.widget_smart_switch_off
                        },
                    )
                    setOnClickPendingIntent(viewId, toggleIntent(context, widgetId, index, target))
                }
            }
        }
        manager.updateAppWidget(widgetId, views)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        val editor = widgetPreferences(context).edit()
        appWidgetIds.forEach {
            editor.remove(widgetKey(it))
            actionVersions.remove(it)
            pendingVerifications.remove(it)
        }
        editor.apply()
        super.onDeleted(context, appWidgetIds)
    }

    private fun toggleIntent(context: Context, widgetId: Int, index: Int, target: Boolean): PendingIntent {
        val intent = Intent(context, SmartDeviceWidget::class.java).apply {
            action = ACTION_TOGGLE_SWITCH
            data = Uri.parse("doctorbike://smart_device/$widgetId/toggle/$index/${if (target) "on" else "off"}")
            putExtra(EXTRA_SWITCH_INDEX, index)
            putExtra(EXTRA_TARGET_STATE, target)
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        }
        return PendingIntent.getBroadcast(
            context,
            widgetId * 10 + index + 2,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun requestStatusVerification(context: Context, widgetId: Int) {
        context.sendBroadcast(Intent(context, SmartDeviceWidget::class.java).apply {
            action = ACTION_REFRESH_STATUS
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
            putExtra(EXTRA_VERIFY_COMMAND, true)
        })
    }

    private fun statusRefreshIntent(context: Context, widgetId: Int): PendingIntent {
        val intent = Intent(context, SmartDeviceWidget::class.java).apply {
            action = ACTION_REFRESH_STATUS
            data = Uri.parse("doctorbike://smart_device/$widgetId/refresh")
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        }
        return PendingIntent.getBroadcast(
            context, widgetId, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun refreshWidget(context: Context, widgetId: Int) {
        val manager = AppWidgetManager.getInstance(context)
        updateWidget(context, manager, widgetId)
    }

    private fun readSwitches(raw: String?): JSONArray = try {
        JSONArray(raw ?: "[]")
    } catch (_: Exception) {
        JSONArray()
    }

    companion object {
        private const val TAG = "SmartDeviceWidgetFlow"
        private const val ACTION_TOGGLE_SWITCH =
            "com.application.doctorbike.SMART_DEVICE_WIDGET_TOGGLE"
        private const val ACTION_REFRESH_STATUS =
            "com.application.doctorbike.SMART_DEVICE_WIDGET_REFRESH"
        private val refreshingWidgets = ConcurrentHashMap.newKeySet<Int>()
        private val pendingVerifications = ConcurrentHashMap.newKeySet<Int>()
        private val actionVersions = ConcurrentHashMap<Int, Long>()
        private fun bumpActionVersion(widgetId: Int) = synchronized(actionVersions) {
            val next = (actionVersions[widgetId] ?: 0L) + 1L
            actionVersions[widgetId] = next
            next
        }
        private const val EXTRA_SWITCH_INDEX = "switch_index"
        private const val EXTRA_TARGET_STATE = "target_state"
        private const val EXTRA_VERIFY_COMMAND = "verify_command"
        private const val ALL_SWITCHES_INDEX = -2
        private const val WIDGET_PREFS = "smart_device_widget_instances"
        private const val PENDING_PREFS = "smart_device_widget_pending"
        private const val KEY_DEVICE_ID = "device_id"
        private const val KEY_NAME = "name"
        private const val KEY_ROOM = "room"
        private const val KEY_STATUS = "status"
        private const val KEY_LAST_UPDATED_AT = "last_status_refresh_at"
        private const val KEY_STATE_CONFIRMED = "state_confirmed"
        private const val KEY_REQUESTED_DPS = "requested_dps"
        private const val KEY_TUYA_DEVICE_ID = "tuya_device_id"
        private const val KEY_TUYA_HOME_ID = "tuya_home_id"
        private const val KEY_TUYA_COUNTRY_CODE = "tuya_country_code"
        private const val KEY_TUYA_UID = "tuya_uid"
        private const val KEY_TUYA_PASSWORD = "tuya_password"
        private const val KEY_SWITCHES = "switches"

        fun clearStore(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, SmartDeviceWidget::class.java))
            (ids.toList() + actionVersions.keys).distinct().forEach { bumpActionVersion(it) }
            widgetPreferences(context).edit().clear().commit()
            pendingPreferences(context).edit().clear().commit()
            val legacy = HomeWidgetPlugin.getData(context)
            val editor = legacy.edit()
            legacy.all.keys.filter { it.startsWith("smart_device_widget_") }.forEach { editor.remove(it) }
            editor.commit()
            pendingVerifications.clear()
            SmartDeviceWidget().onUpdate(context, manager, ids)
        }

        fun requestPin(context: Context, config: String): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || config.isBlank()) return false
            try {
                JSONObject(config)
            } catch (_: Exception) {
                return false
            }
            val manager = AppWidgetManager.getInstance(context)
            if (!manager.isRequestPinAppWidgetSupported) return false
            val token = UUID.randomUUID().toString()
            val provider = ComponentName(context, SmartDeviceWidget::class.java)
            val knownWidgetIds = manager.getAppWidgetIds(provider)
            val pendingRecord = JSONObject().apply {
                put("config", JSONObject(config))
                put("known_widget_ids", JSONArray(knownWidgetIds.toList()))
            }
            pendingPreferences(context).edit()
                .clear()
                .putString(token, pendingRecord.toString())
                .apply()
            val device = JSONObject(config)
            Log.d(
                TAG,
                "requestPin token=$token deviceId=${device.optInt(KEY_DEVICE_ID)} " +
                    "name=${device.optString(KEY_NAME)} knownWidgetIds=${knownWidgetIds.joinToString()}",
            )
            val requested = manager.requestPinAppWidget(provider, null, null)
            Log.d(TAG, "requestPin result=$requested token=$token")
            if (!requested) pendingPreferences(context).edit().remove(token).apply()
            return requested
        }

        fun configurePendingWidget(
            context: Context,
            widgetId: Int,
            updateNow: Boolean = true,
        ): Boolean {
            if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return false
            val preferences = pendingPreferences(context)
            val entry = preferences.all.entries.firstOrNull()
            if (entry == null) {
                Log.e(TAG, "configure widgetId=$widgetId failed: no pending config")
                return false
            }
            val pendingRaw = entry.value as? String
            if (pendingRaw == null) {
                Log.e(TAG, "configure widgetId=$widgetId failed: pending config is not text")
                return false
            }
            val pendingRecord = try {
                JSONObject(pendingRaw)
            } catch (_: Exception) {
                Log.e(TAG, "configure widgetId=$widgetId failed: invalid pending data")
                return false
            }
            val knownWidgetIds = pendingRecord.optJSONArray("known_widget_ids") ?: JSONArray()
            if ((0 until knownWidgetIds.length()).any { knownWidgetIds.optInt(it) == widgetId }) {
                Log.d(TAG, "configure widgetId=$widgetId skipped: widget existed before request")
                return false
            }
            val device = pendingRecord.optJSONObject("config")
            if (device == null) {
                Log.e(TAG, "configure widgetId=$widgetId failed: config missing")
                return false
            }
            val config = device.toString()
            Log.d(
                TAG,
                "configure widgetId=$widgetId deviceId=${device.optInt(KEY_DEVICE_ID)} " +
                    "name=${device.optString(KEY_NAME)} token=${entry.key}",
            )
            widgetPreferences(context).edit()
                .putString(widgetKey(widgetId), config)
                .apply()
            preferences.edit().remove(entry.key).apply()
            if (updateNow) {
                SmartDeviceWidget().updateWidget(
                    context,
                    AppWidgetManager.getInstance(context),
                    widgetId,
                )
            }
            return true
        }

        private fun widgetPreferences(context: Context) =
            context.getSharedPreferences(WIDGET_PREFS, Context.MODE_PRIVATE)

        private fun pendingPreferences(context: Context) =
            context.getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE)

        private fun widgetKey(widgetId: Int) = "widget_$widgetId"

        private fun readWidgetData(context: Context, widgetId: Int): JSONObject? {
            if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return null
            val raw = widgetPreferences(context).getString(widgetKey(widgetId), null) ?: return null
            return try {
                JSONObject(raw)
            } catch (_: Exception) {
                null
            }
        }

        private fun saveWidgetData(context: Context, widgetId: Int, data: JSONObject) {
            if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID || !widgetPreferences(context).contains(widgetKey(widgetId))) return
            widgetPreferences(context).edit().putString(widgetKey(widgetId), data.toString()).apply()
        }

        private fun legacyWidgetData(context: Context): JSONObject? {
            val data = HomeWidgetPlugin.getData(context)
            val legacyDeviceId = data.getInt("smart_device_widget_id", 0)
            if (legacyDeviceId == 0) return null
            return JSONObject().apply {
                put(KEY_DEVICE_ID, legacyDeviceId)
                put(KEY_NAME, data.getString("smart_device_widget_name", null).orEmpty())
                put(KEY_ROOM, data.getString("smart_device_widget_room", null).orEmpty())
                put(KEY_STATUS, data.getString("smart_device_widget_status", null).orEmpty())
                put(KEY_TUYA_DEVICE_ID, data.getString("smart_device_widget_tuya_id", null).orEmpty())
                put(KEY_TUYA_HOME_ID, "")
                put(KEY_TUYA_COUNTRY_CODE, data.getString("smart_device_widget_tuya_country_code", null).orEmpty())
                put(KEY_TUYA_UID, data.getString("smart_device_widget_tuya_uid", null).orEmpty())
                put(KEY_TUYA_PASSWORD, data.getString("smart_device_widget_tuya_password", null).orEmpty())
                val legacySwitches = try {
                    JSONArray(data.getString("smart_device_widget_switches", null) ?: "[]")
                } catch (_: Exception) {
                    JSONArray()
                }
                put(KEY_SWITCHES, legacySwitches)
            }
        }
    }
}
