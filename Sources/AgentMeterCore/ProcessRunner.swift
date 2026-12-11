import Foundation

public struct ProcessOutput: Sendable {
  public let status: Int32
  public let stdout: Data
  public let stderr: Data

  public init(status: Int32, stdout: Data, stderr: Data = Data()) {
    self.status = status
    self.stdout = stdout
    self.stderr = stderr
  }
}

public enum ProcessFailure: Error, Sendable, Equatable {
  case launch(String)
  case timedOut
  case cancelled
}

public protocol ProcessRunning: Sendable {
  func run(
    _ executable: URL, arguments: [String], environment: [String: String]?, timeout: Duration
  ) async throws(ProcessFailure) -> ProcessOutput
}

extension ProcessRunning {
  public func run(
    _ executable: URL, arguments: [String], timeout: Duration = .seconds(20)
  ) async throws(ProcessFailure) -> ProcessOutput {
    try await run(executable, arguments: arguments, environment: nil, timeout: timeout)
  }
}

/// Runs a child process with stdin closed. No shell is involved.
public struct ProcessRunner: ProcessRunning {
  public init() {}

  public func run(
    _ executable: URL, arguments: [String], environment: [String: String]?, timeout: Duration
  ) async throws(ProcessFailure) -> ProcessOutput {
    let process = Process()
    process.executableURL = executable
    process.arguments = arguments
    if let environment { process.environment = environment }
    process.standardInput = FileHandle.nullDevice
    let stdout = Pipe()
    let stderr = Pipe()
    process.standardOutput = stdout
    process.standardError = stderr
    do {
      try process.run()
    } catch {
      throw .launch(error.localizedDescription)
    }

    let child = ChildProcess(process)
    let watchdog = Task.detached {
      try await Task.sleep(for: timeout)
      child.kill()
    }
    // Read both pipes to the end, so a full pipe never blocks the child.
    // A cancelled task stops the child instead of waiting for it.
    let outHandle = stdout.fileHandleForReading
    let errHandle = stderr.fileHandleForReading
    let (outData, errData) = await withTaskCancellationHandler {
      async let out = Self.drain(outHandle)
      async let err = Self.drain(errHandle)
      return await (out, err)
    } onCancel: {
      child.kill()
    }
    process.waitUntilExit()
    watchdog.cancel()

    if Task.isCancelled { throw .cancelled }
    if child.wasKilled { throw .timedOut }
    return ProcessOutput(status: process.terminationStatus, stdout: outData, stderr: errData)
  }

  private static func drain(_ handle: FileHandle) async -> Data {
    await withCheckedContinuation { continuation in
      DispatchQueue.global(qos: .utility).async {
        continuation.resume(returning: handle.readDataToEndOfFile())
      }
    }
  }
}

/// A running process that a watchdog on another task can stop.
final class ChildProcess: @unchecked Sendable {
  private let process: Process
  private let lock = NSLock()
  private var killed = false

  init(_ process: Process) { self.process = process }

  func kill() {
    lock.withLock {
      guard process.isRunning else { return }
      killed = true
      process.terminate()
    }
  }

  var wasKilled: Bool { lock.withLock { killed } }
}
