package com.swytchhub.nativevoice;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.lang.ref.WeakReference;
import java.util.Map;

/** A call-only lock-screen surface. Never puts the CRM activity above the keyguard. */
public final class SwytchIncomingCallActivity extends Activity {
    static final String EXTRA_CALL_SID = "swytchIncomingCallSid";
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static WeakReference<SwytchIncomingCallActivity> visible = new WeakReference<>(null);
    private String callSid;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        visible = new WeakReference<>(this);
        renderCurrentInvite();
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        renderCurrentInvite();
    }

    @Override
    protected void onResume() {
        super.onResume();
        closeUnlessCurrent(SwytchVoiceService.snapshot());
    }

    @Override
    protected void onDestroy() {
        if (visible.get() == this) visible.clear();
        super.onDestroy();
    }

    static boolean matchesInvite(Map<String, Object> state, String expectedSid) {
        return expectedSid != null && !expectedSid.isEmpty()
                && "incoming".equals(state.get("state"))
                && expectedSid.equals(state.get("callSid"));
    }

    static void callStateChanged(Map<String, Object> state) {
        MAIN.post(() -> {
            SwytchIncomingCallActivity activity = visible.get();
            // A queued event for the previous call must not dismiss a newer invite.
            if (activity != null) activity.closeUnlessCurrent(SwytchVoiceService.snapshot());
        });
    }

    private void closeUnlessCurrent(Map<String, Object> state) {
        if (!matchesInvite(state, callSid)) finish();
    }

    private void renderCurrentInvite() {
        callSid = getIntent().getStringExtra(EXTRA_CALL_SID);
        Map<String, Object> state = SwytchVoiceService.snapshot();
        if (!matchesInvite(state, callSid)) {
            finish();
            return;
        }
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true);
            setTurnScreenOn(true);
        } else {
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
                    | WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON);
        }
        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setGravity(Gravity.CENTER);
        content.setPadding(32, 40, 32, 40);
        content.setBackgroundColor(Color.rgb(12, 34, 57));
        TextView title = new TextView(this);
        title.setText("Incoming Swytch call");
        title.setTextColor(Color.WHITE);
        title.setTextSize(25);
        title.setGravity(Gravity.CENTER);
        content.addView(title);
        TextView caller = new TextView(this);
        Object from = state.get("from");
        caller.setText(from == null ? "Swytch caller" : from.toString().replace("client:", ""));
        caller.setTextColor(Color.WHITE);
        caller.setTextSize(20);
        caller.setGravity(Gravity.CENTER);
        caller.setPadding(0, 24, 0, 40);
        content.addView(caller);
        Button answer = new Button(this);
        answer.setText("Answer");
        answer.setOnClickListener(view -> act(SwytchVoiceService.ACTION_ANSWER));
        content.addView(answer);
        Button decline = new Button(this);
        decline.setText("Decline");
        decline.setOnClickListener(view -> act(SwytchVoiceService.ACTION_REJECT));
        content.addView(decline);
        setContentView(content);
    }

    private void act(String action) {
        if (matchesInvite(SwytchVoiceService.snapshot(), callSid)) {
            startService(new Intent(this, SwytchVoiceService.class)
                    .setAction(action).putExtra(EXTRA_CALL_SID, callSid));
        }
        finish();
    }
}
