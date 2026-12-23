package com.sharang.paisapulse.paisa_pulse

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Telephony

class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (messages.isEmpty()) return

        // Concatenate multi-part SMS segments from the same sender.
        val grouped = linkedMapOf<String, Pair<StringBuilder, Long>>()
        for (sms in messages) {
            val sender = sms.displayOriginatingAddress ?: "UNKNOWN"
            val body = sms.displayMessageBody ?: ""
            val ts = sms.timestampMillis
            val entry = grouped.getOrPut(sender) { StringBuilder() to ts }
            entry.first.append(body)
        }

        val mainHandler = Handler(Looper.getMainLooper())
        for ((sender, pair) in grouped) {
            val fullBody = pair.first.toString()
            val timestamp = pair.second
            mainHandler.post {
                SmsBridge.onIncomingSms(
                    context.applicationContext,
                    sender,
                    fullBody,
                    timestamp,
                )
            }
        }
    }
}
