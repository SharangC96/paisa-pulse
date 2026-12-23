package com.sharang.paisapulse.paisa_pulse

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.provider.Telephony
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.CopyOnWriteArrayList

object SmsBridge {
    const val METHOD_CHANNEL = "com.sharang.paisapulse/sms"
    const val EVENT_CHANNEL = "com.sharang.paisapulse/sms_stream"
    const val DEEPLINK_METHOD_CHANNEL = "com.sharang.paisapulse/deeplink"
    const val DEEPLINK_EVENT_CHANNEL = "com.sharang.paisapulse/deeplink_stream"
    const val SMS_PERMISSION_REQUEST_CODE = 4201

    private const val PREFS_NAME = "paisa_pulse_native"
    private const val KEY_PENDING_SMS = "pending_sms_json"

    @Volatile
    var liveSink: EventChannel.EventSink? = null

    @Volatile
    var deepLinkSink: EventChannel.EventSink? = null

    @Volatile
    var initialDeepLink: String? = null

    private val pendingInMemory = CopyOnWriteArrayList<Map<String, Any>>()

    fun hasSmsPermission(context: Context): Boolean {
        val readGranted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_SMS,
        ) == PackageManager.PERMISSION_GRANTED
        val receiveGranted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECEIVE_SMS,
        ) == PackageManager.PERMISSION_GRANTED
        return readGranted && receiveGranted
    }

    fun readInbox(
        context: Context,
        sinceMs: Long,
        limit: Int,
    ): List<Map<String, Any>> {
        if (ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.READ_SMS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return emptyList()
        }

        val results = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE,
        )
        val selection = if (sinceMs > 0) "${Telephony.Sms.DATE} >= ?" else null
        val selectionArgs = if (sinceMs > 0) arrayOf(sinceMs.toString()) else null
        val sortOrder = "${Telephony.Sms.DATE} DESC"

        context.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            projection,
            selection,
            selectionArgs,
            sortOrder,
        )?.use { cursor ->
            val addrIdx = cursor.getColumnIndex(Telephony.Sms.ADDRESS)
            val bodyIdx = cursor.getColumnIndex(Telephony.Sms.BODY)
            val dateIdx = cursor.getColumnIndex(Telephony.Sms.DATE)
            while (cursor.moveToNext() && results.size < limit) {
                val sender = if (addrIdx >= 0) cursor.getString(addrIdx) ?: "UNKNOWN" else "UNKNOWN"
                val body = if (bodyIdx >= 0) cursor.getString(bodyIdx) ?: "" else ""
                val ts = if (dateIdx >= 0) cursor.getLong(dateIdx) else System.currentTimeMillis()
                if (body.isNotBlank()) {
                    results.add(
                        mapOf(
                            "sender" to sender,
                            "body" to body,
                            "timestamp" to ts,
                        ),
                    )
                }
            }
        }
        return results
    }

    fun onIncomingSms(context: Context, sender: String, body: String, timestamp: Long) {
        val payload = mapOf<String, Any>(
            "sender" to sender,
            "body" to body,
            "timestamp" to timestamp,
        )
        val sink = liveSink
        if (sink != null) {
            try {
                sink.success(payload)
                return
            } catch (_: Exception) {
                // Fall back to queueing below if Flutter UI detached.
            }
        }
        pendingInMemory.add(payload)
        persistPending(context, sender, body, timestamp)
    }

    fun consumePendingSms(context: Context): List<Map<String, Any>> {
        val drained = mutableListOf<Map<String, Any>>()
        if (pendingInMemory.isNotEmpty()) {
            drained.addAll(pendingInMemory)
            pendingInMemory.clear()
        }
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getStringSet(KEY_PENDING_SMS, null)
        if (!raw.isNullOrEmpty() && drained.isEmpty()) {
            for (entry in raw) {
                val parts = entry.split("\u001F", limit = 3)
                if (parts.size == 3) {
                    drained.add(
                        mapOf(
                            "sender" to parts[0],
                            "timestamp" to (parts[1].toLongOrNull() ?: System.currentTimeMillis()),
                            "body" to parts[2],
                        ),
                    )
                }
            }
        }
        prefs.edit().remove(KEY_PENDING_SMS).apply()
        return drained
    }

    private fun persistPending(
        context: Context,
        sender: String,
        body: String,
        timestamp: Long,
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existing = prefs.getStringSet(KEY_PENDING_SMS, emptySet())?.toMutableSet()
            ?: mutableSetOf()
        // Keep queue bounded so prefs never bloat.
        if (existing.size < 50) {
            existing.add("$sender\u001F$timestamp\u001F$body")
            prefs.edit().putStringSet(KEY_PENDING_SMS, existing).apply()
        }
    }

    fun dispatchDeepLink(uriString: String) {
        val sink = deepLinkSink
        if (sink != null) {
            sink.success(uriString)
        } else {
            initialDeepLink = uriString
        }
    }
}
