import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'src/account_resume_policy.dart';
export 'src/account_resume_policy.dart' show SwytchAccountResumeResult;
import 'swytch_account_session_transfer.dart';

// Host integration candidate only. The host establishes named Firebase Auth
// sessions through ordinary sign-in and retains them using SDK persistence.
// No custom token endpoint, password storage, claim or membership write.
class SwytchExistingAccountResume {
  SwytchExistingAccountResume({bool enabled = false})
      : _policy = SwytchAccountResumePolicy(enabled: enabled);
  final SwytchAccountResumePolicy _policy;
  bool get busy => _policy.busy;
  void invalidate() => _policy.invalidate();

  Future<SwytchAccountResumeResult> resume({
    required FirebaseAuth account,
    required FirebaseAuth primary,
    required FirebaseAuth retainedPrimary,
    required Future<bool> Function() mayLeaveDraft,
    required Future<void> Function() suspendDerivedViews,
    required Future<void> Function(String verifiedUid) loadCurrentAccount,
  }) async {
    final project = primary.app.options.projectId;
    final sourceUid = primary.currentUser?.uid;
    final targetUid = account.currentUser?.uid;
    final savedUid = retainedPrimary.currentUser?.uid;
    bool named(String name) => RegExp(r'^swytch-account-[A-Za-z0-9_-]{1,64}$')
        .hasMatch(name);
    if (primary.app.name != '[DEFAULT]' || !named(account.app.name) ||
        !named(retainedPrimary.app.name) ||
        account.app.name == retainedPrimary.app.name ||
        account.app.options.projectId != project ||
        retainedPrimary.app.options.projectId != project ||
        sourceUid == null || targetUid == null ||
        (savedUid != null && savedUid != sourceUid)) {
      return SwytchAccountResumeResult.signInRequired;
    }
    final random = Random.secure();
    String nonce() => List.generate(16, (_) => random.nextInt(256)
        .toRadixString(16).padLeft(2, '0')).join();
    final requestId = nonce();
    return _policy.resume(
      requestId: requestId,
      currentTargetUid: () => account.currentUser?.uid,
      currentPrimaryUid: () => primary.currentUser?.uid,
      mayLeaveDraft: mayLeaveDraft,
      suspendDerivedViews: suspendDerivedViews,
      loadCurrentAccount: loadCurrentAccount,
      prepareGrant: (id) async {
        final checker = FirebaseFunctions.instanceFor(app: account.app,
          region: 'us-central1').httpsCallable('companySessionCheckV1',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 15)));
        final checked = (await checker.call(<String,Object>{
          'schema':1,'requestId':id})).data;
        if (checked is! Map || checked.length != 3 ||
            checked['schema'] != 1 || checked['accountUid'] != targetUid ||
            checked['requestId'] != id ||
            account.currentUser?.uid != targetUid ||
            primary.currentUser?.uid != sourceUid) {
          throw StateError('Sign in again before switching accounts.');
        }
        // Preserve the outgoing SDK session before replacing DEFAULT. The
        // native/web bridge refreshes it and rejects a different saved UID.
        final saved = await SwytchAccountSessionTransfer.transfer(
          SessionTransferRequest(sourceApp: primary.app.name,
            targetApp: retainedPrimary.app.name,
            expectedSourceUid: sourceUid, expectedTargetUid: savedUid,
            projectId: project, requestId: nonce()));
        if (saved.uid != sourceUid ||
            retainedPrimary.currentUser?.uid != sourceUid ||
            primary.currentUser?.uid != sourceUid ||
            account.currentUser?.uid != targetUid) {
          throw StateError('Account access changed; reload before switching.');
        }
        var used = false;
        return SwytchAccountResumeGrant(accountUid: targetUid, requestId: id,
          activate: () async {
            if (used) throw StateError('Reload before switching again.');
            used = true;
            final result = await SwytchAccountSessionTransfer.transfer(
              SessionTransferRequest(sourceApp: account.app.name,
                targetApp: primary.app.name, expectedSourceUid: targetUid,
                expectedTargetUid: sourceUid, projectId: project,
                requestId: id));
            if (result.requestId != id || result.uid != targetUid) {
              throw StateError('The switch result could not be verified.');
            }
            return primary.currentUser?.uid;
          }, dispose: () { used = true; });
      },
    );
  }
}
