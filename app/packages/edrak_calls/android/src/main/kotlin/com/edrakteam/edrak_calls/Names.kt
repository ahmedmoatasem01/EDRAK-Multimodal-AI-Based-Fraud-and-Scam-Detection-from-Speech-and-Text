package com.edrakteam.edrak_calls

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Who calls from which chat, and where the server is, for the moment when the app is closed: the database of the app
 * opens only with the app. Encrypted with a key that does not leave the phone, and never in a backup.
 */
internal class Names(
    context: Context,
) {
    class Name(
        val name: String,
        val saved: Boolean,
    )

    private val file = File(context.noBackupFilesDir, "call_names")

    /** Also when it cannot be read: then the phone rings without a name. */
    val exist get() = file.exists()

    val server: String? get() = read()?.optString("server")?.ifEmpty { null }

    fun of(chatId: String): Name? =
        read()?.optJSONObject("names")?.optJSONObject(chatId)?.let { Name(it.getString("name"), it.getBoolean("saved")) }

    fun write(all: Map<*, *>) {
        val cipher = Cipher.getInstance(KIND)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val secret = cipher.doFinal(JSONObject(all).toString().toByteArray())
        // First beside it: a phone that goes off in the middle keeps the old one.
        val next = File(file.path + ".new")
        next.writeBytes(cipher.iv + secret)
        next.renameTo(file)
    }

    fun forget() {
        file.delete()
    }

    private fun read(): JSONObject? =
        try {
            val bytes = file.readBytes()
            val cipher = Cipher.getInstance(KIND)
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, IV))
            JSONObject(String(cipher.doFinal(bytes, IV, bytes.size - IV)))
        } catch (_: Exception) {
            null
        }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY, null) as? SecretKey)?.let { return it }
        val purpose = KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        val how =
            KeyGenParameterSpec
                .Builder(KEY, purpose)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(how)
            generateKey()
        }
    }

    private companion object {
        const val KEY = "edrak_call_names"
        const val KIND = "AES/GCM/NoPadding"
        const val IV = 12
    }
}
