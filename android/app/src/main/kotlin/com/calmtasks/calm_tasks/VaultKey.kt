package com.calmtasks.calm_tasks

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.security.keystore.UserNotAuthenticatedException
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Build 332, Vault fingerprint unlock. An AES-256-GCM key in the Android
 * Keystore that the secure hardware only lets us use for 20 seconds after
 * you unlock with your fingerprint or screen lock, and that Android
 * deletes if a new fingerprint is added. It wraps the Vault's own key, so
 * the wrapped copy is useless without you (and off this phone).
 * Results: base64 text, or "auth" (unlock first) / "gone" (key removed:
 * use the master password) / "error".
 */
object VaultKey {
    private const val ALIAS = "calm_tasks_vault_unlock"
    private const val STORE = "AndroidKeyStore"

    private fun key(make: Boolean): SecretKey? {
        val ks = KeyStore.getInstance(STORE).apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        if (!make) return null
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE)
        val b = KeyGenParameterSpec.Builder(
            ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            b.setUserAuthenticationParameters(
                20,
                KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL,
            )
        } else {
            @Suppress("DEPRECATION")
            b.setUserAuthenticationValidityDurationSeconds(20)
        }
        gen.init(b.build())
        return gen.generateKey()
    }

    fun wrap(plainB64: String): String = try {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key(true))
        val out = c.iv + c.doFinal(Base64.decode(plainB64, Base64.NO_WRAP))
        Base64.encodeToString(out, Base64.NO_WRAP)
    } catch (_: UserNotAuthenticatedException) {
        "auth"
    } catch (_: KeyPermanentlyInvalidatedException) {
        drop()
        "gone"
    } catch (_: Exception) {
        "error"
    }

    fun unwrap(sealedB64: String): String = try {
        val k = key(false) ?: throw KeyPermanentlyInvalidatedException()
        val all = Base64.decode(sealedB64, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, k, GCMParameterSpec(128, all, 0, 12))
        Base64.encodeToString(c.doFinal(all, 12, all.size - 12), Base64.NO_WRAP)
    } catch (_: UserNotAuthenticatedException) {
        "auth"
    } catch (_: KeyPermanentlyInvalidatedException) {
        drop()
        "gone"
    } catch (_: Exception) {
        "error"
    }

    fun drop() {
        try {
            KeyStore.getInstance(STORE).apply { load(null) }.deleteEntry(ALIAS)
        } catch (_: Exception) {
        }
    }

    /** Copies a secret, marked sensitive so Android 13+ hides it in the
     * clipboard preview and keyboards don't suggest it. */
    fun copySecret(context: Context, label: String, text: String) {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = ClipData.newPlainText(label, text)
        clip.description.extras = PersistableBundle().apply {
            putBoolean(
                if (Build.VERSION.SDK_INT >= 33) ClipDescription.EXTRA_IS_SENSITIVE
                else "android.content.extra.IS_SENSITIVE",
                true,
            )
        }
        cm.setPrimaryClip(clip)
    }

    /** Clears the clipboard if it still holds what we copied. */
    fun clearIf(context: Context, text: String) {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val now = cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.text?.toString()
        if (now == text) {
            if (Build.VERSION.SDK_INT >= 28) cm.clearPrimaryClip()
            else cm.setPrimaryClip(ClipData.newPlainText("", ""))
        }
    }
}
