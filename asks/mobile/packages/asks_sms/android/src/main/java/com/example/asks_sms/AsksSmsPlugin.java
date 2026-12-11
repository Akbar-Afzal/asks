package com.example.asks_sms;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Build;
import android.telephony.SmsManager;

import androidx.annotation.NonNull;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import java.util.ArrayList;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.PluginRegistry;

/**
 * Channel "asks/sms": hasPermission, requestPermission, send.
 * Registered in every Flutter engine, including WorkManager's background
 * engine, so auto reminders can be sent while the app is closed.
 * requestPermission needs a screen and answers false without one.
 */
public class AsksSmsPlugin implements FlutterPlugin, ActivityAware,
        MethodChannel.MethodCallHandler, PluginRegistry.RequestPermissionsResultListener {
    private static final int REQUEST = 4711;

    private MethodChannel channel;
    private Context context;
    private Activity activity;
    private ActivityPluginBinding binding;
    private MethodChannel.Result pending;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding b) {
        context = b.getApplicationContext();
        channel = new MethodChannel(b.getBinaryMessenger(), "asks/sms");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding b) {
        channel.setMethodCallHandler(null);
        channel = null;
    }

    private boolean hasSms() {
        return ContextCompat.checkSelfPermission(context, Manifest.permission.SEND_SMS)
                == PackageManager.PERMISSION_GRANTED;
    }

    @SuppressWarnings("deprecation")
    private SmsManager smsManager() {
        if (Build.VERSION.SDK_INT >= 31) {
            SmsManager m = context.getSystemService(SmsManager.class);
            if (m != null) return m;
        }
        return SmsManager.getDefault();
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "hasPermission":
                result.success(hasSms());
                break;
            case "requestPermission":
                if (hasSms()) {
                    result.success(true);
                } else if (activity == null) {
                    result.success(false);
                } else {
                    if (pending != null) pending.success(false);
                    pending = result;
                    ActivityCompat.requestPermissions(
                            activity, new String[]{Manifest.permission.SEND_SMS}, REQUEST);
                }
                break;
            case "send": {
                String phone = call.argument("phone");
                String text = call.argument("text");
                if (phone == null || phone.trim().isEmpty() || text == null || text.isEmpty()) {
                    result.error("bad_args", "phone and text are needed", null);
                } else if (!hasSms()) {
                    result.error("no_permission", "SMS permission not given", null);
                } else {
                    try {
                        SmsManager sms = smsManager();
                        ArrayList<String> parts = sms.divideMessage(text);
                        sms.sendMultipartTextMessage(phone.trim(), null, parts, null, null);
                        result.success(true);
                    } catch (Exception e) {
                        result.error("send_failed", e.getMessage(), null);
                    }
                }
                break;
            }
            default:
                result.notImplemented();
        }
    }

    @Override
    public boolean onRequestPermissionsResult(int code, @NonNull String[] perms, @NonNull int[] grants) {
        if (code != REQUEST) return false;
        if (pending != null) {
            pending.success(grants.length > 0 && grants[0] == PackageManager.PERMISSION_GRANTED);
            pending = null;
        }
        return true;
    }

    private void attach(ActivityPluginBinding b) {
        binding = b;
        activity = b.getActivity();
        b.addRequestPermissionsResultListener(this);
    }

    private void detach() {
        if (binding != null) binding.removeRequestPermissionsResultListener(this);
        binding = null;
        activity = null;
    }

    @Override public void onAttachedToActivity(@NonNull ActivityPluginBinding b) { attach(b); }
    @Override public void onDetachedFromActivityForConfigChanges() { detach(); }
    @Override public void onReattachedToActivityForConfigChanges(@NonNull ActivityPluginBinding b) { attach(b); }
    @Override public void onDetachedFromActivity() { detach(); }
}
