import Flutter
import Foundation
import FirebaseCore
import FirebaseAuth

public final class SwytchAccountSessionTransferPlugin: NSObject, FlutterPlugin {
  private static let claimLock = NSLock()
  private static var activeClaim: UUID?
  private var attached = true
  private static func acquireClaim() -> UUID? {
    claimLock.lock(); defer { claimLock.unlock() }
    guard activeClaim == nil else { return nil }
    let claim = UUID(); activeClaim = claim; return claim
  }
  private static func ownsClaim(_ claim: UUID) -> Bool {
    claimLock.lock(); defer { claimLock.unlock() }; return activeClaim == claim
  }
  private static func releaseClaim(_ claim: UUID) -> Bool {
    claimLock.lock(); defer { claimLock.unlock() }
    guard activeClaim == claim else { return false }; activeClaim = nil; return true
  }
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "com.vertexifycx.swytch/account_session_transfer", binaryMessenger: registrar.messenger())
    let instance = SwytchAccountSessionTransferPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.publish(instance)
  }
  public func detachFromEngine(for registrar: FlutterPluginRegistrar) { attached = false }
  private func app(_ name: String) -> FirebaseApp? { return name == "[DEFAULT]" ? FirebaseApp.app() : FirebaseApp.app(name: name) }
  private func valid(_ value: String, _ pattern: String) -> Bool { return value.range(of: pattern, options: .regularExpression) != nil }
  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "transfer" else { result(FlutterMethodNotImplemented); return }
    guard let data = call.arguments as? [String: Any], Set(data.keys) == Set(["sourceApp","targetApp","expectedSourceUid","expectedTargetUid","projectId","requestId"]),
      let sourceName=data["sourceApp"] as? String, let targetName=data["targetApp"] as? String,
      let uid=data["expectedSourceUid"] as? String, let project=data["projectId"] as? String,
      let requestId=data["requestId"] as? String,
      valid(sourceName,"^(\\[DEFAULT\\]|swytch-account-[A-Za-z0-9_-]{1,96})$"), valid(targetName,"^(\\[DEFAULT\\]|swytch-account-[A-Za-z0-9_-]{1,96})$"),
      valid(uid,"^[A-Za-z0-9_-]{1,128}$"), valid(project,"^[a-z][a-z0-9-]{4,62}$"), valid(requestId,"^[a-f0-9]{32}$"),
      (data["expectedTargetUid"] is NSNull || data["expectedTargetUid"] is String) else {
      result(FlutterError(code: "INVALID_REQUEST", message: "Invalid account switch.", details: nil)); return
    }
    let previous = data["expectedTargetUid"] as? String
    if let previous, !valid(previous,"^[A-Za-z0-9_-]{1,128}$") { result(FlutterError(code: "INVALID_REQUEST", message: "Invalid account switch.", details: nil)); return }
    guard let claim = Self.acquireClaim() else { result(FlutterError(code: "BUSY", message: "An account switch is already in progress.", details: nil)); return }
    func fail(_ code: String) { if Self.releaseClaim(claim) { result(FlutterError(code: code, message: "Refresh account access before switching.", details: nil)) } }
    guard let sourceApp=app(sourceName), let targetApp=app(targetName), sourceApp.options.projectID==project, targetApp.options.projectID==project, let apiKey=sourceApp.options.apiKey, !apiKey.isEmpty, apiKey==targetApp.options.apiKey else { fail("PROJECT_MISMATCH"); return }
    let source=Auth.auth(app:sourceApp),target=Auth.auth(app:targetApp)
    guard let user=source.currentUser, user.uid==uid, target.currentUser?.uid==previous, source.tenantID==nil, target.tenantID==nil else { fail("SESSION_CHANGED"); return }
    user.getIDTokenForcingRefresh(true) { _, error in
      guard error==nil else { fail("REAUTHENTICATION_REQUIRED"); return }
      guard Self.ownsClaim(claim), self.attached, source.currentUser?.uid==uid, target.currentUser?.uid==previous, source.tenantID==nil, target.tenantID==nil else { fail("SESSION_CHANGED"); return }
      target.updateCurrentUser(user) { error in
        guard error==nil, Self.ownsClaim(claim), self.attached, source.currentUser?.uid==uid, target.currentUser?.uid==uid else { fail("TRANSFER_UNCONFIRMED"); return }
        if Self.releaseClaim(claim) { result(["uid":uid,"requestId":requestId]) }
      }
    }
  }
}
