import Foundation

/// What a closed app asks the server about a call that rings, with the token of the push. The token can read this one
/// call and decline it, nothing else.
struct ServerQuestion {
  static let tries = 5
  private static let http: URLSession = {
    let how = URLSessionConfiguration.ephemeral
    how.timeoutIntervalForRequest = 5
    return URLSession(configuration: how)
  }()

  let server: String?
  let callId: UUID
  let token: String

  /// On the main thread. Without a network it goes on ringing.
  func isOver(_ answer: @escaping (Bool) -> Void) {
    send("GET", "") { status, body in
      switch status {
      case 200: answer(body?["state"] as? String == "ended")
      case 401, 403, 404: answer(true)
      default: answer(false)
      }
    }
  }

  func decline(_ left: Int = ServerQuestion.tries) {
    send("POST", "/decline") { status, _ in
      guard status == nil || status! >= 500, left > 1 else { return }
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { decline(left - 1) }
    }
  }

  private func send(_ method: String, _ what: String, _ answer: @escaping (Int?, [String: Any]?) -> Void) {
    guard
      let server, let url = URL(string: "\(server)/v1/calls/\(callId.uuidString.lowercased())\(what)")
    else { return answer(nil, nil) }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    Self.http.dataTask(with: request) { data, reply, _ in
      let body = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
      DispatchQueue.main.async { answer((reply as? HTTPURLResponse)?.statusCode, body) }
    }.resume()
  }
}
