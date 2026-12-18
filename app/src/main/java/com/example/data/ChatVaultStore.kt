package com.example.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import com.example.rust.AziNativeCore
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class IdentityKeyMaterial(
    val privateKeyB64: String,
    val publicKeyB64: String
)

/**
 * Hardware/AndroidKeyStore-backed vault storing the device-only X25519 private key
 * generated inside Rust so private key bytes never leave the user's device.
 */
class ChatVaultStore(private val appContext: Context) {
    private val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    @Synchronized
    fun getOrCreateIdentityKeys(uid: String): IdentityKeyMaterial? {
        val loaded = loadPrivateKey(uid)
        if (!loaded.isNullOrBlank()) {
            val pub = AziNativeCore.derivePublicKey(loaded)
            if (!pub.isNullOrBlank()) {
                return IdentityKeyMaterial(privateKeyB64 = loaded, publicKeyB64 = pub)
            }
        }
        val pair = AziNativeCore.generateIdentityKeypair() ?: return null
        val saved = savePrivateKey(uid, pair.first)
        if (!saved) return null
        return IdentityKeyMaterial(privateKeyB64 = pair.first, publicKeyB64 = pair.second)
    }

    @Synchronized
    internal fun savePrivateKey(uid: String, privB64: String): Boolean {
        return runCatching {
            val key = getOrCreateAesMasterKey()
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, key)
            val iv = cipher.iv
            val enc = cipher.doFinal(privB64.toByteArray(Charsets.UTF_8))
            prefs.edit()
                .putString("priv_iv_$uid", Base64.encodeToString(iv, Base64.NO_WRAP))
                .putString("priv_ct_$uid", Base64.encodeToString(enc, Base64.NO_WRAP))
                .apply()
            true
        }.getOrElse { err ->
            Log.e("ChatVaultStore", "Failed to store sealed E2EE key", err)
            false
        }
    }

    @Synchronized
    internal fun loadPrivateKey(uid: String): String? {
        val ivStr = prefs.getString("priv_iv_$uid", null) ?: return null
        val ctStr = prefs.getString("priv_ct_$uid", null) ?: return null
        return runCatching {
            val key = getOrCreateAesMasterKey()
            val cipher = Cipher.getInstance(TRANSFORMATION)
            val iv = Base64.decode(ivStr, Base64.NO_WRAP)
            val ct = Base64.decode(ctStr, Base64.NO_WRAP)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
            String(cipher.doFinal(ct), Charsets.UTF_8)
        }.getOrNull()
    }

    private fun getOrCreateAesMasterKey(): SecretKey {
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val existing = ks.getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) return existing

        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
            .build()
        generator.init(spec)
        return generator.generateKey()
    }

    companion object {
        private const val PREFS_NAME = "azi_e2ee_vault"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "azi_chat_identity_wrap_v1"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
    }
}
