import Foundation

public struct HTTPResponse: Sendable {
  public let status: Int
  /// Header names in lower case.
  public let headers: [String: String]
  public let body: Data

  public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
    self.status = status
    self.headers = headers
    self.body = body
  }

  /// `Retry-After` in seconds, when the server sends a number.
  public var retryAfter: TimeInterval? {
    headers["retry-after"].flatMap { TimeInterval($0.trimmingCharacters(in: .whitespaces)) }
  }
}

public protocol HTTPTransport: Sendable {
  func send(_ request: URLRequest) async throws -> HTTPResponse
}

/// An ephemeral session: no cookies, no cache on disk.
public struct URLSessionTransport: HTTPTransport {
  private let session: URLSession

  public init(session: URLSession = URLSession(configuration: .ephemeral)) {
    self.session = session
  }

  public func send(_ request: URLRequest) async throws -> HTTPResponse {
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    var headers: [String: String] = [:]
    for (key, value) in http.allHeaderFields {
      if let key = key as? String, let value = value as? String {
        headers[key.lowercased()] = value
      }
    }
    return HTTPResponse(status: http.statusCode, headers: headers, body: data)
  }
}
