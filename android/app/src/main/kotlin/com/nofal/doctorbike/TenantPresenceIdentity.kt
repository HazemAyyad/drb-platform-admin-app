package com.application.doctorbike

import java.net.URI

/** Immutable identity for one HTTP attempt; never mix mutable store/token fields. */
data class TenantPresenceIdentity(
    val baseUrl: String,
    val token: String,
    val storeId: String,
    val accountId: String,
    val expiresAt: Long,
) {
    fun validAt(now: Long) = expiresAt > now

    fun values(): Map<String, Any> = mapOf(
        "baseUrl" to baseUrl, "token" to token, "storeId" to storeId,
        "accountId" to accountId, "expiresAt" to expiresAt,
    )

    companion object {
        private val uuid = Regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
        private val bearer = Regex("^rtp_[0-9a-f-]{36}\\.[0-9a-f]{64}$")

        fun parse(values: Map<*, *>, now: Long): TenantPresenceIdentity? = runCatching {
            val base = values["baseUrl"] as String
            val uri = URI(base)
            require(uri.scheme == "https" && !uri.host.isNullOrBlank() && uri.userInfo == null)
            require(uri.port == -1 || uri.port == 443)
            require(uri.query == null && uri.fragment == null && uri.rawPath == uri.path)
            require(uri.path.endsWith("/api/") && !uri.path.contains("//") &&
                uri.path.split('/').none { it == "." || it == ".." })
            val token = values["token"] as String
            val store = values["storeId"] as String
            val account = values["accountId"] as String
            val expiry = (values["expiresAt"] as Number).toLong()
            require(uuid.matches(store) && uuid.matches(account) && bearer.matches(token))
            require(expiry > now && expiry - now <= 65 * 60_000L)
            TenantPresenceIdentity(base, token, store, account, expiry)
        }.getOrNull()
    }
}
