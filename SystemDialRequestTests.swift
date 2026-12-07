import Foundation

@main
struct SystemDialRequestTests {
  static func main() {
    let good = ["+1 (202) 555-0123": "+12025550123", "4079628297": "4079628297"]
    for (input, expected) in good {
      precondition(SwytchSystemDialRequest.phoneNumber(input) == expected)
    }
    for input in ["", "911", "112", "*123#", "+1+8582983941", "12025550123;ext=4", "12025550123?call=1", "1234567890123456", "８５８２９８３９４１"] {
      precondition(SwytchSystemDialRequest.phoneNumber(input) == nil, "Accepted unsafe phone syntax")
    }
    for input in ["https://example.com", "tel://12025550123", "tel:+12025550123;ext=2", "tel:+12025550123%23", "telprompt:+12025550123"] {
      precondition(SwytchSystemDialRequest.phoneNumber(from: URL(string: input)!) == nil)
    }
    precondition(SwytchSystemDialRequest.phoneNumber(from: URL(string: "tel:%2B12025550123")!) == "+12025550123")
    let queue = SwytchSystemDialRequest()
    let start = Date(timeIntervalSince1970: 1000)
    precondition(queue.enqueue("+12025550123", now: start))
    precondition(queue.take(now: start) == "+12025550123")
    precondition(queue.take(now: start) == nil, "Request replayed")
    precondition(queue.enqueue("+12025550123", now: start.addingTimeInterval(1)))
    precondition(queue.take(now: start.addingTimeInterval(1)) == nil, "Duplicate callback replayed")
    precondition(queue.enqueue("+12025550123", now: start.addingTimeInterval(3)))
    precondition(queue.take(now: start.addingTimeInterval(124)) == nil, "Expired request replayed")
    precondition(queue.enqueue("+12025550123", now: start.addingTimeInterval(130)))
    queue.clear()
    precondition(queue.take(now: start.addingTimeInterval(131)) == nil, "Signed-out request replayed")
    precondition(queue.enqueue("+12025550123", now: start.addingTimeInterval(140)))
    precondition(queue.take(now: start.addingTimeInterval(139)) == nil, "Future-dated request accepted")
    print("System dial request normalization, URI rejection, once-only delivery, duplicate, expiry and sign-out tests PASS")
  }
}
