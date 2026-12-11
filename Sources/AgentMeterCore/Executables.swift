import Foundation

/// Finds agent CLIs. An app started from Finder gets a short PATH, so the usual install folders are searched too.
public struct ExecutableLocator: Sendable {
  public let directories: [URL]

  public init(
    home: URL = .homeDirectory,
    path: String? = ProcessInfo.processInfo.environment["PATH"]
  ) {
    var candidates = (path ?? "").split(separator: ":").map { URL(filePath: String($0)) }
    candidates += ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"].map {
      URL(filePath: $0)
    }
    candidates += [".local/bin", ".npm-global/bin", ".bun/bin", ".volta/bin", ".cargo/bin"].map {
      home.appending(path: $0)
    }
    let nvm = home.appending(path: ".nvm/versions/node")
    let versions =
      (try? FileManager.default.contentsOfDirectory(at: nvm, includingPropertiesForKeys: nil)) ?? []
    candidates += versions.sorted { $0.lastPathComponent > $1.lastPathComponent }.map {
      $0.appending(path: "bin")
    }

    var seen = Set<String>()
    directories = candidates.filter { seen.insert($0.path(percentEncoded: false)).inserted }
  }

  public func find(_ name: String) -> URL? {
    directories.lazy
      .map { $0.appending(path: name) }
      .first { FileManager.default.isExecutableFile(atPath: $0.path(percentEncoded: false)) }
  }

  /// The app's environment with PATH set to the search folders, so a script CLI finds its interpreter.
  public func environment(prepending first: [URL] = []) -> [String: String] {
    var environment = ProcessInfo.processInfo.environment
    environment["PATH"] = (first + directories).map { $0.path(percentEncoded: false) }.joined(
      separator: ":")
    return environment
  }
}

/// A folder whose `open` and `xdg-open` do nothing. Put it first on PATH so a CLI cannot open a sign-in page.
enum NoBrowser {
  static let directory: URL? = {
    let directory = FileManager.default.temporaryDirectory.appending(path: "agent-meter-no-browser")
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for name in ["open", "xdg-open"] {
      let file = directory.appending(path: name)
      try? Data("#!/bin/sh\nexit 0\n".utf8).write(to: file)
      try? FileManager.default.setAttributes(
        [.posixPermissions: 0o755], ofItemAtPath: file.path(percentEncoded: false))
    }
    let open = directory.appending(path: "open").path(percentEncoded: false)
    return FileManager.default.isExecutableFile(atPath: open) ? directory : nil
  }()
}
