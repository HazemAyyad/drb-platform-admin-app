package com.application.doctorbike

import android.app.KeyguardManager
import android.app.Activity
import android.media.AudioManager
import android.content.Context
import android.content.ClipData
import android.content.Intent
import android.content.ActivityNotFoundException
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import com.thingclips.smart.android.ble.api.BleScanResponse
import com.thingclips.smart.android.ble.api.LeScanSetting
import com.thingclips.smart.android.ble.api.ScanDeviceBean
import com.thingclips.smart.android.ble.api.ScanType
import com.thingclips.smart.android.device.builder.ThingTimerBuilder
import com.thingclips.smart.android.device.enums.TimerDeviceTypeEnum
import com.thingclips.smart.sdk.api.IBleActivatorListener
import com.thingclips.smart.sdk.api.IMultiModeActivatorListener
import com.thingclips.smart.sdk.bean.BleActivatorBean
import com.thingclips.smart.sdk.bean.MultiModeActivatorBean
import android.provider.Settings
import android.util.Log
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.lifecycle.Lifecycle
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.thingclips.smart.android.user.api.ILoginCallback
import com.thingclips.smart.android.user.api.ILogoutCallback
import com.thingclips.smart.android.user.bean.User
import com.thingclips.smart.home.sdk.ThingHomeSdk
import com.thingclips.smart.home.sdk.bean.HomeBean
import com.thingclips.smart.home.sdk.bean.scene.SceneBean
import com.thingclips.smart.home.sdk.bean.scene.SceneCondition
import com.thingclips.smart.home.sdk.bean.scene.SceneTask
import com.thingclips.smart.home.sdk.bean.scene.condition.rule.BoolRule
import com.thingclips.smart.home.sdk.bean.scene.condition.rule.TimerRule
import com.thingclips.smart.home.sdk.builder.ActivatorBuilder
import com.thingclips.smart.home.sdk.callback.IThingHomeResultCallback
import com.thingclips.smart.home.sdk.callback.IThingResultCallback
import com.thingclips.smart.home.sdk.constant.TimerUpdateEnum
import com.thingclips.smart.sdk.api.IThingActivator
import com.thingclips.smart.sdk.api.IThingActivatorGetToken
import com.thingclips.smart.sdk.api.IThingSmartActivatorListener
import com.thingclips.smart.sdk.api.IResultCallback
import com.thingclips.smart.sdk.bean.DeviceBean
import com.thingclips.smart.sdk.enums.ActivatorModelEnum
import com.thingclips.smart.scene.api.IResultCallback as ISceneResultCallback
import com.thingclips.smart.scene.model.NormalScene
import com.thingclips.smart.scene.model.SavedScene
import com.thingclips.smart.scene.model.action.SceneAction as SceneActionV2
import com.thingclips.smart.scene.model.condition.SceneCondition as SceneConditionV2
import com.thingclips.smart.scene.model.log.ExecuteLogList
import com.thingclips.scene.core.bean.ConditionBase
import com.thingclips.scene.core.protocol.b.usualimpl.TimingConditionBuilder
import java.math.BigInteger
import java.util.concurrent.atomic.AtomicBoolean
import java.util.HashMap
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "dr_bike/biometric"
    private val wifiPresenceChannelName = "dr_bike/employee_wifi_presence"
    private val smartHomeChannelName = "dr_bike/smart_home"
    private val appLauncherChannelName = "dr_bike/app_launcher"
    private val platformInfoChannelName = "dr_bike/platform_info"
    private val strong = BiometricManager.Authenticators.BIOMETRIC_STRONG
    private val weak = BiometricManager.Authenticators.BIOMETRIC_WEAK
    private val deviceCredential = BiometricManager.Authenticators.DEVICE_CREDENTIAL
    private val strongOrCredential = strong or deviceCredential
    private lateinit var keyguardDirectLauncher: ActivityResultLauncher<Intent>
    private lateinit var biometricProxyLauncher: ActivityResultLauncher<Intent>
    private var pendingKeyguardResult: MethodChannel.Result? = null
    private var keyguardLaunchStartedAt: Long = 0L
    private var activeSmartHomeActivator: IThingActivator? = null
    private val smartHomeHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        keyguardDirectLauncher = registerForActivityResult(
            ActivityResultContracts.StartActivityForResult()
        ) { activityResult ->
            Log.d(
                "DrBikeBiometric",
                "Direct Keyguard ActivityResult resultCode=${activityResult.resultCode}"
            )
            handleKeyguardActivityResult(activityResult.resultCode, "keyguardDirect")
        }
        biometricProxyLauncher = registerForActivityResult(
            ActivityResultContracts.StartActivityForResult()
        ) { activityResult ->
            Log.d(
                "DrBikeBiometric",
                "ProxyActivity ActivityResult resultCode=${activityResult.resultCode}"
            )
            handleKeyguardActivityResult(activityResult.resultCode, "keyguardProxy")
        }
        Log.d("DrBikeBiometric", "Keyguard direct and proxy ActivityResultLaunchers initialized")
    }

    override fun onResume() {
        super.onResume()
        val pendingForMs = if (keyguardLaunchStartedAt > 0L) {
            System.currentTimeMillis() - keyguardLaunchStartedAt
        } else {
            0L
        }
        val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        Log.d(
            "DrBikeBiometric",
            "onResume lifecycle=${lifecycle.currentState} hasFocus=${window?.decorView?.hasWindowFocus()} " +
                "pendingKeyguard=${pendingKeyguardResult != null} pendingForMs=$pendingForMs " +
                "isKeyguardLocked=${keyguardManager.isKeyguardLocked}"
        )
    }

    override fun onPause() {
        finishLammahSpeech(false)
        Log.d(
            "DrBikeBiometric",
            "onPause lifecycle=${lifecycle.currentState} hasFocus=${window?.decorView?.hasWindowFocus()} " +
                "pendingKeyguard=${pendingKeyguardResult != null}"
        )
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "drb/lammah_voice")
            .setMethodCallHandler { call, result ->
                val phrase = call.arguments as? String
                if (call.method != "speak") {
                    result.notImplemented()
                } else if (phrase.isNullOrBlank() || phrase.length > 300) {
                    result.success(false)
                } else {
                    speakLammahGreeting(phrase, result)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> result.success(checkAvailability())
                    "authenticate" -> authenticate(result, strong, "strong")
                    "authenticateStrong" -> authenticate(result, strong, "strong")
                    "authenticateWeak" -> authenticate(result, weak, "weak")
                    "authenticateDeviceCredential" -> authenticate(result, deviceCredential, "deviceCredential")
                    "authenticateStrongOrCredential" -> authenticate(result, strongOrCredential, "strongOrCredential")
                    "authenticateKeyguard" -> authenticateKeyguard(result)
                    "authenticateKeyguardDirect" -> authenticateKeyguardDirect(result)
                    "openSecuritySettings" -> openSecuritySettings(result)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, wifiPresenceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val values = call.arguments as? Map<*, *>
                        result.success(values != null && EmployeeWifiPresenceService.start(applicationContext, values))
                    }
                    "stop" -> {
                        EmployeeWifiPresenceService.stop(applicationContext)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, appLauncherChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "whatsAppApps" -> result.success(installedWhatsAppPackages())
                    "shareWhatsAppPdf" -> shareWhatsAppPdf(call, result)
                    "openWhatsApp" -> openPreferredWhatsApp(
                        call.argument<String>("phone") ?: "",
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, platformInfoChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "androidSdkInt" -> result.success(Build.VERSION.SDK_INT)
                    "prepareMediaPlayback" -> {
                        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        audioManager.mode = AudioManager.MODE_NORMAL
                        @Suppress("DEPRECATION")
                        audioManager.isSpeakerphoneOn = false
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, smartHomeChannelName)
            .setMethodCallHandler { call, result ->
                val expectedSdkUid = call.argument<String>("platformExpectedSdkUid")
                if (expectedSdkUid != null && ThingHomeSdk.getUserInstance().user?.uid != expectedSdkUid) {
                    result.error("smart_home_session_changed", "Smart home session changed", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "status" -> result.success(
                        mapOf(
                            "initialized" to DoctorBikeApplication.tuyaInitialized,
                            "platform" to "android",
                            "message" to DoctorBikeApplication.tuyaInitializationMessage,
                        )
                    )
                    "loginWithUid" -> loginTuyaWithUid(call, result)
                    "logout" -> {
                        stopSmartHomeActivator()
                        if (call.argument<Boolean>("clearWidgets") == true) SmartDeviceWidget.clearStore(applicationContext)
                        if (!DoctorBikeApplication.tuyaInitialized || !ThingHomeSdk.getUserInstance().isLogin) {
                            result.success(true)
                        } else {
                            ThingHomeSdk.getUserInstance().logout(object : ILogoutCallback {
                                override fun onSuccess() { result.success(true) }
                                override fun onError(errorCode: String?, errorMsg: String?) {
                                    if (!ThingHomeSdk.getUserInstance().isLogin) {
                                        result.success(true)
                                    } else {
                                        result.error(
                                            "tuya_logout_failed",
                                            "Unable to clear smart home session (${errorCode.orEmpty()}): ${errorMsg.orEmpty()}",
                                            null,
                                        )
                                    }
                                }
                            })
                        }
                    }
                    "createHome" -> createTuyaHome(call, result)
                    "startWifiPairing" -> startTuyaWifiPairing(call, result)
                    "scanBluetoothDevices" -> scanTuyaBluetoothDevices(call, result)
                    "startBluetoothPairing" -> startTuyaBluetoothPairing(call, result)
                    "getDeviceStatus" -> getTuyaDeviceStatus(call, result)
                    "renameDevice" -> renameTuyaDevice(call, result)
                    "removeDevice" -> removeTuyaDevice(call, result)
                    "publishDps" -> publishTuyaDps(call, result)
                    "saveDeviceSchedule" -> saveTuyaDeviceSchedule(call, result)
                    "deleteDeviceSchedule" -> deleteTuyaDeviceSchedule(call, result)
                    "saveScene" -> saveTuyaScene(call, result)
                    "executeScene" -> executeTuyaScene(call, result)
                    "getSceneLogs" -> getTuyaSceneLogs(call, result)
                    "deleteScene" -> deleteTuyaScene(call, result)
                    "setSceneEnabled" -> setTuyaSceneEnabled(call, result)
                    "pinDeviceWidget" -> result.success(
                        SmartDeviceWidget.requestPin(
                            applicationContext,
                            call.argument<String>("config").orEmpty(),
                        )
                    )
                    "stopPairing" -> {
                        stopSmartHomeActivator()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun installedWhatsAppPackages(): List<String> =
        listOf("com.whatsapp", "com.whatsapp.w4b").filter { name ->
            try {
                packageManager.getPackageInfo(name, 0)
                true
            } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
                false
            }
        }

    private var lammahSpeech: android.speech.tts.TextToSpeech? = null
    private var lammahResult: MethodChannel.Result? = null

    private fun finishLammahSpeech(success: Boolean) {
        val result = lammahResult
        lammahResult = null
        lammahSpeech?.shutdown()
        lammahSpeech = null
        result?.success(success)
    }

    private fun speakLammahGreeting(phrase: String, result: MethodChannel.Result) {
        if (lammahResult != null) {
            result.success(false)
            return
        }
        lammahResult = result
        lammahSpeech = android.speech.tts.TextToSpeech(this) { status ->
            window.decorView.post {
                if (lammahResult !== result) return@post
                val speech = lammahSpeech
                if (status != android.speech.tts.TextToSpeech.SUCCESS ||
                    speech == null || speech.setLanguage(Locale.forLanguageTag("ar")) < 0
                ) {
                    finishLammahSpeech(false)
                    return@post
                }
                speech.setOnUtteranceProgressListener(
                    object : android.speech.tts.UtteranceProgressListener() {
                        override fun onStart(utteranceId: String?) = Unit
                        override fun onDone(utteranceId: String?) = complete(true)
                        @Deprecated("Required by UtteranceProgressListener")
                        override fun onError(utteranceId: String?) = complete(false)
                        private fun complete(success: Boolean) = runOnUiThread {
                            if (lammahResult === result) finishLammahSpeech(success)
                        }
                    }
                )
                if (speech.speak(phrase, android.speech.tts.TextToSpeech.QUEUE_FLUSH,
                        null, "lammah-greeting") != android.speech.tts.TextToSpeech.SUCCESS
                ) finishLammahSpeech(false)
            }
        }
        window.decorView.postDelayed({
            if (lammahResult === result) finishLammahSpeech(false)
        }, 7500)
    }

    private fun shareWhatsAppPdf(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val target = call.argument<String>("package") ?: ""
        val bytes = call.argument<ByteArray>("bytes")
        val phone = (call.argument<String>("phone") ?: "").filter(Char::isDigit)
        if (target !in installedWhatsAppPackages() || bytes == null || bytes.isEmpty()
            || phone.length !in 8..15) {
            result.success(false)
            return
        }
        try {
            val directory = File(cacheDir, "invoice-share").apply { mkdirs() }
            val filename = (call.argument<String>("filename") ?: "invoice.pdf")
                .replace(Regex("[^A-Za-z0-9_.-]"), "_")
            val file = File(directory, "${System.currentTimeMillis()}_$filename")
            file.writeBytes(bytes)
            val uri = FileProvider.getUriForFile(this, "$packageName.invoice-files", file)
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "application/pdf"
                setPackage(target)
                putExtra(Intent.EXTRA_STREAM, uri)
                // WhatsApp may still ask the user to confirm the recipient.
                putExtra("jid", "$phone@s.whatsapp.net")
                clipData = ClipData.newRawUri("invoice.pdf", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("PDF_SHARE_FAILED", "تعذر فتح واتساب لمشاركة الفاتورة", null)
        }
    }

    private fun openPreferredWhatsApp(phone: String, result: MethodChannel.Result) {
        val digits = phone.filter(Char::isDigit)
        if (digits.isBlank()) {
            result.success(false)
            return
        }

        val uri = Uri.parse("https://wa.me/$digits")
        val packages = listOf("com.whatsapp", "com.whatsapp.w4b")
        for (packageName in packages) {
            try {
                startActivity(
                    Intent(Intent.ACTION_VIEW, uri).apply {
                        setPackage(packageName)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                )
                result.success(true)
                return
            } catch (_: ActivityNotFoundException) {
                // Try WhatsApp Business only when regular WhatsApp is absent.
            }
        }

        result.success(false)
    }

    private fun loginTuyaWithUid(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(
                mapOf(
                    "success" to false,
                    "uid" to "",
                    "code" to "tuya_not_initialized",
                    "message" to DoctorBikeApplication.tuyaInitializationMessage,
                )
            )
            return
        }

        val countryCode = call.argument<String>("countryCode") ?: ""
        val uid = call.argument<String>("uid") ?: ""
        val password = call.argument<String>("password") ?: ""
        if (countryCode.isBlank() || uid.isBlank() || password.isBlank()) {
            result.success(
                mapOf(
                    "success" to false,
                    "uid" to uid,
                    "code" to "missing_uid_login_arguments",
                    "message" to "Missing Tuya UID login arguments",
                )
            )
            return
        }

        ThingHomeSdk.getUserInstance().loginOrRegisterWithUid(
            countryCode,
            uid,
            password,
            object : ILoginCallback {
                override fun onSuccess(user: User) {
                    result.success(
                        mapOf(
                            "success" to true,
                            "uid" to (user.uid ?: uid),
                            "code" to "",
                            "message" to "Tuya UID login succeeded",
                        )
                    )
                }

                override fun onError(code: String?, error: String?) {
                    result.success(
                        mapOf(
                            "success" to false,
                            "uid" to uid,
                            "code" to safeTuyaErrorCode(code),
                            "message" to safeTuyaErrorMessage(error),
                        )
                    )
                }
            }
        )
    }
    private fun createTuyaHome(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(
                mapOf(
                    "success" to false,
                    "tuya_home_id" to "",
                    "name" to "",
                    "code" to "tuya_not_initialized",
                    "message" to DoctorBikeApplication.tuyaInitializationMessage,
                )
            )
            return
        }

        val name = call.argument<String>("name")?.takeIf { it.isNotBlank() } ?: "Doctor Bike"
        ThingHomeSdk.getHomeManagerInstance().createHome(
            name,
            0.0,
            0.0,
            "",
            arrayListOf<String>(),
            object : IThingHomeResultCallback {
                override fun onSuccess(bean: HomeBean) {
                    result.success(
                        mapOf(
                            "success" to true,
                            "tuya_home_id" to bean.homeId.toString(),
                            "name" to (bean.name ?: name),
                            "code" to "",
                            "message" to "Tuya home created",
                        )
                    )
                }

                override fun onError(code: String?, error: String?) {
                    result.success(
                        mapOf(
                            "success" to false,
                            "tuya_home_id" to "",
                            "name" to name,
                            "code" to safeTuyaErrorCode(code),
                            "message" to safeTuyaErrorMessage(error),
                        )
                    )
                }
            }
        )
    }

    private fun startTuyaWifiPairing(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(
                mapOf(
                    "success" to false,
                    "code" to "tuya_not_initialized",
                    "message" to DoctorBikeApplication.tuyaInitializationMessage,
                    "device" to emptyMap<String, Any?>(),
                )
            )
            return
        }

        val tuyaHomeId = call.argument<String>("tuyaHomeId")?.toLongOrNull() ?: 0L
        val ssid = call.argument<String>("ssid") ?: ""
        val password = call.argument<String>("password") ?: ""
        if (tuyaHomeId <= 0L || ssid.isBlank()) {
            result.success(
                mapOf(
                    "success" to false,
                    "code" to "missing_pairing_arguments",
                    "message" to "Missing Tuya home id or WiFi name",
                    "device" to emptyMap<String, Any?>(),
                )
            )
            return
        }

        stopSmartHomeActivator()
        val completed = AtomicBoolean(false)
        ThingHomeSdk.getActivatorInstance().getActivatorToken(
            tuyaHomeId,
            object : IThingActivatorGetToken {
                override fun onSuccess(token: String) {
                    val builder = ActivatorBuilder()
                        .setContext(applicationContext)
                        .setSsid(ssid)
                        .setPassword(password)
                        .setToken(token)
                        .setTimeOut(120)
                        .setActivatorModel(ActivatorModelEnum.THING_EZ)
                        .setListener(object : IThingSmartActivatorListener {
                            override fun onError(code: String?, error: String?) {
                                if (completed.compareAndSet(false, true)) {
                                    stopSmartHomeActivator()
                                    result.success(
                                        mapOf(
                                            "success" to false,
                                            "code" to safeTuyaErrorCode(code),
                                            "message" to safeTuyaErrorMessage(error),
                                            "device" to emptyMap<String, Any?>(),
                                        )
                                    )
                                }
                            }

                            override fun onActiveSuccess(deviceBean: DeviceBean) {
                                if (completed.compareAndSet(false, true)) {
                                    stopSmartHomeActivator()
                                    result.success(
                                        mapOf(
                                            "success" to true,
                                            "code" to "",
                                            "message" to "Device paired",
                                            "device" to mapDeviceBean(deviceBean),
                                        )
                                    )
                                }
                            }

                            override fun onStep(step: String, data: Any?) {
                                Log.d("DoctorBikeTuya", "Pairing step=$step data=$data")
                            }
                        })

                    activeSmartHomeActivator = ThingHomeSdk.getActivatorInstance()
                        .newEZWifiConfigDevActivator(builder)
                    activeSmartHomeActivator?.start()
                }

                override fun onFailure(code: String, error: String) {
                    if (completed.compareAndSet(false, true)) {
                        result.success(
                            mapOf(
                                "success" to false,
                                "code" to safeTuyaErrorCode(code),
                                "message" to safeTuyaErrorMessage(error),
                                "device" to emptyMap<String, Any?>(),
                            )
                        )
                    }
                }
            }
        )
    }


    private fun scanTuyaBluetoothDevices(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(
                mapOf(
                    "success" to false,
                    "code" to "tuya_not_initialized",
                    "message" to DoctorBikeApplication.tuyaInitializationMessage,
                    "devices" to emptyList<Map<String, Any?>>()
                )
            )
            return
        }

        val timeoutMs = call.argument<Int>("timeoutMs") ?: 10000
        val devices = linkedMapOf<String, ScanDeviceBean>()
        val completed = AtomicBoolean(false)
        val scanSetting = LeScanSetting.Builder()
            .setTimeout(timeoutMs.toLong())
            .addScanType(ScanType.SINGLE)
            .setRepeatFilter(true)
            .build()

        fun finish() {
            if (completed.compareAndSet(false, true)) {
                runCatching { ThingHomeSdk.getBleOperator().stopLeScan() }
                result.success(
                    mapOf(
                        "success" to true,
                        "code" to "",
                        "message" to "Bluetooth scan completed",
                        "devices" to devices.values.map { mapScanDeviceBean(it) }
                    )
                )
            }
        }

        runCatching { ThingHomeSdk.getBleOperator().stopLeScan() }
        ThingHomeSdk.getBleOperator().startLeScan(scanSetting, object : BleScanResponse {
            override fun onResult(bean: ScanDeviceBean) {
                val key = bean.uuid ?: bean.id ?: bean.address ?: bean.mac ?: return
                devices[key] = bean
            }
        })
        smartHomeHandler.postDelayed({ finish() }, timeoutMs.toLong() + 600L)
    }

    private fun startTuyaBluetoothPairing(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(
                mapOf(
                    "success" to false,
                    "code" to "tuya_not_initialized",
                    "message" to DoctorBikeApplication.tuyaInitializationMessage,
                    "device" to emptyMap<String, Any?>()
                )
            )
            return
        }

        val tuyaHomeId = call.argument<String>("tuyaHomeId")?.toLongOrNull() ?: 0L
        val ssid = call.argument<String>("ssid") ?: ""
        val password = call.argument<String>("password") ?: ""
        val scanDevice = scanDeviceBeanFromMap(call.argument<Map<String, Any?>>("scanDevice") ?: emptyMap())
        if (tuyaHomeId <= 0L || scanDevice.uuid.isNullOrBlank()) {
            result.success(
                mapOf(
                    "success" to false,
                    "code" to "missing_ble_pairing_arguments",
                    "message" to "Missing Tuya home id or Bluetooth device UUID",
                    "device" to emptyMap<String, Any?>()
                )
            )
            return
        }

        val completed = AtomicBoolean(false)
        fun fail(code: String, message: String) {
            if (completed.compareAndSet(false, true)) {
                runCatching { ThingHomeSdk.getBleManager().stopBleConfig(scanDevice.uuid) }
                runCatching { ThingHomeSdk.getActivator().newMultiModeActivator().stopActivator(scanDevice.uuid) }
                result.success(
                    mapOf(
                        "success" to false,
                        "code" to safeTuyaErrorCode(code),
                        "message" to message,
                        "device" to emptyMap<String, Any?>()
                    )
                )
            }
        }

        fun success(deviceBean: DeviceBean) {
            if (completed.compareAndSet(false, true)) {
                result.success(
                    mapOf(
                        "success" to true,
                        "code" to "",
                        "message" to "Bluetooth device paired",
                        "device" to mapDeviceBean(deviceBean)
                    )
                )
            }
        }

        ThingHomeSdk.getActivatorInstance().getActivatorToken(
            tuyaHomeId,
            object : IThingActivatorGetToken {
                override fun onSuccess(token: String) {
                    if (scanDevice.configType == "config_type_wifi") {
                        val bean = MultiModeActivatorBean(scanDevice)
                        bean.homeId = tuyaHomeId
                        bean.uuid = scanDevice.uuid
                        bean.address = scanDevice.address
                        bean.deviceType = scanDevice.deviceType
                        bean.flag = scanDevice.flag
                        bean.mac = scanDevice.mac
                        bean.productId = scanDevice.productId
                        bean.ssid = ssid
                        bean.pwd = password
                        bean.token = token
                        bean.timeout = 120000L
                        bean.phase1Timeout = 60000L
                        ThingHomeSdk.getActivator().newMultiModeActivator().startActivator(
                            bean,
                            object : IMultiModeActivatorListener {
                                override fun onSuccess(deviceBean: DeviceBean) = success(deviceBean)
                                override fun onFailure(code: Int, msg: String, handle: Any?) = fail(code.toString(), msg)
                            }
                        )
                    } else {
                        val bean = BleActivatorBean(scanDevice)
                        bean.homeId = tuyaHomeId
                        bean.uuid = scanDevice.uuid
                        bean.address = scanDevice.address
                        bean.productId = scanDevice.productId
                        bean.deviceType = scanDevice.deviceType
                        bean.isShare = scanDevice.isShare
                        bean.timeout = 60000L
                        ThingHomeSdk.getActivator().newBleActivator().startActivator(
                            bean,
                            object : IBleActivatorListener {
                                override fun onSuccess(deviceBean: DeviceBean) = success(deviceBean)
                                override fun onFailure(code: Int, msg: String, handle: Any?) = fail(code.toString(), msg)
                            }
                        )
                    }
                }

                override fun onFailure(code: String, error: String) = fail(code, error)
            }
        )
    }

    private fun getTuyaDeviceStatus(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(deviceResult(false, "tuya_not_initialized", DoctorBikeApplication.tuyaInitializationMessage, null))
            return
        }

        val devId = call.argument<String>("tuyaDeviceId") ?: ""
        val homeId = call.argument<String>("tuyaHomeId") ?: ""
        if (devId.isBlank()) {
            result.success(deviceResult(false, "missing_device_id", "Missing Tuya device id", null))
            return
        }

        withTuyaDeviceBean(devId, homeId, result) { deviceBean ->
            result.success(deviceResult(true, "", "Device status loaded", deviceBean))
        }
    }

    private fun saveTuyaDeviceSchedule(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val devId = call.argument<String>("tuyaDeviceId") ?: ""
        val taskName = call.argument<String>("taskName") ?: ""
        val aliasName = call.argument<String>("aliasName") ?: taskName
        val dpId = call.argument<String>("dpId") ?: ""
        val value = call.argument<Any>("value")
        val rawCommands = call.argument<List<Map<Any?, Any?>>>("commands") ?: emptyList()
        val time = call.argument<String>("time") ?: ""
        val loops = call.argument<String>("loops") ?: "0000000"
        val enabled = call.argument<Boolean>("enabled") ?: true
        val replace = call.argument<Boolean>("replace") ?: false
        val dps = JSONObject()
        if (rawCommands.isNotEmpty()) {
            rawCommands.forEach { command ->
                val commandDpId = command["dpId"]?.toString().orEmpty()
                val commandValue = command["value"]
                if (commandDpId.isNotBlank() && commandValue != null) {
                    dps.put(commandDpId, commandValue)
                }
            }
        } else if (dpId.isNotBlank() && value != null) {
            dps.put(dpId, value)
        }
        if (devId.isBlank() || taskName.isBlank() || dps.length() == 0 || time.isBlank()) {
            result.success(mapOf("success" to false, "code" to "missing_schedule_arguments", "message" to "Missing Tuya schedule arguments"))
            return
        }

        fun addTimer() {
            val actions = JSONObject()
                .put("dps", dps)
                .put("time", time)
                .toString()
            val builder = ThingTimerBuilder.Builder()
                .taskName(taskName)
                .devId(devId)
                .deviceType(TimerDeviceTypeEnum.DEVICE)
                .actions(actions)
                .loops(loops)
                .aliasName(aliasName)
                .status(if (enabled) 1 else 0)
                .appPush(false)
                .build()
            ThingHomeSdk.getTimerInstance().addTimer(builder, object : IResultCallback {
                override fun onSuccess() {
                    result.success(mapOf("success" to true, "code" to "", "message" to "Tuya schedule saved"))
                }

                override fun onError(code: String?, error: String?) {
                    result.success(mapOf("success" to false, "code" to safeTuyaErrorCode(code), "message" to safeTuyaErrorMessage(code, error)))
                }
            })
        }

        if (!replace) {
            addTimer()
            return
        }
        ThingHomeSdk.getTimerInstance().updateCategoryTimerStatus(
            taskName,
            devId,
            TimerDeviceTypeEnum.DEVICE,
            TimerUpdateEnum.DELETE,
            object : IResultCallback {
                override fun onSuccess() = addTimer()
                override fun onError(code: String?, error: String?) = addTimer()
            },
        )
    }

    private fun deleteTuyaDeviceSchedule(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val devId = call.argument<String>("tuyaDeviceId") ?: ""
        val taskName = call.argument<String>("taskName") ?: ""
        if (devId.isBlank() || taskName.isBlank()) {
            result.success(mapOf("success" to false, "code" to "missing_schedule_arguments", "message" to "Missing Tuya schedule arguments"))
            return
        }
        ThingHomeSdk.getTimerInstance().updateCategoryTimerStatus(
            taskName,
            devId,
            TimerDeviceTypeEnum.DEVICE,
            TimerUpdateEnum.DELETE,
            object : IResultCallback {
                override fun onSuccess() {
                    result.success(mapOf("success" to true, "code" to "", "message" to "Tuya schedule deleted"))
                }

                override fun onError(code: String?, error: String?) {
                    result.success(mapOf("success" to false, "code" to safeTuyaErrorCode(code), "message" to safeTuyaErrorMessage(code, error)))
                }
            },
        )
    }

    private fun saveTuyaScene(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(sceneResult(false, "", "tuya_not_initialized", DoctorBikeApplication.tuyaInitializationMessage))
            return
        }
        val homeId = call.argument<String>("tuyaHomeId")?.toLongOrNull() ?: 0L
        val name = call.argument<String>("name")?.trim().orEmpty()
        val previousSceneId = call.argument<String>("previousSceneId").orEmpty()
        val matchType = call.argument<String>("matchType") ?: "all"
        val rawConditions = call.argument<List<Map<Any?, Any?>>>("conditions") ?: emptyList()
        val rawActions = call.argument<List<Map<Any?, Any?>>>("actions") ?: emptyList()
        if (homeId <= 0L || name.isBlank() || rawActions.isEmpty()) {
            result.success(sceneResult(false, "", "missing_scene_arguments", "Missing Tuya scene name, home, or actions"))
            return
        }

        val needsSceneV2 = rawConditions.any { raw ->
            raw["type"]?.toString() == "schedule" &&
                raw["repeat_type"]?.toString() in setOf("monthly", "yearly")
        }
        if (needsSceneV2) {
            saveTuyaSceneV2(
                homeId = homeId,
                name = name,
                matchType = matchType,
                rawConditions = rawConditions,
                rawActions = rawActions,
                result = result,
            )
            return
        }

        val tasks = rawActions.mapNotNull { raw ->
            val devId = raw["tuya_device_id"]?.toString().orEmpty()
            val dpId = raw["dp_id"]?.toString().orEmpty()
            val value = raw["value"]
            if (devId.isBlank() || dpId.isBlank() || value == null) null
            else ThingHomeSdk.getSceneManagerInstance().createDpTask(
                devId,
                hashMapOf<String, Any>(dpId to value),
            )
        }
        if (tasks.size != rawActions.size) {
            result.success(sceneResult(false, "", "invalid_scene_action", "A scene action has no Tuya device, DP, or value"))
            return
        }

        val conditions = rawConditions.mapNotNull { raw ->
            when (raw["type"]?.toString()) {
                "schedule" -> {
                    val time = raw["time"]?.toString().orEmpty()
                    if (time.isBlank()) return@mapNotNull null
                    val loops = raw["loops"]?.toString() ?: "0000000"
                    val date = raw["date"]?.toString()?.replace("-", "")
                        ?.takeIf { it.length == 8 }
                        ?: SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())
                    val timezone = raw["timezone"]?.toString()?.takeIf { it.isNotBlank() }
                        ?: TimeZone.getDefault().id
                    SceneCondition.createTimerCondition(
                        time,
                        "Schedule",
                        "timer",
                        TimerRule.newInstance(timezone, loops, time, date),
                    )
                }
                "device" -> {
                    val devId = raw["tuya_device_id"]?.toString().orEmpty()
                    val dpId = raw["dp_id"]?.toString().orEmpty()
                    val value = raw["value"] as? Boolean ?: return@mapNotNull null
                    val bean = ThingHomeSdk.getDataInstance().getDeviceBean(devId)
                        ?: return@mapNotNull null
                    SceneCondition.createDevCondition(
                        bean,
                        dpId,
                        BoolRule.newInstance(dpId, value),
                    )
                }
                else -> null
            }
        }
        if (conditions.size != rawConditions.size) {
            result.success(sceneResult(false, "", "invalid_scene_condition", "A Tuya scene condition is invalid or its device is unavailable"))
            return
        }

        fun create(background: String) {
            ThingHomeSdk.getSceneManagerInstance().createScene(
                homeId,
                name,
                false,
                background,
                conditions,
                tasks,
                if (matchType == "any") SceneBean.MATCH_TYPE_OR else SceneBean.MATCH_TYPE_AND,
                object : IThingResultCallback<SceneBean> {
                    override fun onSuccess(scene: SceneBean?) {
                        val newId = scene?.id.orEmpty()
                        result.success(sceneResult(true, newId, "", "Tuya scene saved"))
                    }

                    override fun onError(code: String?, error: String?) {
                        result.success(sceneResult(false, "", safeTuyaErrorCode(code), safeTuyaErrorMessage(code, error)))
                    }
                },
            )
        }

        ThingHomeSdk.getSceneManagerInstance().getSceneBgs(
            object : IThingResultCallback<ArrayList<String>> {
                override fun onSuccess(backgrounds: ArrayList<String>?) = create(backgrounds?.firstOrNull().orEmpty())
                override fun onError(code: String?, error: String?) = create("")
            },
        )
    }

    private fun saveTuyaSceneV2(
        homeId: Long,
        name: String,
        matchType: String,
        rawConditions: List<Map<Any?, Any?>>,
        rawActions: List<Map<Any?, Any?>>,
        result: MethodChannel.Result,
    ) {
        val actions = rawActions.mapNotNull { raw ->
            val devId = raw["tuya_device_id"]?.toString().orEmpty()
            val dpId = raw["dp_id"]?.toString().orEmpty()
            val value = raw["value"]
            if (devId.isBlank() || dpId.isBlank() || value == null) {
                null
            } else {
                val bean = ThingHomeSdk.getDataInstance().getDeviceBean(devId)
                SceneActionV2().apply {
                    entityId = devId
                    entityName = raw["device_name"]?.toString()
                        ?.takeIf { it.isNotBlank() }
                        ?: bean?.name.orEmpty()
                    actionExecutor = "dpIssue"
                    executorProperty = hashMapOf<String, Any>(dpId to value)
                    isDevOnline = bean?.isOnline == true
                    productId = bean?.productId.orEmpty()
                    devIcon = bean?.iconUrl.orEmpty()
                }
            }
        }
        if (actions.size != rawActions.size) {
            result.success(sceneResult(false, "", "invalid_scene_action", "A scene action has no Tuya device, DP, or value"))
            return
        }

        val conditions = rawConditions.mapNotNull { raw ->
            if (raw["type"]?.toString() != "schedule") return@mapNotNull null
            val time = raw["time"]?.toString().orEmpty()
            if (time.isBlank()) return@mapNotNull null
            val date = raw["date"]?.toString()?.replace("-", "")
                ?.takeIf { it.length == 8 }
                ?: SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())
            val timezone = raw["timezone"]?.toString()?.takeIf { it.isNotBlank() }
                ?: TimeZone.getDefault().id
            val repeatType = raw["repeat_type"]?.toString().orEmpty()
            val recurrence = raw["recurrence_config"] as? Map<*, *> ?: emptyMap<Any?, Any?>()
            var loops = raw["loops"]?.toString()?.takeIf { it.length == 7 } ?: "0000000"
            var tuyaRepeatType = "onlyOnce"
            var monthLoops = ""
            var dayLoops = ""
            when (repeatType) {
                "once", "" -> {
                    loops = "0000000"
                    tuyaRepeatType = "onlyOnce"
                }
                "daily" -> {
                    loops = "1111111"
                    tuyaRepeatType = "everyDay"
                }
                "weekly" -> {
                    if (!loops.contains('1')) return@mapNotNull null
                    tuyaRepeatType = "weekly"
                }
                "monthly" -> {
                    loops = "0000000"
                    tuyaRepeatType = "custom"
                    monthLoops = "111111111111"
                    val mode = recurrence["monthly_mode"]?.toString()
                    val selectedDays = if (mode == "custom_dates") {
                        (recurrence["custom_month_days"] as? List<*>)
                            ?.mapNotNull { it?.toString()?.toIntOrNull() }
                            ?: emptyList()
                    } else {
                        listOf(recurrence["month_day"]?.toString()?.toIntOrNull() ?: 1)
                    }
                    dayLoops = tuyaDayLoops(selectedDays)
                }
                "yearly" -> {
                    loops = "0000000"
                    tuyaRepeatType = "custom"
                    val month = recurrence["yearly_month"]?.toString()?.toIntOrNull() ?: 1
                    val day = recurrence["yearly_day"]?.toString()?.toIntOrNull() ?: 1
                    monthLoops = (1..12).joinToString("") { if (it == month) "1" else "0" }
                    dayLoops = tuyaDayLoops(listOf(day))
                }
                else -> return@mapNotNull null
            }
            if (repeatType in setOf("monthly", "yearly") && dayLoops == "0") return@mapNotNull null

            val extraInfo = hashMapOf<String, Any?>(
                "repeatType" to tuyaRepeatType,
                "timeZoneId" to timezone,
                "loops" to loops,
            )
            if (monthLoops.isNotBlank()) extraInfo["monthLoops"] = monthLoops
            if (dayLoops.isNotBlank()) extraInfo["dayLoops"] = dayLoops
            val base = TimingConditionBuilder(
                timezone,
                loops,
                time,
                date,
            ).build() as ConditionBase
            base.extraInfo = extraInfo
            SceneConditionV2(base).apply {
                entityName = "Schedule"
                entityNameV2 = "Schedule / $tuyaRepeatType"
                exprDisplay = time
            }
        }
        if (conditions.size != rawConditions.size) {
            result.success(sceneResult(false, "", "invalid_scene_condition", "Scene v2 custom recurrence requires valid schedule conditions"))
            return
        }

        fun save(background: String) {
            val scene = NormalScene().apply {
                this.name = name
                this.background = background
                this.conditions = conditions
                this.actions = actions
                this.matchType = if (matchType == "any") SceneBean.MATCH_TYPE_OR else SceneBean.MATCH_TYPE_AND
                isEnabled = true
                scenarioRule = true
                isStickyOnTop = false
                ruleGenre = 2
            }
            ThingHomeSdk.getSceneServiceInstance().baseService().saveSceneV2(
                homeId,
                scene,
                object : ISceneResultCallback<SavedScene?> {
                    override fun onSuccess(saved: SavedScene?) {
                        val sceneId = saved?.ruleId.orEmpty()
                        if (sceneId.isBlank()) {
                            result.success(sceneResult(false, "", "empty_scene_id", "Tuya saved the scene without an ID"))
                        } else {
                            result.success(sceneResult(true, sceneId, "", "Tuya scene v2 saved"))
                        }
                    }

                    override fun onError(errorCode: String?, errorMessage: String?) {
                        result.success(sceneResult(false, "", safeTuyaErrorCode(errorCode), safeTuyaErrorMessage(errorCode, errorMessage)))
                    }
                },
            )
        }

        ThingHomeSdk.getSceneManagerInstance().getSceneBgs(
            object : IThingResultCallback<ArrayList<String>> {
                override fun onSuccess(backgrounds: ArrayList<String>?) = save(backgrounds?.firstOrNull().orEmpty())
                override fun onError(code: String?, error: String?) = save("")
            },
        )
    }

    private fun tuyaDayLoops(days: List<Int>): String {
        val bits = (1..31).joinToString("") { if (days.contains(it)) "1" else "0" }
        return BigInteger(bits, 2).toString()
    }

    private fun executeTuyaScene(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val sceneId = call.argument<String>("sceneId").orEmpty()
        if (sceneId.isBlank()) {
            result.success(sceneResult(false, "", "missing_scene_id", "Missing Tuya scene id"))
            return
        }
        ThingHomeSdk.newSceneInstance(sceneId).executeScene(sceneCallback(result, sceneId, "Tuya scene executed"))
    }

    private fun getTuyaSceneLogs(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(
                mapOf(
                    "success" to false,
                    "code" to "tuya_not_initialized",
                    "message" to DoctorBikeApplication.tuyaInitializationMessage,
                    "logs" to emptyList<Map<String, Any?>>(),
                )
            )
            return
        }
        val homeId = call.argument<String>("tuyaHomeId")?.toLongOrNull() ?: 0L
        val days = (call.argument<Int>("days") ?: 30).coerceIn(1, 90)
        if (homeId <= 0L) {
            result.success(
                mapOf(
                    "success" to false,
                    "code" to "missing_home_id",
                    "message" to "Missing Tuya home id",
                    "logs" to emptyList<Map<String, Any?>>(),
                )
            )
            return
        }
        val endTime = System.currentTimeMillis()
        val startTime = endTime - days * 24L * 60L * 60L * 1000L
        ThingHomeSdk.getSceneServiceInstance().logService().getSceneLogInfoAll(
            homeId,
            startTime,
            endTime,
            100,
            null,
            null,
            object : ISceneResultCallback<ExecuteLogList?> {
                override fun onSuccess(logList: ExecuteLogList?) {
                    val logs = logList?.datas.orEmpty().map { item ->
                        mapOf<String, Any?>(
                            "event_id" to item.eventId.orEmpty(),
                            "scene_id" to item.ruleId.orEmpty(),
                            "scene_name" to item.ruleName.orEmpty(),
                            "status" to when (item.execResult) {
                                1 -> "success"
                                2 -> "partial"
                                3 -> "running"
                                else -> "failed"
                            },
                            "message" to item.execResultMsg.orEmpty(),
                            "failure_code" to item.failureCode,
                            "failure_cause" to item.failureCause.orEmpty(),
                            "executed_at" to item.execTime,
                            "run_mode" to item.runMode.orEmpty(),
                        )
                    }
                    result.success(
                        mapOf(
                            "success" to true,
                            "code" to "",
                            "message" to "Tuya scene logs loaded",
                            "logs" to logs,
                        )
                    )
                }

                override fun onError(code: String?, error: String?) {
                    result.success(
                        mapOf(
                            "success" to false,
                            "code" to safeTuyaErrorCode(code),
                            "message" to safeTuyaErrorMessage(code, error),
                            "logs" to emptyList<Map<String, Any?>>(),
                        )
                    )
                }
            },
        )
    }

    private fun deleteTuyaScene(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val sceneId = call.argument<String>("sceneId").orEmpty()
        val homeId = call.argument<String>("tuyaHomeId")?.toLongOrNull() ?: 0L
        if (sceneId.isBlank() || homeId <= 0L) {
            result.success(sceneResult(false, "", "missing_scene_arguments", "Missing Tuya scene or home id"))
            return
        }
        ThingHomeSdk.getSceneServiceInstance().baseService().deleteSceneWithHomeId(
            homeId,
            sceneId,
            object : ISceneResultCallback<Boolean> {
                override fun onSuccess(deleted: Boolean) {
                    if (!deleted) {
                        result.success(sceneResult(false, sceneId, "scene_delete_rejected", "Tuya did not delete the scene"))
                    } else {
                        result.success(sceneResult(true, sceneId, "", "Tuya scene deleted"))
                    }
                }

                override fun onError(errorCode: String?, errorMessage: String?) {
                    if (errorCode.equals("PERMISSION_DENIED", ignoreCase = true)) {
                        verifyTuyaSceneAbsent(homeId, sceneId) { absent ->
                            if (absent) {
                                result.success(
                                    sceneResult(
                                        true,
                                        sceneId,
                                        "scene_already_absent",
                                        "Tuya scene is already absent",
                                    ),
                                )
                            } else {
                                result.success(
                                    sceneResult(
                                        false,
                                        sceneId,
                                        safeTuyaErrorCode(errorCode),
                                        safeTuyaErrorMessage(errorCode, errorMessage),
                                    ),
                                )
                            }
                        }
                    } else {
                        result.success(
                            sceneResult(
                                false,
                                sceneId,
                                safeTuyaErrorCode(errorCode),
                                safeTuyaErrorMessage(errorCode, errorMessage),
                            ),
                        )
                    }
                }
            },
        )
    }

    private fun verifyTuyaSceneAbsent(
        homeId: Long,
        sceneId: String,
        onComplete: (Boolean) -> Unit,
    ) {
        ThingHomeSdk.getSceneServiceInstance().baseService().getSimpleSceneAll(
            homeId,
            object : ISceneResultCallback<List<NormalScene>?> {
                override fun onSuccess(scenes: List<NormalScene>?) {
                    val availableScenes = scenes.orEmpty()
                    val target = availableScenes.firstOrNull { it.id == sceneId }
                    onComplete(target == null)
                }

                override fun onError(errorCode: String?, errorMessage: String?) {
                    onComplete(false)
                }
            },
        )
    }

    private fun setTuyaSceneEnabled(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val sceneId = call.argument<String>("sceneId").orEmpty()
        val enabled = call.argument<Boolean>("enabled") ?: true
        if (sceneId.isBlank()) {
            result.success(sceneResult(false, "", "missing_scene_id", "Missing Tuya scene id"))
            return
        }
        val scene = ThingHomeSdk.newSceneInstance(sceneId)
        val callback = sceneCallback(result, sceneId, if (enabled) "Tuya scene enabled" else "Tuya scene disabled")
        if (enabled) scene.enableScene(sceneId, callback) else scene.disableScene(sceneId, callback)
    }

    private fun sceneCallback(
        result: MethodChannel.Result,
        sceneId: String,
        successMessage: String,
    ) = object : IResultCallback {
        override fun onSuccess() {
            result.success(sceneResult(true, sceneId, "", successMessage))
        }

        override fun onError(code: String?, error: String?) {
            result.success(sceneResult(false, sceneId, safeTuyaErrorCode(code), safeTuyaErrorMessage(code, error)))
        }
    }

    private fun sceneResult(success: Boolean, sceneId: String, code: String, message: String) = mapOf(
        "success" to success,
        "scene_id" to sceneId,
        "code" to code,
        "message" to message,
    )

    private fun renameTuyaDevice(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(deviceResult(false, "tuya_not_initialized", DoctorBikeApplication.tuyaInitializationMessage, null))
            return
        }

        val devId = call.argument<String>("tuyaDeviceId") ?: ""
        val name = call.argument<String>("name") ?: ""
        if (devId.isBlank() || name.isBlank()) {
            result.success(deviceResult(false, "missing_rename_arguments", "Missing Tuya device id or name", null))
            return
        }

        val device = ThingHomeSdk.newDeviceInstance(devId)
        device.renameDevice(name, object : IResultCallback {
            override fun onSuccess() {
                val bean = ThingHomeSdk.getDataInstance().getDeviceBean(devId)
                result.success(deviceResult(true, "", "Device renamed", bean))
                device.onDestroy()
            }

            override fun onError(code: String?, error: String?) {
                result.success(deviceResult(false, safeTuyaErrorCode(code), safeTuyaErrorMessage(code, error), ThingHomeSdk.getDataInstance().getDeviceBean(devId)))
                device.onDestroy()
            }
        })
    }

    private fun removeTuyaDevice(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(deviceResult(false, "tuya_not_initialized", DoctorBikeApplication.tuyaInitializationMessage, null))
            return
        }

        val devId = call.argument<String>("tuyaDeviceId") ?: ""
        val homeId = call.argument<String>("tuyaHomeId") ?: ""
        if (devId.isBlank()) {
            result.success(deviceResult(false, "missing_device_id", "Missing Tuya device id", null))
            return
        }

        withTuyaDeviceBean(devId, homeId, result) { bean ->
            val device = ThingHomeSdk.newDeviceInstance(devId)
            device.removeDevice(object : IResultCallback {
                override fun onSuccess() {
                    result.success(deviceResult(true, "", "Device removed", bean))
                    device.onDestroy()
                }

                override fun onError(code: String?, error: String?) {
                    result.success(
                        deviceResult(
                            false,
                            safeTuyaErrorCode(code),
                            safeTuyaErrorMessage(code, error),
                            ThingHomeSdk.getDataInstance().getDeviceBean(devId),
                        )
                    )
                    device.onDestroy()
                }
            })
        }
    }

    private fun publishTuyaDps(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!DoctorBikeApplication.tuyaInitialized) {
            result.success(deviceResult(false, "tuya_not_initialized", DoctorBikeApplication.tuyaInitializationMessage, null))
            return
        }

        val devId = call.argument<String>("tuyaDeviceId") ?: ""
        val homeId = call.argument<String>("tuyaHomeId") ?: ""
        val requestedDpId = call.argument<String>("dpId") ?: ""
        val requestedCode = call.argument<String>("code") ?: ""
        val requestedType = call.argument<String>("type") ?: ""
        val requestedValue = call.argument<Any?>("value")
        if (devId.isBlank() || requestedDpId.isBlank()) {
            result.success(deviceResult(false, "missing_dps_arguments", "Missing Tuya device id or DP id", null))
            return
        }

        withTuyaDeviceBean(devId, homeId, result) { bean ->
            val schema = resolveWritableSchema(bean, requestedDpId, requestedCode)
            if (schema == null) {
                val response = deviceResult(false, "unsupported_or_read_only_dp", "No writable Tuya function matched DP $requestedDpId / $requestedCode", bean).toMutableMap()
                response["submitted"] = mapOf(
                    "dp_id" to requestedDpId,
                    "code" to requestedCode,
                    "type" to requestedType,
                    "value_type" to (requestedValue?.javaClass?.simpleName ?: "null"),
                )
                result.success(response)
                return@withTuyaDeviceBean
            }

            val validation = validateTuyaValue(schema, requestedValue)
            if (!validation.first) {
                val response = deviceResult(false, "invalid_dp_value", validation.second ?: "Invalid Tuya DP value", bean).toMutableMap()
                response["resolved_function"] = mapSchemaBean(schema)
                response["submitted"] = mapOf(
                    "dp_id" to requestedDpId,
                    "code" to requestedCode,
                    "type" to requestedType,
                    "value_type" to (requestedValue?.javaClass?.simpleName ?: "null"),
                )
                result.success(response)
                return@withTuyaDeviceBean
            }

            val publishDpId = schema.id?.takeIf { it.isNotBlank() } ?: requestedDpId
            val dps = linkedMapOf<String, Any?>(publishDpId to requestedValue)
            val device = ThingHomeSdk.newDeviceInstance(devId)
            val payload = JSONObject(dps).toString()
            device.publishDps(payload, object : IResultCallback {
                override fun onSuccess() {
                    val bean = ThingHomeSdk.getDataInstance().getDeviceBean(devId)
                    val response = deviceResult(true, "", "DPS command published", bean).toMutableMap()
                    response["resolved_function"] = mapSchemaBean(schema)
                    val merged = linkedMapOf<String, Any?>()
                    if (bean?.dps != null) merged.putAll(bean.dps)
                    merged.putAll(dps)
                    response["dps"] = merged
                    response["online"] = bean?.isOnline == true
                    result.success(response)
                    device.onDestroy()
                }

                override fun onError(code: String?, error: String?) {
                    val latestBean = ThingHomeSdk.getDataInstance().getDeviceBean(devId)
                    val response = deviceResult(false, safeTuyaErrorCode(code), safeTuyaErrorMessage(code, error), latestBean).toMutableMap()
                    response["resolved_function"] = mapSchemaBean(schema)
                    response["submitted"] = mapOf(
                        "dp_id" to publishDpId,
                        "code" to (schema.code ?: requestedCode),
                        "type" to (schemaDataType(schema).ifBlank { requestedType }),
                        "value_type" to (requestedValue?.javaClass?.simpleName ?: "null"),
                    )
                    result.success(response)
                    device.onDestroy()
                }
            })
        }
    }

    private fun withTuyaDeviceBean(
        devId: String,
        homeId: String,
        result: MethodChannel.Result,
        onReady: (DeviceBean) -> Unit,
    ) {
        val cached = ThingHomeSdk.getDataInstance().getDeviceBean(devId)
        if (cached != null) {
            onReady(cached)
            return
        }

        val tuyaHomeId = homeId.toLongOrNull()
        if (tuyaHomeId == null || tuyaHomeId <= 0L) {
            result.success(
                deviceResult(
                    false,
                    "device_not_found",
                    "Device was not found in Tuya cache and no Tuya home id was provided for refresh",
                    null,
                )
            )
            return
        }

        val home = ThingHomeSdk.newHomeInstance(tuyaHomeId)
        home.getHomeDetail(object : IThingHomeResultCallback {
            override fun onSuccess(bean: HomeBean) {
                val refreshed = ThingHomeSdk.getDataInstance().getDeviceBean(devId)
                if (refreshed == null) {
                    result.success(
                        deviceResult(
                            false,
                            "device_not_found",
                            "Device was not found in Tuya cache after home refresh",
                            null,
                        )
                    )
                    home.onDestroy()
                    return
                }
                onReady(refreshed)
                home.onDestroy()
            }

            override fun onError(code: String?, error: String?) {
                result.success(
                    deviceResult(
                        false,
                        safeTuyaErrorCode(code),
                        safeTuyaErrorMessage(code, error),
                        null,
                    )
                )
                home.onDestroy()
            }
        })
    }

    private fun resolveWritableSchema(
        deviceBean: DeviceBean?,
        dpId: String,
        code: String,
    ): com.thingclips.smart.android.device.bean.SchemaBean? {
        val schemaMap = deviceBean?.schemaMap
        val direct = schemaMap?.get(dpId)
        if (direct != null && isWritableSchema(direct) && (code.isBlank() || direct.code == code || direct.id == dpId)) {
            return direct
        }
        val fromMap = schemaMap?.values?.firstOrNull { schema ->
            isWritableSchema(schema) && (schema.id == dpId || schema.code == code)
        }
        if (fromMap != null) return fromMap

        return parseSchemaList(deviceBean?.schema).firstOrNull { schema ->
            isWritableSchema(schema) && (schema.id == dpId || schema.code == code)
        }
    }

    private fun parseSchemaList(rawSchema: String?): List<com.thingclips.smart.android.device.bean.SchemaBean> {
        if (rawSchema.isNullOrBlank()) return emptyList()
        return runCatching {
            val array = JSONArray(rawSchema)
            (0 until array.length()).mapNotNull { index ->
                val item = array.optJSONObject(index) ?: return@mapNotNull null
                com.thingclips.smart.android.device.bean.SchemaBean().also { schema ->
                    schema.id = item.opt("id")?.toString() ?: ""
                    schema.code = item.optString("code")
                    schema.name = item.optString("name")
                    schema.mode = item.optString("mode")
                    schema.type = item.optString("type")
                    schema.property = item.opt("property")?.let { property ->
                        if (property is JSONObject) property.toString() else property.toString()
                    } ?: ""
                    schema.schemaType = item.optString("schemaType")
                    schema.iconname = item.optString("iconname")
                }
            }
        }.getOrElse { emptyList() }
    }

    private fun isWritableSchema(schema: com.thingclips.smart.android.device.bean.SchemaBean): Boolean {
        return (schema.mode ?: "").lowercase().contains("w")
    }

    private fun validateTuyaValue(
        schema: com.thingclips.smart.android.device.bean.SchemaBean,
        value: Any?,
    ): Pair<Boolean, String?> {
        return when (schemaDataType(schema)) {
            "bool" -> Pair(value is Boolean, "Expected boolean for ${schema.code}")
            "enum" -> {
                val range = runCatching {
                    JSONObject(schema.property ?: "{}").optJSONArray("range")
                }.getOrNull()
                val submitted = value?.toString()
                val valid = submitted != null && (range == null || (0 until range.length()).any { range.optString(it) == submitted })
                Pair(valid, "Invalid enum value for ${schema.code}")
            }
            "value" -> {
                val number = value as? Number ?: return Pair(false, "Expected numeric value for ${schema.code}")
                val property = runCatching { JSONObject(schema.property ?: "{}") }.getOrNull()
                val min = property?.optDouble("min", Double.NaN)
                val max = property?.optDouble("max", Double.NaN)
                val submitted = number.toDouble()
                if (min != null && !min.isNaN() && submitted < min) return Pair(false, "${schema.code} is below min $min")
                if (max != null && !max.isNaN() && submitted > max) return Pair(false, "${schema.code} is above max $max")
                Pair(true, null)
            }
            "string" -> Pair(value is String, "Expected string for ${schema.code}")
            else -> Pair(false, "Unsupported Tuya DP type ${schemaDataType(schema)} for ${schema.code}")
        }
    }

    private fun schemaDataType(schema: com.thingclips.smart.android.device.bean.SchemaBean): String {
        val propertyType = runCatching {
            JSONObject(schema.property ?: "{}").optString("type")
        }.getOrNull()?.takeIf { it.isNotBlank() }
        if (propertyType != null) return propertyType.lowercase()
        val rawType = (schema.type ?: "").lowercase()
        return if (rawType == "obj") "" else rawType
    }

    private fun mapSchemaBean(schema: com.thingclips.smart.android.device.bean.SchemaBean): Map<String, Any?> {
        return mapOf(
            "id" to (schema.id ?: ""),
            "code" to (schema.code ?: ""),
            "name" to (schema.name ?: ""),
            "mode" to (schema.mode ?: ""),
            "type" to schemaDataType(schema),
            "raw_type" to (schema.type ?: ""),
            "property" to (schema.property ?: ""),
            "schema_type" to (schema.schemaType ?: ""),
        )
    }
    private fun safeTuyaErrorCode(code: String?): String {
        return code?.takeIf { it.isNotBlank() } ?: "tuya_error"
    }

    private fun safeTuyaErrorMessage(error: String?): String {
        return safeTuyaErrorMessage(null, error)
    }

    private fun safeTuyaErrorMessage(code: String?, error: String?): String {
        val clean = error?.takeIf { it.isNotBlank() }
        if (clean != null) return clean
        return when (safeTuyaErrorCode(code)) {
            "11001" -> "Tuya error 11001: Invalid command format"
            "11002" -> "Tuya error 11002: Device removed"
            "11004" -> "Tuya error 11004: Invalid signature"
            "11005" -> "Tuya error 11005: Failed to send data"
            "11009" -> "Tuya error 11009: Empty data"
            "10203" -> "Tuya error 10203: Device offline"
            else -> "Tuya returned an empty error message"
        }
    }
    private fun deviceResult(
        success: Boolean,
        code: String,
        message: String,
        deviceBean: DeviceBean?
    ): Map<String, Any?> {
        return mapOf(
            "success" to success,
            "code" to safeTuyaErrorCode(code),
            "message" to message,
            "device" to if (deviceBean != null) mapDeviceBean(deviceBean) else emptyMap<String, Any?>(),
            "dps" to (deviceBean?.dps ?: emptyMap<String, Any?>()),
            "online" to (deviceBean?.isOnline == true),
        )
    }
    private fun mapScanDeviceBean(device: ScanDeviceBean): Map<String, Any?> {
        return mapOf(
            "id" to (device.id ?: ""),
            "name" to (device.name ?: ""),
            "provider_name" to (device.providerName ?: ""),
            "config_type" to (device.configType ?: ""),
            "product_id" to (device.productId ?: ""),
            "uuid" to (device.uuid ?: ""),
            "mac" to (device.mac ?: ""),
            "address" to (device.address ?: ""),
            "device_type" to device.deviceType,
            "flag" to device.flag,
            "rssi" to device.rssi,
            "is_bind" to device.getIsbind(),
            "is_share" to device.isShare
        )
    }

    private fun scanDeviceBeanFromMap(map: Map<String, Any?>): ScanDeviceBean {
        val bean = ScanDeviceBean()
        bean.id = map["id"]?.toString() ?: ""
        bean.name = map["name"]?.toString() ?: ""
        bean.providerName = map["provider_name"]?.toString() ?: ""
        bean.configType = map["config_type"]?.toString() ?: ""
        bean.productId = map["product_id"]?.toString() ?: ""
        bean.uuid = map["uuid"]?.toString() ?: ""
        bean.mac = map["mac"]?.toString() ?: ""
        bean.address = map["address"]?.toString() ?: ""
        bean.deviceType = (map["device_type"] as? Number)?.toInt() ?: 0
        bean.flag = (map["flag"] as? Number)?.toInt() ?: 0
        bean.rssi = (map["rssi"] as? Number)?.toInt() ?: 0
        bean.setShare(map["is_share"] == true)
        bean.setIsbind(map["is_bind"] == true)
        return bean
    }
    private fun stopSmartHomeActivator() {
        runCatching { activeSmartHomeActivator?.stop() }
        runCatching { activeSmartHomeActivator?.onDestroy() }
        activeSmartHomeActivator = null
    }

    private fun mapDeviceBean(device: DeviceBean): Map<String, Any?> {
        return mapOf(
            "tuya_device_id" to (device.devId ?: ""),
            "tuya_home_id" to deviceHomeId(device),
            "tuya_product_id" to device.productId,
            "tuya_uuid" to device.uuid,
            "name" to (device.name ?: "Smart device"),
            "category" to device.category,
            "product_name" to (device.productId ?: device.category ?: ""),
            "icon" to device.iconUrl,
            "protocol" to "wifi",
            "online" to (device.isOnline == true),
            "last_status" to (device.dps ?: emptyMap<String, Any?>()),
            "schema_map" to mapSchemaMap(device.schemaMap),
            "schema" to (device.schema ?: ""),
        )
    }

    private fun deviceHomeId(device: DeviceBean): String {
        val getterValue = runCatching {
            val getter = device.javaClass.methods.firstOrNull { method ->
                method.parameterTypes.isEmpty() &&
                    (method.name == "getHomeId" || method.name == "getHomeID")
            }
            getter?.invoke(device)?.toString()
        }.getOrNull()
        if (!getterValue.isNullOrBlank() && getterValue != "0") return getterValue

        val fieldValue = runCatching {
            val field = device.javaClass.declaredFields.firstOrNull { field ->
                field.name == "homeId" || field.name == "homeID"
            }
            field?.isAccessible = true
            field?.get(device)?.toString()
        }.getOrNull()
        if (!fieldValue.isNullOrBlank() && fieldValue != "0") return fieldValue

        return ""
    }

    private fun mapSchemaMap(schemaMap: Map<String, com.thingclips.smart.android.device.bean.SchemaBean>?): Map<String, Any?> {
        if (schemaMap == null) return emptyMap()
        return schemaMap.mapValues { (_, schema) -> mapSchemaBean(schema) }
    }
    private fun checkAvailability(): Map<String, Any> {
        val manager = BiometricManager.from(this)
        val strongCode = manager.canAuthenticate(strong)
        val weakCode = manager.canAuthenticate(weak)
        val credentialCode = manager.canAuthenticate(strongOrCredential)
        val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val deviceSecure = keyguardManager.isDeviceSecure
        val available = strongCode == BiometricManager.BIOMETRIC_SUCCESS ||
            weakCode == BiometricManager.BIOMETRIC_SUCCESS ||
            credentialCode == BiometricManager.BIOMETRIC_SUCCESS ||
            deviceSecure
        val code = when {
            strongCode == BiometricManager.BIOMETRIC_SUCCESS -> strongCode
            weakCode == BiometricManager.BIOMETRIC_SUCCESS -> weakCode
            credentialCode == BiometricManager.BIOMETRIC_SUCCESS -> credentialCode
            deviceSecure -> 0
            else -> strongCode
        }
        return mapOf(
            "available" to available,
            "code" to code,
            "message" to messageForCode(code),
        )
    }

    private fun handleKeyguardActivityResult(resultCode: Int, mode: String) {
        if (isKeyguardAuthenticationSuccess(resultCode)) {
            completeKeyguard(true, 0, "تم التحقق بنجاح", mode)
        } else {
            completeKeyguard(
                success = false,
                code = "user_cancelled_or_not_completed",
                message = "تم إلغاء التحقق أو لم يتم إكمال قفل الجهاز",
                mode = mode,
            )
        }
    }

    /** Some Samsung/One UI builds return vendor-specific positive codes on success. */
    private fun isKeyguardAuthenticationSuccess(resultCode: Int): Boolean {
        if (resultCode == Activity.RESULT_OK) return true
        return resultCode > 0
    }

    private fun authenticate(result: MethodChannel.Result, authenticators: Int, mode: String) {
        logAvailability(mode, authenticators)
        val availabilityCode = BiometricManager.from(this).canAuthenticate(authenticators)
        if (availabilityCode != BiometricManager.BIOMETRIC_SUCCESS) {
            result.success(
                mapOf(
                    "success" to false,
                    "available" to false,
                    "code" to availabilityCode,
                    "message" to messageForCode(availabilityCode),
                    "mode" to mode,
                )
            )
            return
        }

        val completed = AtomicBoolean(false)
        val executor = ContextCompat.getMainExecutor(this)
        val prompt = BiometricPrompt(
            this,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                    super.onAuthenticationSucceeded(authResult)
                    Log.d("DrBikeBiometric", "Native authentication succeeded mode=$mode")
                    if (completed.compareAndSet(false, true)) {
                        result.success(
                            mapOf(
                                "success" to true,
                                "available" to true,
                                "code" to 0,
                                "message" to "تم التحقق بنجاح",
                                "mode" to mode,
                            )
                        )
                    }
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    super.onAuthenticationError(errorCode, errString)
                    Log.d("DrBikeBiometric", "Native authentication error mode=$mode code=$errorCode message=$errString")
                    if (completed.compareAndSet(false, true)) {
                        result.success(
                            mapOf(
                                "success" to false,
                                "available" to true,
                                "code" to errorCode,
                                "message" to errString.toString(),
                                "mode" to mode,
                            )
                        )
                    }
                }

                override fun onAuthenticationFailed() {
                    super.onAuthenticationFailed()
                    Log.d("DrBikeBiometric", "Native authentication failed mode=$mode; allowing retry")
                }
            },
        )

        val promptBuilder = BiometricPrompt.PromptInfo.Builder()
            .setTitle("تأكيد الهوية")
            .setSubtitle(subtitleForMode(mode))
            .setAllowedAuthenticators(authenticators)

        if (authenticators and deviceCredential == 0) {
            promptBuilder.setNegativeButtonText("إلغاء")
        }

        val promptInfo = promptBuilder.build()

        Log.d(
            "DrBikeBiometric",
            "Before prompt post mode=$mode lifecycle=${lifecycle.currentState} " +
                "hasFocus=${window?.decorView?.hasWindowFocus()} isFinishing=$isFinishing isDestroyed=$isDestroyed"
        )
        runOnUiThread {
            window.decorView.postDelayed({
                Log.d(
                    "DrBikeBiometric",
                    "Inside prompt post mode=$mode lifecycle=${lifecycle.currentState} " +
                        "hasFocus=${window?.decorView?.hasWindowFocus()} isFinishing=$isFinishing isDestroyed=$isDestroyed"
                )
                if (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) || isFinishing || isDestroyed) {
                    if (completed.compareAndSet(false, true)) {
                        result.success(
                            mapOf(
                                "success" to false,
                                "available" to true,
                                "code" to -100,
                                "message" to "الشاشة غير جاهزة لفتح نافذة البصمة، حاول مرة أخرى",
                                "mode" to mode,
                            )
                        )
                    }
                    return@postDelayed
                }

                Log.d("DrBikeBiometric", "Showing native biometric prompt mode=$mode authenticators=$authenticators")
                try {
                    prompt.authenticate(promptInfo)
                } catch (e: Exception) {
                    Log.d("DrBikeBiometric", "Native authenticate exception mode=$mode message=${e.message}")
                    if (completed.compareAndSet(false, true)) {
                        result.success(
                            mapOf(
                                "success" to false,
                                "available" to true,
                                "code" to "authenticate_exception",
                                "message" to (e.message ?: "تعذر فتح نافذة البصمة"),
                                "mode" to mode,
                            )
                        )
                    }
                }
            }, 500)
        }
    }

    private fun authenticateKeyguard(result: MethodChannel.Result) {
        authenticateKeyguardDirect(result, mode = "keyguard")
    }

    private fun authenticateKeyguardDirect(result: MethodChannel.Result, mode: String = "keyguardDirect") {
        val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        Log.d(
            "DrBikeBiometric",
            "Keyguard start mode=$mode lifecycle=${lifecycle.currentState} hasFocus=${window?.decorView?.hasWindowFocus()} " +
                "isFinishing=$isFinishing isDestroyed=$isDestroyed isDeviceSecure=${keyguardManager.isDeviceSecure}"
        )

        if (!keyguardManager.isDeviceSecure) {
            result.success(
                mapOf(
                    "success" to false,
                    "available" to false,
                    "code" to "device_not_secure",
                    "message" to "يرجى تفعيل قفل الشاشة من إعدادات الجهاز",
                    "mode" to mode,
                )
            )
            return
        }

        if (pendingKeyguardResult != null) {
            result.success(
                mapOf(
                    "success" to false,
                    "available" to true,
                    "code" to "keyguard_in_progress",
                    "message" to "عملية التحقق قيد التنفيذ",
                    "mode" to mode,
                )
            )
            return
        }

        val intent = keyguardManager.createConfirmDeviceCredentialIntent(
            "تأكيد الهوية",
            "استخدم قفل الجهاز لتسجيل الدخول"
        )

        if (intent == null) {
            launchKeyguardProxyFallback(result, mode)
            return
        }

        pendingKeyguardResult = result
        pendingKeyguardMode = mode
        runOnUiThread {
            window.decorView.postDelayed({
                Log.d(
                    "DrBikeBiometric",
                    "Keyguard post mode=$mode lifecycle=${lifecycle.currentState} hasFocus=${window?.decorView?.hasWindowFocus()} " +
                        "isFinishing=$isFinishing isDestroyed=$isDestroyed"
                )
                if (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) || isFinishing || isDestroyed) {
                    completeKeyguard(
                        success = false,
                        code = "activity_not_resumed",
                        message = "الشاشة غير جاهزة لفتح نافذة البصمة، حاول مرة أخرى",
                        mode = mode,
                    )
                    return@postDelayed
                }
                try {
                    Log.d("DrBikeBiometric", "Before keyguardDirectLauncher.launch mode=$mode")
                    keyguardLaunchStartedAt = System.currentTimeMillis()
                    keyguardDirectLauncher.launch(intent)
                    Log.d("DrBikeBiometric", "After keyguardDirectLauncher.launch mode=$mode")
                } catch (e: Exception) {
                    Log.d("DrBikeBiometric", "Keyguard launch exception mode=$mode message=${e.message}")
                    launchKeyguardProxyFallback(result, mode)
                }
            }, 500)
        }
    }

    private var pendingKeyguardMode: String = "keyguard"

    private fun launchKeyguardProxyFallback(result: MethodChannel.Result, mode: String) {
        Log.d("DrBikeBiometric", "Falling back to proxy keyguard mode=$mode")
        if (pendingKeyguardResult != null) {
            result.success(
                mapOf(
                    "success" to false,
                    "available" to true,
                    "code" to "keyguard_in_progress",
                    "message" to "عملية التحقق قيد التنفيذ",
                    "mode" to "keyguardProxy",
                )
            )
            return
        }
        pendingKeyguardResult = result
        pendingKeyguardMode = "keyguardProxy"
        runOnUiThread {
            window.decorView.postDelayed({
                if (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) || isFinishing || isDestroyed) {
                    completeKeyguard(
                        success = false,
                        code = "activity_not_resumed",
                        message = "الشاشة غير جاهزة لفتح نافذة البصمة، حاول مرة أخرى",
                        mode = "keyguardProxy",
                    )
                    return@postDelayed
                }
                try {
                    keyguardLaunchStartedAt = System.currentTimeMillis()
                    biometricProxyLauncher.launch(Intent(this, BiometricProxyActivity::class.java))
                } catch (e: Exception) {
                    completeKeyguard(
                        success = false,
                        code = "proxy_launch_exception",
                        message = e.message ?: "تعذر فتح شاشة قفل الجهاز",
                        mode = "keyguardProxy",
                    )
                }
            }, 500)
        }
    }

    private fun openSecuritySettings(result: MethodChannel.Result) {
        try {
            Log.d("DrBikeBiometric", "Opening Android security settings")
            startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
            result.success(
                mapOf(
                    "success" to true,
                    "available" to true,
                    "code" to 0,
                    "message" to "تم فتح إعدادات الأمان",
                    "mode" to "securitySettings",
                )
            )
        } catch (e: Exception) {
            Log.d("DrBikeBiometric", "Open security settings exception message=${e.message}")
            result.success(
                mapOf(
                    "success" to false,
                    "available" to false,
                    "code" to "security_settings_exception",
                    "message" to (e.message ?: "تعذر فتح إعدادات الأمان"),
                    "mode" to "securitySettings",
                )
            )
        }
    }

    private fun completeKeyguard(
        success: Boolean,
        code: Any,
        message: String,
        mode: String = pendingKeyguardMode,
    ) {
        val result = pendingKeyguardResult
        pendingKeyguardResult = null
        pendingKeyguardMode = "keyguard"
        keyguardLaunchStartedAt = 0L
        result?.success(
            mapOf(
                "success" to success,
                "available" to true,
                "code" to code,
                "message" to message,
                "mode" to mode,
            )
        )
    }

    private fun logAvailability(mode: String, authenticators: Int) {
        val code = BiometricManager.from(this).canAuthenticate(authenticators)
        Log.d(
            "DrBikeBiometric",
            "canAuthenticate mode=$mode authenticators=$authenticators code=$code message=${messageForCode(code)}"
        )
        Log.d("DrBikeBiometric", "canAuthenticate strong code=${BiometricManager.from(this).canAuthenticate(strong)}")
        Log.d("DrBikeBiometric", "canAuthenticate weak code=${BiometricManager.from(this).canAuthenticate(weak)}")
        Log.d("DrBikeBiometric", "canAuthenticate credential code=${BiometricManager.from(this).canAuthenticate(deviceCredential)}")
        Log.d("DrBikeBiometric", "canAuthenticate strongOrCredential code=${BiometricManager.from(this).canAuthenticate(strongOrCredential)}")
    }

    private fun subtitleForMode(mode: String): String {
        return when (mode) {
            "strong" -> "استخدم بصمة قوية لتسجيل الدخول"
            "weak" -> "استخدم البصمة أو الوجه لتسجيل الدخول"
            "deviceCredential" -> "استخدم قفل الجهاز لتسجيل الدخول"
            "strongOrCredential" -> "استخدم البصمة أو قفل الجهاز لتسجيل الدخول"
            else -> "استخدم البصمة أو قفل الجهاز لتسجيل الدخول"
        }
    }

    private fun messageForCode(code: Int): String {
        return when (code) {
            BiometricManager.BIOMETRIC_SUCCESS -> "المصادقة الحيوية متاحة"
            BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE -> "جهازك لا يدعم البصمة أو التعرف على الوجه"
            BiometricManager.BIOMETRIC_ERROR_HW_UNAVAILABLE -> "مستشعر البصمة غير متاح حالياً"
            BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> "يرجى تفعيل البصمة أو قفل الشاشة من إعدادات الجهاز أولاً"
            BiometricManager.BIOMETRIC_ERROR_SECURITY_UPDATE_REQUIRED -> "يلزم تحديث أمان الجهاز لتفعيل البصمة"
            BiometricManager.BIOMETRIC_ERROR_UNSUPPORTED -> "طريقة التحقق غير مدعومة على هذا الجهاز"
            BiometricManager.BIOMETRIC_STATUS_UNKNOWN -> "حالة المصادقة الحيوية غير معروفة"
            else -> "تعذر التحقق من توفر البصمة"
        }
    }
}



