class SessionTransferFailure implements Exception {
  const SessionTransferFailure(this.code);
  final String code;
  @override
  String toString() => 'SessionTransferFailure($code)';
}

class SessionTransferRequest {
  const SessionTransferRequest({required this.sourceApp,
    required this.targetApp, required this.expectedSourceUid,
    required this.expectedTargetUid, required this.projectId,
    required this.requestId});
  final String sourceApp, targetApp, expectedSourceUid, projectId, requestId;
  final String? expectedTargetUid;
  void validate() {
    bool name(String value) => value == '[DEFAULT]' ||
      RegExp(r'^swytch-account-[A-Za-z0-9_-]{1,96}$').hasMatch(value);
    bool uid(String value) => RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(value);
    if (!name(sourceApp) || !name(targetApp) || !uid(expectedSourceUid) ||
        (expectedTargetUid != null && !uid(expectedTargetUid!)) ||
        !RegExp(r'^[a-z][a-z0-9-]{4,62}$').hasMatch(projectId) ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(requestId)) {
      throw const SessionTransferFailure('INVALID_REQUEST');
    }
  }
  Map<String, Object?> toMap() => {'sourceApp':sourceApp,'targetApp':targetApp,
    'expectedSourceUid':expectedSourceUid,'expectedTargetUid':expectedTargetUid,
    'projectId':projectId,'requestId':requestId};
}

class SessionTransferReceipt {
  const SessionTransferReceipt({required this.uid, required this.requestId});
  final String uid, requestId;
}
