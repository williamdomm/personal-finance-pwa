package io.github.williamdomm.personalfinance;

import android.content.ActivityNotFoundException;
import android.content.ComponentName;
import android.content.Intent;
import android.os.Build;
import android.provider.Settings;

import androidx.core.app.NotificationManagerCompat;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.HashSet;
import java.util.Set;

/**
 * Bridge between the web app and {@link BankNotificationListener}.
 * JS: Capacitor.registerPlugin('BankNotifications')
 *   isEnabled()            → { enabled }
 *   openSettings()         → opens Android "Notification access" settings
 *   getPending()           → { items: [{ id, pkg, title, text, time }] }
 *   remove({ ids: [...] }) → removes processed items from the queue
 *   event "notification"   → fired for each new item while the app is running
 */
@CapacitorPlugin(name = "BankNotifications")
public class BankNotificationsPlugin extends Plugin {

    private static BankNotificationsPlugin instance;

    @Override
    public void load() {
        instance = this;
    }

    static void notifyNew(JSONObject item) {
        BankNotificationsPlugin p = instance;
        if (p == null) return;
        try {
            p.notifyListeners("notification", JSObject.fromJSONObject(item));
        } catch (JSONException ignored) {
        }
    }

    @PluginMethod
    public void isEnabled(PluginCall call) {
        boolean enabled = NotificationManagerCompat.getEnabledListenerPackages(getContext())
                .contains(getContext().getPackageName());
        JSObject res = new JSObject();
        res.put("enabled", enabled);
        call.resolve(res);
    }

    @PluginMethod
    public void openSettings(PluginCall call) {
        // Android 11+: open this app's own switch directly; otherwise the list of apps
        Intent intent;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            intent = new Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS);
            intent.putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                    new ComponentName(getContext(), BankNotificationListener.class).flattenToString());
        } else {
            intent = new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS);
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            getContext().startActivity(intent);
        } catch (ActivityNotFoundException e) {
            Intent list = new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS);
            list.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            getContext().startActivity(list);
        }
        call.resolve();
    }

    @PluginMethod
    public void getPending(PluginCall call) {
        try {
            JSONArray items = BankNotificationListener.load(getContext());
            JSArray out = new JSArray();
            for (int i = 0; i < items.length(); i++) out.put(JSObject.fromJSONObject(items.getJSONObject(i)));
            JSObject res = new JSObject();
            res.put("items", out);
            call.resolve(res);
        } catch (JSONException e) {
            call.reject("Could not read pending notifications", e);
        }
    }

    @PluginMethod
    public void remove(PluginCall call) {
        JSArray ids = call.getArray("ids");
        if (ids == null) {
            call.reject("ids is required");
            return;
        }
        try {
            Set<String> set = new HashSet<>();
            for (int i = 0; i < ids.length(); i++) set.add(ids.getString(i));
            BankNotificationListener.remove(getContext(), set);
            call.resolve();
        } catch (JSONException e) {
            call.reject("Could not update pending notifications", e);
        }
    }
}
