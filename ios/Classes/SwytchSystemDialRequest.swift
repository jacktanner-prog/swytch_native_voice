import Foundation

/// A system request is a short-lived dialer draft, never permission to call.
final class SwytchSystemDialRequest {
  private var pending: (number: String, received: Date)?
  private var last: (number: String, received: Date)?
  private let lifetime: TimeInterval = 120

  static func phoneNumber(_ raw: String) -> String? {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty, value.count <= 80 else { return nil }
    let allowed = CharacterSet(charactersIn: "+0123456789 ()-.")
    guard value.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
    let compact = value.filter { "+0123456789".contains($0) }
    let digits = compact.hasPrefix("+") ? String(compact.dropFirst()) : compact
    guard (7...15).contains(digits.count),
          digits.allSatisfy({ "0123456789".contains($0) }) else { return nil }
    return compact
  }

  static func phoneNumber(from url: URL) -> String? {
    guard url.scheme?.lowercased() == "tel" else { return nil }
    // Reject extensions, USSD, queries and URL hosts rather than stripping them.
    let raw = String(url.absoluteString.dropFirst(4))
    guard let decoded = raw.removingPercentEncoding else { return nil }
    return phoneNumber(decoded)
  }

  @discardableResult
  func enqueue(_ number: String, now: Date = Date()) -> Bool {
    guard let normalized = Self.phoneNumber(number) else { return false }
    if let previous = last, previous.number == normalized,
       now.timeIntervalSince(previous.received) >= 0,
       now.timeIntervalSince(previous.received) < 2 { return true }
    pending = (normalized, now)
    last = (normalized, now)
    return true
  }

  func hasPending(now: Date = Date()) -> Bool {
    guard let request = pending else { return false }
    let age = now.timeIntervalSince(request.received)
    if age < 0 || age > lifetime { pending = nil; return false }
    return true
  }

  func take(now: Date = Date()) -> String? {
    guard hasPending(now: now) else { return nil }
    let number = pending?.number
    pending = nil
    return number
  }

  func clear() { pending = nil; last = nil }
}
