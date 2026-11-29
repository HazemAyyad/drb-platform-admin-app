package com.application.doctorbike

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

class EmployeeWifiPresenceService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    @Volatile private var running = false
    @Volatile private var identity: TenantPresenceIdentity? = null
    @Volatile private var activeConnection: HttpURLConnection? = null
    private var expiryTask: Runnable? = null
    @Volatile private var retryAfterMillis = 0L
    private var consecutiveFailures = 0

    private val tick = object : Runnable {
        override fun run() {
            sendPresence()
            if (running) {
                handler.postDelayed(this, INTERVAL_MS)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            TenantPresenceStorage.clear(this)
            stopSelf()
            return START_NOT_STICKY
        }

        val incoming = TenantPresenceStorage.load(this)
        if (incoming == null || !incoming.validAt(System.currentTimeMillis())) {
            TenantPresenceStorage.clear(this)
            stopSelf()
            return START_NOT_STICKY
        }
        activeConnection?.disconnect()
        identity = incoming
        expiryTask?.let { handler.removeCallbacks(it) }
        expiryTask = Runnable { if (identity === incoming) stop(this) }.also {
            handler.postDelayed(it, incoming.expiresAt - System.currentTimeMillis())
        }
        consecutiveFailures = 0
        retryAfterMillis = 0L

        startForeground(NOTIFICATION_ID, notification())
        if (!running) {
            running = true
            handler.removeCallbacks(tick)
            handler.post(tick)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        handler.removeCallbacks(tick)
        expiryTask?.let { handler.removeCallbacks(it) }
        identity = null
        activeConnection?.disconnect()
        executor.shutdownNow()
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun current(captured: TenantPresenceIdentity): Boolean =
        running && identity === captured && captured.validAt(System.currentTimeMillis())

    private fun sendPresence() {
        val captured = identity ?: return
        if (!captured.validAt(System.currentTimeMillis())) {
            stop(this)
            return
        }
        if (System.currentTimeMillis() < retryAfterMillis) return
        val status = readNetworkStatus()
        executor.execute {
            if (!current(captured)) return@execute
            var connection: HttpURLConnection? = null
            try {
                connection = (URL(captured.baseUrl + "employee/wifi-presence").openConnection() as HttpURLConnection).apply {
                    instanceFollowRedirects = false
                    requestMethod = "POST"
                    connectTimeout = 15000
                    readTimeout = 15000
                    doOutput = true
                    setRequestProperty("Accept", "application/json")
                    setRequestProperty("Content-Type", "application/json")
                    setRequestProperty("Authorization", "Bearer ${captured.token}")
                    setRequestProperty("X-Store-ID", captured.storeId)
                }
                activeConnection = connection
                if (!current(captured)) return@execute
                val body = JSONObject().apply {
                    put("connected", status.ssid != null)
                    put("network_connected", status.networkConnected)
                    put("connection_type", status.connectionType)
                    status.ssid?.let { put("ssid", it) }
                }
                OutputStreamWriter(connection.outputStream).use { it.write(body.toString()) }
                val code = connection.responseCode
                if (!current(captured)) return@execute
                when {
                    code in 200..299 -> { consecutiveFailures = 0; retryAfterMillis = 0L }
                    code == 401 || code == 403 || code == 419 -> handler.post {
                        if (identity === captured) stop(this)
                    }
                    else -> pauseAfterFailure(connection.getHeaderField("Retry-After"))
                }
                Log.d(TAG, "presence response=$code")
            } catch (_: Exception) {
                if (current(captured)) pauseAfterFailure(null)
            } finally {
                connection?.disconnect()
                if (activeConnection === connection) activeConnection = null
            }
        }
    }

    private fun pauseAfterFailure(retryAfter: String?) {
        consecutiveFailures = (consecutiveFailures + 1).coerceAtMost(5)
        val now = System.currentTimeMillis()
        val serverDelay = retryAfter?.trim()?.let { value ->
            value.toLongOrNull()?.coerceIn(0L, 86400L)?.times(1000L)
                ?: runCatching {
                    SimpleDateFormat("EEE, dd MMM yyyy HH:mm:ss zzz", Locale.US)
                        .apply { timeZone = TimeZone.getTimeZone("GMT") }
                        .parse(value)?.time?.minus(now)
                }.getOrNull()
        } ?: 0L
        val backoff = (INTERVAL_MS * (1L shl (consecutiveFailures - 1)))
            .coerceAtMost(15 * INTERVAL_MS)
        retryAfterMillis = now + maxOf(backoff, serverDelay)
    }

    private fun readNetworkStatus(): WifiPresenceStatus {
        val connectivityManager =
            getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val network = connectivityManager.activeNetwork
        val caps = connectivityManager.getNetworkCapabilities(network)
        val hasNetwork = caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
        val isWifi = caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true

        if (!isWifi) {
            return WifiPresenceStatus(
                networkConnected = hasNetwork,
                connectionType = if (hasNetwork) "mobile" else "none",
                ssid = null,
            )
        }

        val wifiManager =
            applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        val raw = wifiManager.connectionInfo?.ssid
        return WifiPresenceStatus(
            networkConnected = hasNetwork,
            connectionType = if (hasNetwork) "wifi" else "none",
            ssid = normalizeSsid(raw),
        )
    }

    private fun normalizeSsid(raw: String?): String? {
        var ssid = raw?.trim()
        if (ssid.isNullOrBlank() || ssid == "<unknown ssid>") return null
        if ((ssid.startsWith("\"") && ssid.endsWith("\"")) ||
            (ssid.startsWith("'") && ssid.endsWith("'"))) {
            ssid = ssid.substring(1, ssid.length - 1).trim()
        }
        return ssid.ifBlank { null }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "حضور الدوام",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "إشعار ثابت لتسجيل الدخول والعد التنازلي للانصراف"
            setShowBadge(false)
        }
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(channel)
    }

    private fun notification(): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pendingIntent = launchIntent?.let {
            PendingIntent.getActivity(
                this,
                0,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("دوامك اليومي")
            .setContentText("تابع دوامك ومهامك اليومية")
            .setStyle(
                NotificationCompat.BigTextStyle()
                    .setBigContentTitle("دوامك اليومي")
                    .bigText("تابع دوامك ومهامك اليومية")
                    .setSummaryText("حضور الدوام")
            )
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setShowWhen(false)
            .build()
    }

    private data class WifiPresenceStatus(
        val networkConnected: Boolean,
        val connectionType: String,
        val ssid: String?,
    )

    companion object {
        private const val TAG = "DrBikeWifiPresence"
        private const val CHANNEL_ID = "dr_bike_employee_attendance_status"
        private const val NOTIFICATION_ID = 2409
        private const val INTERVAL_MS = 60_000L
        private const val ACTION_STOP = "com.application.doctorbike.STOP_WIFI_PRESENCE"

        fun start(context: Context, arguments: Map<*, *>): Boolean {
            val identity = TenantPresenceIdentity.parse(arguments, System.currentTimeMillis()) ?: return false
            if (!TenantPresenceStorage.save(context, identity)) return false
            return try {
                val intent = Intent(context, EmployeeWifiPresenceService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
                else context.startService(intent)
                true
            } catch (_: Exception) {
                TenantPresenceStorage.clear(context)
                false
            }
        }

        fun stop(context: Context) {
            TenantPresenceStorage.clear(context)
            context.stopService(Intent(context, EmployeeWifiPresenceService::class.java))
        }
    }
}
