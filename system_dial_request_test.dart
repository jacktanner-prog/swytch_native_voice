import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swytch_native_voice/swytch_native_voice.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.swytchhub.swytchmobile/native_voice');
  final calls = <String>[];
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    calls.clear();
  });
  test('Taking a system draft never places a call', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return '+12025550123';
    });
    expect(await SwytchNativeVoice.takePendingDialRequest(), '+12025550123');
    expect(calls, ['takePendingDialRequest']);
  });
  test('Absent request leaves dialer unchanged', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => null);
    expect(await SwytchNativeVoice.takePendingDialRequest(), isNull);
  });
  test('Older plugin remains compatible', () async {
    expect(await SwytchNativeVoice.takePendingDialRequest(), isNull);
    await SwytchNativeVoice.clearPendingDialRequest();
  });
  test('Sign-out cleanup only clears pending draft', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    await SwytchNativeVoice.clearPendingDialRequest();
    expect(calls, ['clearPendingDialRequest']);
  });
}
