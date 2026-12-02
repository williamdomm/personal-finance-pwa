package io.github.williamdomm.bank_notifications

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.text.Normalizer

/**
 * Listens to notifications posted by other apps (bank / e-wallet apps). Notifications that
 * look like a balance change are queued in SharedPreferences, so they are kept while the app
 * is closed; the Dart side reads the queue through [BankNotificationsPlugin].
 *
 * Uses the same preferences file as v1 ("bank_inbox"), so items queued before an upgrade
 * are not lost. The user must grant "Notification access" in Android settings.
 *
 * The app declares the service (a subclass with v1's class name) in its own manifest, so
 * the access granted to v1 still applies after upgrading.
 */
open class BankNotificationListener : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        try {
            if (sbn == null || sbn.packageName == packageName) return
            val n = sbn.notification ?: return
            if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
            val ex = n.extras ?: return
            val title = ex.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
            var text = ex.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
            if (text.isEmpty()) text = ex.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
            val all = "$title\n$text".trim()
            if (all.length < 8 || all.length > 2000) return

            val plain = fold(all)
            if (!MONEY.containsMatchIn(plain) || !HINT.containsMatchIn(plain)) return

            val item = JSONObject()
                .put("id", "${sbn.packageName}:${sbn.postTime}:${all.hashCode()}")
                .put("pkg", sbn.packageName)
                .put("title", title)
                .put("text", text)
                .put("time", sbn.postTime)
            if (save(this, item)) BankNotificationsPlugin.notifyNew()
        } catch (_: Exception) {
            // Never crash the listener because of an unusual notification.
        }
    }

    companion object {
        const val PREFS = "bank_inbox"
        private const val KEY = "items"
        private const val MAX_ITEMS = 300
        private const val DUPLICATE_WINDOW_MS = 2 * 60 * 1000L

        // An amount: "50,000 VND", "1.234.567d", "VND 50,000", "500.000đ" (after removing diacritics).
        private val MONEY = Regex("(?i)(\\d{1,3}([.,]\\d{3})+|\\d{3,})\\s*(vnd|d\\b)|vnd\\s*\\d")

        // Words that suggest an account movement, so promotions like "Giam 50.000d" are mostly ignored.
        private val HINT = Regex(
            "(?i)(so du|\\bsd\\b|\\btk\\b|tai khoan|giao dich|\\bps\\b|\\bgd\\b|nhan tien|da nhan|vua nhan|thanh toan|chuyen tien|bien dong|[+-]\\s*(vnd\\s*)?\\d)"
        )

        private fun fold(s: String): String =
            Normalizer.normalize(s, Normalizer.Form.NFD).replace(Regex("\\p{M}+"), "").replace('đ', 'd').replace('Đ', 'D')

        private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        /** Adds an item to the queue. Returns false if it is a duplicate. */
        @Synchronized
        fun save(ctx: Context, item: JSONObject): Boolean {
            val arr = JSONArray(prefs(ctx).getString(KEY, "[]"))
            val body = item.optString("title") + "\n" + item.optString("text")
            val time = item.optLong("time")
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                if (o.optString("title") + "\n" + o.optString("text") == body && Math.abs(o.optLong("time") - time) < DUPLICATE_WINDOW_MS) return false
            }
            arr.put(item)
            val trimmed = JSONArray()
            for (i in maxOf(0, arr.length() - MAX_ITEMS) until arr.length()) trimmed.put(arr.get(i))
            prefs(ctx).edit().putString(KEY, trimmed.toString()).apply()
            return true
        }

        @Synchronized
        fun load(ctx: Context): List<Map<String, Any>> {
            val arr = JSONArray(prefs(ctx).getString(KEY, "[]"))
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                mapOf(
                    "id" to o.optString("id"),
                    "pkg" to o.optString("pkg"),
                    "title" to o.optString("title"),
                    "text" to o.optString("text"),
                    "time" to o.optLong("time"),
                )
            }
        }

        @Synchronized
        fun remove(ctx: Context, ids: Set<String>) {
            val arr = JSONArray(prefs(ctx).getString(KEY, "[]"))
            val keep = JSONArray()
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                if (!ids.contains(o.optString("id"))) keep.put(o)
            }
            prefs(ctx).edit().putString(KEY, keep.toString()).apply()
        }
    }
}
