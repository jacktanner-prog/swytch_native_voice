package com.swytchhub.nativevoice;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.os.Build;

/** Owns communication mode/focus only for the lifetime of a real VoIP call.
 * Does not change stream volume, select a headset, or alter Bluetooth pairing.
 */
final class SwytchCallAudioSession {
    interface Output {
        int mode();
        void mode(int mode);
        boolean requestFocus();
        void abandonFocus();
    }
    private final Output output;
    private boolean active;
    private int previousMode;

    SwytchCallAudioSession(Context context) { this(new AndroidOutput(context)); }
    SwytchCallAudioSession(Output output) { this.output = output; }

    synchronized void begin() {
        if (active) return;
        int previous = output.mode();
        if (previous == AudioManager.MODE_IN_CALL)
            throw new IllegalStateException("Finish the current cellular call before starting a Swytch call.");
        if (!output.requestFocus())
            throw new IllegalStateException("Android call audio is busy. Please finish the other call and try again.");
        try {
            output.mode(AudioManager.MODE_IN_COMMUNICATION);
            previousMode = previous;
            active = true;
        } catch (RuntimeException error) {
            output.abandonFocus();
            throw error;
        }
    }

    synchronized void finish() {
        if (!active) return;
        active = false;
        try {
            // Never overwrite a newer cellular/audio owner's mode.
            if (output.mode() == AudioManager.MODE_IN_COMMUNICATION
                    && previousMode != AudioManager.MODE_IN_COMMUNICATION)
                output.mode(previousMode);
        } catch (RuntimeException ignored) {
            // Audio ownership may already have changed while Android stops us.
        } finally {
            try { output.abandonFocus(); } catch (RuntimeException ignored) { }
        }
    }

    private static final class AndroidOutput implements Output {
        private final AudioManager manager;
        private final AudioManager.OnAudioFocusChangeListener listener = change -> { };
        private AudioFocusRequest request;
        AndroidOutput(Context context) {
            manager = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
            if (manager == null) throw new IllegalStateException("Android call audio is unavailable.");
        }
        public int mode() { return manager.getMode(); }
        public void mode(int mode) { manager.setMode(mode); }
        public boolean requestFocus() {
            if (Build.VERSION.SDK_INT >= 26) {
                request = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                        .setAudioAttributes(new AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                        .setOnAudioFocusChangeListener(listener).build();
                return manager.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
            }
            return manager.requestAudioFocus(listener, AudioManager.STREAM_VOICE_CALL,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
        }
        public void abandonFocus() {
            if (Build.VERSION.SDK_INT >= 26 && request != null) {
                manager.abandonAudioFocusRequest(request);
                request = null;
            } else if (Build.VERSION.SDK_INT < 26) manager.abandonAudioFocus(listener);
        }
    }
}
