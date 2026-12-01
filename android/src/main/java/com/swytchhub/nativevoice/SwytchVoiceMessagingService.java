package com.swytchhub.nativevoice;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.core.content.ContextCompat;
import androidx.core.app.NotificationCompat;

import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;
import com.twilio.voice.CallException;
import com.twilio.voice.CallInvite;
import com.twilio.voice.CancelledCallInvite;
import com.twilio.voice.MessageListener;
import com.twilio.voice.Voice;

import java.lang.reflect.Method;
import java.util.HashMap;
import java.util.Map;

public final class SwytchVoiceMessagingService extends FirebaseMessagingService
        implements MessageListener {

    private static final String TAG = "SwytchVoiceMessaging";
    private static final String DEFERRED_CHANNEL = "swytch_voice_open_to_ring";
    private static final int DEFERRED_NOTIFICATION = 7802;
    private final Handler voiceHandler = new Handler(Looper.getMainLooper());

    @Override
    public void onMessageReceived(@NonNull RemoteMessage remoteMessage) {
        if (!remoteMessage.getData().isEmpty()) {
            // Twilio requires register, handleMessage, connect, accept and all
            // other Voice SDK calls to originate from the same Looper thread.
            // Firebase invokes this service on a worker thread, while Flutter
            // plugin calls and Android Service callbacks run on the main Looper.
            Map<String, String> voicePayload =
                    new HashMap<>(remoteMessage.getData());
            voiceHandler.post(() -> Voice.handleMessage(
                    getApplicationContext(), voicePayload, this));
        }
    }

    @Override
    public void onNewToken(@NonNull String token) {
        // Preserve FlutterFire's token refresh stream after replacing its no-op service.
        try {
            Class<?> liveData = Class.forName(
                    "io.flutter.plugins.firebase.messaging.FlutterFirebaseTokenLiveData");
            Object instance = liveData.getMethod("getInstance").invoke(null);
            Method postToken = liveData.getMethod("postToken", String.class);
            postToken.invoke(instance, token);
        } catch (Exception ignored) {
            // FirebaseMessaging.instance.getToken() still returns the latest token on next launch.
        }
    }

    @Override
    public void onCallInvite(@NonNull CallInvite callInvite) {
        Intent intent = new Intent(this, SwytchVoiceService.class);
        intent.setAction(SwytchVoiceService.ACTION_INCOMING);
        intent.putExtra(SwytchVoiceService.EXTRA_CALL_INVITE, callInvite);
        try {
            ContextCompat.startForegroundService(this, intent);
        } catch (IllegalStateException | SecurityException denied) {
            // Android may downgrade an FCM message or deny background service
            // startup. That decision must not terminate the entire app. Keep
            // the original invite and let a notification tap start the same
            // service through Android's user-interaction exemption.
            Log.w(TAG, "Android deferred incoming voice service startup", denied);
            showDeferredInvite(callInvite, intent);
        }
    }

    @Override
    public void onCancelledCallInvite(
            @NonNull CancelledCallInvite cancelledCallInvite,
            @Nullable CallException callException) {
        cancelDeferredInvite(cancelledCallInvite.getCallSid());
        Intent intent = new Intent(this, SwytchVoiceService.class);
        intent.setAction(SwytchVoiceService.ACTION_CANCELLED);
        intent.putExtra(
                SwytchVoiceService.EXTRA_CANCELLED_INVITE,
                cancelledCallInvite);
        try {
            ContextCompat.startForegroundService(this, intent);
        } catch (IllegalStateException | SecurityException denied) {
            // A canceled invite is allowed to arrive after Android has stopped
            // the app. Its notification is already removed; do not crash or
            // reset another active call in order to start a cancellation service.
            Log.w(TAG, "Android deferred canceled-invite cleanup", denied);
        }
    }

    private String deferredTag(String callSid) {
        return "swytch_voice_deferred_" + callSid;
    }

    private void showDeferredInvite(CallInvite invite, Intent serviceIntent) {
        try {
            NotificationManager manager = getSystemService(NotificationManager.class);
            if (manager == null) return;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                NotificationChannel channel = new NotificationChannel(
                        DEFERRED_CHANNEL, "Swytch calls requiring a tap",
                        NotificationManager.IMPORTANCE_HIGH);
                manager.createNotificationChannel(channel);
            }
            serviceIntent.setData(Uri.parse("swytchvoice://incoming/" + invite.getCallSid()));
            PendingIntent open = PendingIntent.getForegroundService(this, 0, serviceIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
            manager.notify(deferredTag(invite.getCallSid()), DEFERRED_NOTIFICATION,
                    new NotificationCompat.Builder(this, DEFERRED_CHANNEL)
                            .setSmallIcon(R.drawable.swytch_ic_call)
                            .setContentTitle("Incoming Swytch call")
                            .setContentText("Tap to ring on this device")
                            .setContentIntent(open)
                            .setCategory(NotificationCompat.CATEGORY_CALL)
                            .setPriority(NotificationCompat.PRIORITY_HIGH)
                            .setAutoCancel(true)
                            .setTimeoutAfter(30000)
                            .build());
        } catch (RuntimeException notificationError) {
            // Notification access can also be denied. Preserve the process and
            // the existing server-side ringing/voicemail flow in that case.
            Log.w(TAG, "Could not display deferred incoming call", notificationError);
        }
    }

    private void cancelDeferredInvite(String callSid) {
        try {
            NotificationManager manager = getSystemService(NotificationManager.class);
            if (manager != null) manager.cancel(deferredTag(callSid), DEFERRED_NOTIFICATION);
        } catch (RuntimeException notificationError) {
            Log.w(TAG, "Could not clear deferred call notification", notificationError);
        }
    }
}
