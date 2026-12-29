enum SwytchAccountResumeResult {
  changed, unchanged, busy, disabled, signInRequired, draftKept,
  authChanged, receiptRejected, reloadRequired,
}

// Opaque SDK activation. A grant must be constructed by the authenticated
// adapter; this client policy is not an authorization service.
class SwytchAccountResumeGrant {
  SwytchAccountResumeGrant({required this.accountUid, required this.requestId,
    required this.activate, required this.dispose});
  final String accountUid, requestId;
  final Future<String?> Function() activate;
  final void Function() dispose;
}

class SwytchAccountResumePolicy {
  SwytchAccountResumePolicy({this.enabled = false});
  final bool enabled;
  bool _busy = false;
  int _epoch = 0;
  bool get busy => _busy;
  void invalidate() { _epoch++; }

  Future<SwytchAccountResumeResult> resume({
    required String requestId,
    required String? Function() currentTargetUid,
    required String? Function() currentPrimaryUid,
    required Future<bool> Function() mayLeaveDraft,
    required Future<void> Function() suspendDerivedViews,
    required Future<SwytchAccountResumeGrant> Function(String requestId) prepareGrant,
    required Future<void> Function(String verifiedUid) loadCurrentAccount,
  }) async {
    if (!enabled) return SwytchAccountResumeResult.disabled;
    if (_busy) return SwytchAccountResumeResult.busy;
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(requestId)) {
      return SwytchAccountResumeResult.receiptRejected;
    }
    final uid = currentTargetUid(), fromUid = currentPrimaryUid();
    if (uid == null || uid.isEmpty) return SwytchAccountResumeResult.signInRequired;
    if (uid == fromUid) return SwytchAccountResumeResult.unchanged;
    final epoch = _epoch;
    bool before() => _epoch == epoch && currentTargetUid() == uid &&
      currentPrimaryUid() == fromUid;
    bool after() => _epoch == epoch && currentTargetUid() == uid &&
      currentPrimaryUid() == uid;
    var viewsSuspended = false;
    SwytchAccountResumeGrant? grant;
    _busy = true;
    try {
      final canLeave = await mayLeaveDraft();
      if (!before()) return SwytchAccountResumeResult.authChanged;
      if (!canLeave) return SwytchAccountResumeResult.draftKept;
      // This callback detaches tenant views only, never drafts or storage.
      // A partial callback failure also requires a fresh read.
      viewsSuspended = true;
      await suspendDerivedViews();
      if (!before()) return SwytchAccountResumeResult.authChanged;
      grant = await prepareGrant(requestId);
      if (!before()) return SwytchAccountResumeResult.authChanged;
      if (grant.accountUid != uid || grant.requestId != requestId) {
        return SwytchAccountResumeResult.receiptRejected;
      }
      final activatedUid = await grant.activate();
      if (activatedUid != uid || !after()) return SwytchAccountResumeResult.reloadRequired;
      await loadCurrentAccount(uid);
      if (!after()) return SwytchAccountResumeResult.reloadRequired;
      return SwytchAccountResumeResult.changed;
    } catch (_) {
      return viewsSuspended ? SwytchAccountResumeResult.reloadRequired :
        SwytchAccountResumeResult.authChanged;
    } finally {
      try { grant?.dispose(); } finally { _busy = false; }
    }
  }
}
