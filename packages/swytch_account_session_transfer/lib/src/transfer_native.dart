import 'package:flutter/services.dart';
import 'transfer_request.dart';
const _channel = MethodChannel('com.vertexifycx.swytch/account_session_transfer');
Future<SessionTransferReceipt> transfer(SessionTransferRequest request) async {
  request.validate();
  try {
    final result = await _channel.invokeMapMethod<String,dynamic>('transfer',request.toMap());
    if (result?['uid'] != request.expectedSourceUid ||
        result?['requestId'] != request.requestId) {
      throw const SessionTransferFailure('TRANSFER_UNCONFIRMED');
    }
    return SessionTransferReceipt(uid:request.expectedSourceUid,requestId:request.requestId);
  } on PlatformException catch (error) {
    const allowed = {'INVALID_REQUEST','BUSY','PROJECT_MISMATCH','SESSION_CHANGED',
      'SIGN_IN_REQUIRED','REAUTHENTICATION_REQUIRED','TRANSFER_UNCONFIRMED'};
    throw SessionTransferFailure(allowed.contains(error.code)?error.code:'SDK_UNAVAILABLE');
  }
}
