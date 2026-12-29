package com.vertexifycx.swytch.accountsession;

import androidx.annotation.NonNull;
import com.google.firebase.FirebaseApp;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseUser;
import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Objects;
import java.util.concurrent.atomic.AtomicReference;
import java.util.concurrent.atomic.AtomicBoolean;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

public final class SwytchAccountSessionTransferPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
  private MethodChannel channel;
  private static final class Claim { final AtomicBoolean replied = new AtomicBoolean(false); }
  private static final AtomicReference<Claim> activeClaim = new AtomicReference<>();
  private long engineGeneration = 0;
  @Override public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    engineGeneration++;
    channel = new MethodChannel(binding.getBinaryMessenger(), "com.vertexifycx.swytch/account_session_transfer");
    channel.setMethodCallHandler(this);
  }
  @Override public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    engineGeneration++;
    channel.setMethodCallHandler(null); channel = null;
  }
  private static String uid(FirebaseAuth auth) { return auth.getCurrentUser() == null ? null : auth.getCurrentUser().getUid(); }
  private static boolean name(String value) { return value != null && (value.equals("[DEFAULT]") || value.matches("^swytch-account-[A-Za-z0-9_-]{1,96}$")); }
  private static void fail(MethodChannel.Result result, Claim claim, String code) {
    if (activeClaim.compareAndSet(claim,null) && claim.replied.compareAndSet(false,true)) {
      try { result.error(code,"Refresh account access before switching.",null); } catch (RuntimeException ignored) { }
    }
  }
  private static void holdUnknown(MethodChannel.Result result, Claim claim) {
    // updateCurrentUser may have started before throwing. Keep the shared gate
    // held unless a real SDK completion arrives; never permit a blind retry.
    if (activeClaim.get()==claim && claim.replied.compareAndSet(false,true)) {
      try { result.error("TRANSFER_UNCONFIRMED","Refresh account access before switching.",null); } catch (RuntimeException ignored) { }
    }
  }
  @Override public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
    if (!call.method.equals("transfer")) { result.notImplemented(); return; }
    if (!(call.arguments instanceof Map)) { result.error("INVALID_REQUEST","Invalid account switch.",null); return; }
    Map<?,?> args = (Map<?,?>) call.arguments;
    if (!args.keySet().equals(new HashSet<>(Arrays.asList("sourceApp","targetApp","expectedSourceUid","expectedTargetUid","projectId","requestId")))) { result.error("INVALID_REQUEST","Invalid account switch.",null); return; }
    Object s=args.get("sourceApp"),t=args.get("targetApp"),u=args.get("expectedSourceUid"),v=args.get("expectedTargetUid"),p=args.get("projectId"),n=args.get("requestId");
    if (!(s instanceof String) || !(t instanceof String) || !(u instanceof String) || !(p instanceof String) || !(n instanceof String) || (v!=null && !(v instanceof String)) || !name((String)s) || !name((String)t) || !((String)u).matches("^[A-Za-z0-9_-]{1,128}$") || (v!=null && !((String)v).matches("^[A-Za-z0-9_-]{1,128}$")) || !((String)p).matches("^[a-z][a-z0-9-]{4,62}$") || !((String)n).matches("^[a-f0-9]{32}$")) { result.error("INVALID_REQUEST","Invalid account switch.",null); return; }
    final Claim claim = new Claim();
    if (!activeClaim.compareAndSet(null,claim)) { result.error("BUSY","An account switch is already in progress.",null); return; }
    final long generation = engineGeneration;
    try {
      FirebaseApp sa=FirebaseApp.getInstance((String)s),ta=FirebaseApp.getInstance((String)t);
      if (!Objects.equals(sa.getOptions().getProjectId(),p) || !Objects.equals(ta.getOptions().getProjectId(),p) || !sa.getOptions().getApiKey().equals(ta.getOptions().getApiKey())) { fail(result,claim,"PROJECT_MISMATCH"); return; }
      FirebaseAuth source=FirebaseAuth.getInstance(sa),target=FirebaseAuth.getInstance(ta);
      if (!Objects.equals(uid(source),u) || !Objects.equals(uid(target),v) || source.getTenantId()!=null || target.getTenantId()!=null) { fail(result,claim,"SESSION_CHANGED"); return; }
      FirebaseUser user=source.getCurrentUser();
      if (user==null) { fail(result,claim,"SIGN_IN_REQUIRED"); return; }
      user.getIdToken(true).addOnCompleteListener(refreshed -> {
        try {
          if (!refreshed.isSuccessful()) { fail(result,claim,"REAUTHENTICATION_REQUIRED"); return; }
          if (activeClaim.get()!=claim || channel==null || generation!=engineGeneration || !Objects.equals(uid(source),u) || !Objects.equals(uid(target),v) || source.getTenantId()!=null || target.getTenantId()!=null) { fail(result,claim,"SESSION_CHANGED"); return; }
          try {
            target.updateCurrentUser(user).addOnCompleteListener(updated -> {
              try {
                if (!updated.isSuccessful() || activeClaim.get()!=claim || channel==null || generation!=engineGeneration || !Objects.equals(uid(source),u) || !Objects.equals(uid(target),u)) { fail(result,claim,"TRANSFER_UNCONFIRMED"); return; }
                if (!activeClaim.compareAndSet(claim,null)) return;
                if (claim.replied.compareAndSet(false,true)) {
                  Map<String,Object> receipt=new HashMap<>(); receipt.put("uid",u);receipt.put("requestId",n);
                  try { result.success(receipt); } catch (RuntimeException ignored) { }
                }
              } catch (RuntimeException ignored) { fail(result,claim,"TRANSFER_UNCONFIRMED"); }
            });
          } catch (RuntimeException ignored) { holdUnknown(result,claim); }
        } catch (RuntimeException ignored) { fail(result,claim,"SESSION_CHANGED"); }
      });
    } catch (RuntimeException ignored) { fail(result,claim,"SESSION_CHANGED"); }
  }
}
