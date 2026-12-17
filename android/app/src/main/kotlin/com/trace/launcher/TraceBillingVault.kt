package com.trace.launcher

import android.content.Context
import android.os.SystemClock
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.KeyGenerator
import javax.crypto.Mac
import javax.crypto.SecretKey

internal data class BillingSealSnapshot(
    val hasRecord: Boolean,
    val valid: Boolean,
    val isPro: Boolean,
    val trialStartedWallMs: Long?,
    val trialValidByMonotonicClock: Boolean,
)

/**
 * Seals local Pro & 1-day trial state with an AndroidKeyStore-backed HMAC-SHA256
 * signature so plaintext edits to SharedPreferences fail integrity verification.
 */
internal object TraceBillingVault {
    private const val PREF_NAME = "trace_billing_vault"
    private const val KEYSTORE_PROVIDER = "AndroidKeyStore"
    private const val KEY_ALIAS = "trace_monetization_hmac_v1"

    private const val KEY_IS_PRO = "sealed_is_pro"
    private const val KEY_TRIAL_WALL_MS = "sealed_trial_wall_ms"
    private const val KEY_TRIAL_ELAPSED_MS = "sealed_trial_elapsed_ms"
    private const val KEY_SIGNATURE = "sealed_hmac"

    private const val TRIAL_DURATION_MS = 24L * 60L * 60L * 1000L
    private const val CLOCK_ROLLBACK_GRACE_MS = 2L * 60L * 1000L

    @Synchronized
    fun saveSeal(
        context: Context,
        isPro: Boolean,
        trialStartedWallMs: Long?,
    ): Boolean {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val existingWall = if (prefs.contains(KEY_TRIAL_WALL_MS)) {
            prefs.getLong(KEY_TRIAL_WALL_MS, -1L).takeIf { it > 0L }
        } else {
            null
        }
        val existingElapsed = if (prefs.contains(KEY_TRIAL_ELAPSED_MS)) {
            prefs.getLong(KEY_TRIAL_ELAPSED_MS, -1L).takeIf { it >= 0L }
        } else {
            null
        }

        // Preserve original trial anchor once recorded so subsequent calls never reset elapsed time.
        val resolvedWall = existingWall ?: trialStartedWallMs
        val resolvedElapsed = when {
            resolvedWall == null -> null
            existingWall != null && existingElapsed != null -> existingElapsed
            else -> SystemClock.elapsedRealtime()
        }

        val payload = canonicalPayload(context.packageName, isPro, resolvedWall, resolvedElapsed)
        val sig = computeHmac(payload) ?: return false

        val editor = prefs.edit()
            .putBoolean(KEY_IS_PRO, isPro)
            .putString(KEY_SIGNATURE, sig)
        if (resolvedWall != null) {
            editor.putLong(KEY_TRIAL_WALL_MS, resolvedWall)
        } else {
            editor.remove(KEY_TRIAL_WALL_MS)
        }
        if (resolvedElapsed != null) {
            editor.putLong(KEY_TRIAL_ELAPSED_MS, resolvedElapsed)
        } else {
            editor.remove(KEY_TRIAL_ELAPSED_MS)
        }
        return editor.commit()
    }

    @Synchronized
    fun loadVerifiedSeal(context: Context): BillingSealSnapshot {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val sig = prefs.getString(KEY_SIGNATURE, null)
        if (sig.isNullOrEmpty()) {
            return BillingSealSnapshot(
                hasRecord = false,
                valid = false,
                isPro = false,
                trialStartedWallMs = null,
                trialValidByMonotonicClock = false,
            )
        }

        val isPro = prefs.getBoolean(KEY_IS_PRO, false)
        val wallMs = if (prefs.contains(KEY_TRIAL_WALL_MS)) {
            prefs.getLong(KEY_TRIAL_WALL_MS, -1L).takeIf { it > 0L }
        } else {
            null
        }
        val elapsedMs = if (prefs.contains(KEY_TRIAL_ELAPSED_MS)) {
            prefs.getLong(KEY_TRIAL_ELAPSED_MS, -1L).takeIf { it >= 0L }
        } else {
            null
        }

        val payload = canonicalPayload(context.packageName, isPro, wallMs, elapsedMs)
        val expectedSig = computeHmac(payload)
        val matches = expectedSig != null && MessageDigest.isEqual(
            sig.toByteArray(Charsets.UTF_8),
            expectedSig.toByteArray(Charsets.UTF_8),
        )

        if (!matches) {
            // Integrity check failed: wipe tampered vault record and fail closed.
            prefs.edit().clear().apply()
            return BillingSealSnapshot(
                hasRecord = true,
                valid = false,
                isPro = false,
                trialStartedWallMs = null,
                trialValidByMonotonicClock = false,
            )
        }

        val trialValid = checkMonotonicTrialWindow(wallMs, elapsedMs)
        return BillingSealSnapshot(
            hasRecord = true,
            valid = true,
            isPro = isPro,
            trialStartedWallMs = wallMs,
            trialValidByMonotonicClock = trialValid,
        )
    }

    private fun checkMonotonicTrialWindow(wallMs: Long?, savedElapsedMs: Long?): Boolean {
        if (wallMs == null) return false
        val nowWall = System.currentTimeMillis()
        val wallDelta = nowWall - wallMs
        if (wallDelta < -CLOCK_ROLLBACK_GRACE_MS || wallDelta >= TRIAL_DURATION_MS) {
            return false
        }
        if (savedElapsedMs != null) {
            val nowElapsed = SystemClock.elapsedRealtime()
            // Within the same boot session, monotonic uptime cannot be rolled back.
            if (nowElapsed >= savedElapsedMs && (nowElapsed - savedElapsedMs) >= TRIAL_DURATION_MS) {
                return false
            }
        }
        return true
    }

    private fun canonicalPayload(
        packageName: String,
        isPro: Boolean,
        wallMs: Long?,
        elapsedMs: Long?,
    ): String = "v1|$packageName|$isPro|${wallMs ?: 0L}|${elapsedMs ?: -1L}"

    private fun getOrCreateKey(): SecretKey? {
        return try {
            val ks = KeyStore.getInstance(KEYSTORE_PROVIDER).apply { load(null) }
            val existing = ks.getKey(KEY_ALIAS, null) as? SecretKey
            if (existing != null) return existing

            val kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_HMAC_SHA256, KEYSTORE_PROVIDER)
            val spec = KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY,
            )
                .setDigests(KeyProperties.DIGEST_SHA256)
                .build()
            kg.init(spec)
            kg.generateKey()
        } catch (_: Exception) {
            null
        }
    }

    private fun computeHmac(payload: String): String? {
        val key = getOrCreateKey() ?: return null
        return try {
            val mac = Mac.getInstance("HmacSHA256")
            mac.init(key)
            val digest = mac.doFinal(payload.toByteArray(Charsets.UTF_8))
            Base64.encodeToString(digest, Base64.NO_WRAP)
        } catch (_: Exception) {
            null
        }
    }
}
