import 'src/transfer_native.dart'
  if (dart.library.js_interop) 'src/transfer_web.dart' as implementation;
import 'src/transfer_request.dart';
export 'src/transfer_request.dart';
class SwytchAccountSessionTransfer {
  static Future<SessionTransferReceipt> transfer(SessionTransferRequest request) =>
    implementation.transfer(request);
}
