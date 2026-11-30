package io.github.williamdomm.personalfinance;

import android.app.Notification;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.Bundle;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.text.Normalizer;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Listens to notifications posted by other apps (bank / e-wallet apps).
 * Notifications that look like a balance change ("TK ... -50,000 VND ...") are queued in
 * SharedPreferences, so they are kept even while the app is closed. The web app reads the
 * queue through {@link BankNotificationsPlugin} and turns each item into a draft transaction.
 *
 * The user must grant "Notification access" to the app in Android settings.
 */
public class BankNotificationListener extends NotificationListenerService {

    static final String PREFS = "bank_inbox";
    static final String KEY = "items";
    private static final int MAX_ITEMS = 300;
    private static final long DUPLICATE_WINDOW_MS = 2 * 60 * 1000;

    // An amount: "50,000 VND", "1.234.567d", "VND 50,000", "500.000đ" (after removing diacritics)
    private static final Pattern MONEY = Pattern.compile(
            "(?i)(\\d{1,3}([.,]\\d{3})+|\\d{3,})\\s*(vnd|d\\b)|vnd\\s*\\d");
    // Words that suggest an account movement, so promotions like "Giam 50.000d" are mostly ignored
    private static final Pattern HINT = Pattern.compile(
            "(?i)(so du|\\bsd\\b|\\btk\\b|tai khoan|giao dich|\\bps\\b|\\bgd\\b|nhan tien|da nhan|vua nhan|thanh toan|chuyen tien|bien dong|[+-]\\s*(vnd\\s*)?\\d)");

    @Override
    public void onNotificationPosted(StatusBarNotification sbn) {
        try {
            if (sbn == null || getPackageName().equals(sbn.getPackageName())) return;
            Notification n = sbn.getNotification();
            if (n == null || (n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return;
            Bundle ex = n.extras;
            if (ex == null) return;

            String title = str(ex.getCharSequence(Notification.EXTRA_TITLE));
            String text = str(ex.getCharSequence(Notification.EXTRA_BIG_TEXT));
            if (text.isEmpty()) text = str(ex.getCharSequence(Notification.EXTRA_TEXT));
            String all = (title + "\n" + text).trim();
            if (all.length() < 8 || all.length() > 2000) return;

            String plain = fold(all);
            if (!MONEY.matcher(plain).find() || !HINT.matcher(plain).find()) return;

            JSONObject item = new JSONObject();
            item.put("id", sbn.getPackageName() + ":" + sbn.getPostTime() + ":" + all.hashCode());
            item.put("pkg", sbn.getPackageName());
            item.put("title", title);
            item.put("text", text);
            item.put("time", sbn.getPostTime());
            if (save(this, item)) BankNotificationsPlugin.notifyNew(item);
        } catch (Exception ignored) {
            // Never crash the listener because of an unusual notification
        }
    }

    private static String str(CharSequence cs) {
        return cs == null ? "" : cs.toString().trim();
    }

    private static String fold(String s) {
        String n = Normalizer.normalize(s, Normalizer.Form.NFD).replaceAll("\\p{M}+", "");
        return n.replace('đ', 'd').replace('Đ', 'D');
    }

    /** Adds an item to the queue. Returns false if it is a duplicate. */
    static synchronized boolean save(Context ctx, JSONObject item) throws JSONException {
        SharedPreferences sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        JSONArray arr = new JSONArray(sp.getString(KEY, "[]"));
        String body = item.optString("title") + "\n" + item.optString("text");
        long time = item.optLong("time");
        for (int i = 0; i < arr.length(); i++) {
            JSONObject o = arr.getJSONObject(i);
            String b = o.optString("title") + "\n" + o.optString("text");
            if (b.equals(body) && Math.abs(o.optLong("time") - time) < DUPLICATE_WINDOW_MS) return false;
        }
        arr.put(item);
        JSONArray trimmed = new JSONArray();
        for (int i = Math.max(0, arr.length() - MAX_ITEMS); i < arr.length(); i++) trimmed.put(arr.get(i));
        sp.edit().putString(KEY, trimmed.toString()).apply();
        return true;
    }

    static synchronized JSONArray load(Context ctx) throws JSONException {
        SharedPreferences sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        return new JSONArray(sp.getString(KEY, "[]"));
    }

    static synchronized void remove(Context ctx, Set<String> ids) throws JSONException {
        SharedPreferences sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        JSONArray arr = new JSONArray(sp.getString(KEY, "[]"));
        JSONArray keep = new JSONArray();
        for (int i = 0; i < arr.length(); i++) {
            JSONObject o = arr.getJSONObject(i);
            if (!ids.contains(o.optString("id"))) keep.put(o);
        }
        sp.edit().putString(KEY, keep.toString()).apply();
    }
}
