package com.application.doctorbike

fun main() {
    val now = 1_800_000_000_000L
    val values = mapOf<String, Any>(
        "baseUrl" to "https://platform.example/api/",
        "token" to "rtp_11111111-1111-4111-8111-111111111111.${"0".repeat(64)}",
        "storeId" to "11111111-1111-4111-8111-111111111111",
        "accountId" to "22222222-2222-4222-8222-222222222222",
        "expiresAt" to now + 3_600_000,
    )
    val identity = requireNotNull(TenantPresenceIdentity.parse(values, now))
    check(identity.storeId == values["storeId"] && identity.token == values["token"])
    check(!identity.validAt(identity.expiresAt))
    val invalid = listOf(
        values + ("baseUrl" to "http://platform.example/api/"),
        values + ("baseUrl" to "https://user:password@platform.example/api/"),
        values + ("baseUrl" to "https://platform.example/api/?tenant=other"),
        values + ("baseUrl" to "https://platform.example/api/#fragment"),
        values + ("baseUrl" to "https://platform.example:8443/api/"),
        values + ("baseUrl" to "https://platform.example/api/../api/"),
        values + ("baseUrl" to "https://platform.example/%61pi/"),
        values + ("baseUrl" to "https://platform.example/legacy/"),
        values + ("storeId" to "other-store"),
        values + ("accountId" to "other-account"),
        values + ("expiresAt" to now),
        values + ("expiresAt" to now + 66 * 60_000L),
        values + ("token" to "1|legacy-sanctum"),
        values - "storeId",
    )
    invalid.forEach { check(TenantPresenceIdentity.parse(it, now) == null) }
    val replacement = requireNotNull(TenantPresenceIdentity.parse(values + ("storeId" to "33333333-3333-4333-8333-333333333333"), now))
    check(identity.storeId != replacement.storeId && identity.token == values["token"])
    println("Native presence identity: valid binding, expiry, immutable replacement and ${invalid.size} rejected inputs passed")
}
