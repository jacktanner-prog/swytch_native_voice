import 'dart:js_interop';
import 'transfer_request.dart';

// FlutterFire loads these official SDK modules. No user credentials or raw
// token fields are read, serialized or persisted by this bridge.
@JS('firebase_core.getApp')
external _FirebaseApp _getApp(JSString name);
@JS('firebase_auth.getAuth')
external _FirebaseAuth _getAuth(_FirebaseApp app);
extension type _FirebaseOptions(JSObject _) implements JSObject {
  external JSString get projectId;
  external JSString get apiKey;
}
extension type _FirebaseApp(JSObject _) implements JSObject {
  external _FirebaseOptions get options;
}
extension type _FirebaseUser(JSObject _) implements JSObject {
  external JSString get uid;
  external JSPromise<JSString> getIdToken(JSBoolean forceRefresh);
}
extension type _FirebaseAuth(JSObject _) implements JSObject {
  external _FirebaseUser? get currentUser;
  external JSString? get tenantId;
  external JSPromise<JSAny?> updateCurrentUser(_FirebaseUser user);
}
bool _busy = false;
Future<SessionTransferReceipt> transfer(SessionTransferRequest request) async {
  request.validate();
  if (_busy) throw const SessionTransferFailure('BUSY');
  _busy = true;
  try {
    final sourceApp = _getApp(request.sourceApp.toJS);
    final targetApp = _getApp(request.targetApp.toJS);
    if (sourceApp.options.projectId.toDart != request.projectId ||
        targetApp.options.projectId.toDart != request.projectId ||
        sourceApp.options.apiKey.toDart != targetApp.options.apiKey.toDart) {
      throw const SessionTransferFailure('PROJECT_MISMATCH');
    }
    final source = _getAuth(sourceApp), target = _getAuth(targetApp);
    bool current() => source.currentUser?.uid.toDart == request.expectedSourceUid &&
      target.currentUser?.uid.toDart == request.expectedTargetUid;
    if (!current() || source.tenantId != null || target.tenantId != null) {
      throw const SessionTransferFailure('SESSION_CHANGED');
    }
    final user = source.currentUser;
    if (user == null) throw const SessionTransferFailure('SIGN_IN_REQUIRED');
    try { await user.getIdToken(true.toJS).toDart; }
    catch (_) { throw const SessionTransferFailure('REAUTHENTICATION_REQUIRED'); }
    if (!current()) throw const SessionTransferFailure('SESSION_CHANGED');
    if (request.sourceApp != request.targetApp) {
      try { await target.updateCurrentUser(user).toDart; }
      catch (_) { throw const SessionTransferFailure('TRANSFER_UNCONFIRMED'); }
    }
    if (source.currentUser?.uid.toDart != request.expectedSourceUid ||
        target.currentUser?.uid.toDart != request.expectedSourceUid) {
      throw const SessionTransferFailure('TRANSFER_UNCONFIRMED');
    }
    return SessionTransferReceipt(uid:request.expectedSourceUid,requestId:request.requestId);
  } on SessionTransferFailure { rethrow; }
  catch (_) { throw const SessionTransferFailure('SDK_UNAVAILABLE'); }
  finally { _busy = false; }
}
