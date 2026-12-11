import Foundation

/// Codex's plan limits, asked from `codex app-server` with JSON-RPC. The CLI handles its own sign-in.
public struct CodexProvider: UsageProvider {
  public let id = ProviderID.codex

  private let locator: ExecutableLocator
  private let home: URL
  private let now: @Sendable () -> Date

  public init(
    locator: ExecutableLocator = ExecutableLocator(),
    home: URL = .homeDirectory,
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.locator = locator
    self.home = home
    self.now = now
  }

  private var codexHome: URL {
    ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(filePath: $0) }
      ?? home.appending(path: ".codex")
  }

  public func isInstalled() async -> Bool {
    locator.find("codex") != nil
  }

  public func fetch() async throws(ProviderError) -> UsageRecord {
    guard let codex = locator.find("codex") else { throw .notInUse }
    if Self.signedInWithAPIKey(codexHome.appending(path: "auth.json")) {
      throw .unavailable("Codex is signed in with an API key, which has no plan limits.")
    }
    let result = try await Self.askAppServer(codex, environment: locator.environment())
    let usage = try CodexUsageParser.usage(from: result)
    return UsageRecord(provider: .codex, plan: usage.plan, windows: usage.windows, fetchedAt: now())
  }

  /// An API key in auth.json and no ChatGPT tokens.
  static func signedInWithAPIKey(_ url: URL) -> Bool {
    guard let data = try? Data(contentsOf: url),
      let auth = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return false }
    let key = auth["OPENAI_API_KEY"] as? String ?? ""
    return !key.isEmpty && auth["tokens"] as? [String: Any] == nil
  }

  private static func askAppServer(_ codex: URL, environment: [String: String])
    async throws(ProviderError) -> Data
  {
    let process = Process()
    process.executableURL = codex
    process.arguments = ["-s", "read-only", "-a", "on-request", "app-server"]
    process.environment = environment
    let stdin = Pipe()
    let stdout = Pipe()
    process.standardInput = stdin
    process.standardOutput = stdout
    process.standardError = FileHandle.nullDevice

    let (lines, continuation) = AsyncStream.makeStream(of: Data.self)
    let splitter = LineSplitter()
    stdout.fileHandleForReading.readabilityHandler = { handle in
      let chunk = handle.availableData
      guard !chunk.isEmpty else {
        handle.readabilityHandler = nil
        continuation.finish()
        return
      }
      for line in splitter.append(chunk) { continuation.yield(line) }
    }

    do {
      try process.run()
    } catch {
      throw .failed("Codex's app-server could not start.")
    }
    let child = ChildProcess(process)
    // Stopping the server ends stdout, which ends the exchange below.
    let watchdog = Task.detached {
      try await Task.sleep(for: .seconds(15))
      child.kill()
    }
    defer {
      watchdog.cancel()
      child.kill()
    }

    let input = stdin.fileHandleForWriting
    return try await CodexRPC.rateLimits(send: { try input.write(contentsOf: $0) }, lines: lines)
  }
}

/// The JSON-RPC exchange with `codex app-server`: initialize, then `account/rateLimits/read`.
enum CodexRPC {
  static func rateLimits(
    send: (Data) throws -> Void, lines: AsyncStream<Data>
  ) async throws(ProviderError) -> Data {
    var iterator = lines.makeAsyncIterator()
    try write(
      send,
      [
        "jsonrpc": "2.0", "id": 1, "method": "initialize",
        "params": ["clientInfo": ["name": "agent-meter", "version": "1"]],
      ])
    _ = try await result(of: 1, from: &iterator)
    try write(send, ["jsonrpc": "2.0", "method": "initialized", "params": [String: String]()])
    try write(send, ["jsonrpc": "2.0", "id": 2, "method": "account/rateLimits/read"])
    return try await result(of: 2, from: &iterator)
  }

  private static func write(_ send: (Data) throws -> Void, _ message: [String: Any])
    throws(ProviderError)
  {
    do {
      var line = try JSONSerialization.data(withJSONObject: message)
      line.append(UInt8(ascii: "\n"))
      try send(line)
    } catch {
      throw .failed("Codex's app-server stopped.")
    }
  }

  /// Skips notifications and other answers until the answer to `id` arrives.
  private static func result(
    of id: Int, from iterator: inout AsyncStream<Data>.Iterator
  ) async throws(ProviderError) -> Data {
    while let line = await iterator.next() {
      guard let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
        message["id"] as? Int == id
      else { continue }
      if let error = message["error"] as? [String: Any] {
        let text = (error["message"] as? String ?? "").lowercased()
        if ["auth", "login", "sign in", "chatgpt"].contains(where: text.contains) {
          throw .signedOut("Run `codex login` to show Codex's limits.")
        }
        throw .failed("Codex's app-server refused the request.")
      }
      guard let result = message["result"],
        let data = try? JSONSerialization.data(withJSONObject: result)
      else {
        throw .failed("Codex's app-server sent an empty answer.")
      }
      return data
    }
    throw .failed("Codex's app-server stopped before it answered.")
  }
}

/// Splits a byte stream into lines. Chunks arrive on one queue at a time, but the lock keeps this safe anyway.
final class LineSplitter: @unchecked Sendable {
  private let lock = NSLock()
  private var buffer = Data()

  func append(_ chunk: Data) -> [Data] {
    lock.withLock {
      buffer.append(chunk)
      var lines: [Data] = []
      while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
        lines.append(Data(buffer[buffer.startIndex..<newline]))
        buffer = Data(buffer[buffer.index(after: newline)...])
      }
      return lines
    }
  }
}
