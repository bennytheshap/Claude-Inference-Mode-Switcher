import Foundation

enum DeploymentMode: String, CaseIterable {
    case subscription = "1p"
    case thirdParty = "3p"
}

/// Reads and writes `deploymentMode` in Claude Desktop's config file.
struct ConfigStore {
    /// Claude Desktop reads `deploymentMode` from the `Claude-3p` folder in both modes.
    /// The same key in the `Claude` folder has no effect.
    static let defaultURL = URL.homeDirectory
        .appending(path: "Library/Application Support/Claude-3p/claude_desktop_config.json")

    private static let key = "deploymentMode"

    let url: URL

    struct InvalidConfigError: LocalizedError {
        let url: URL
        var errorDescription: String? {
            "\(url.path) isn't valid JSON settings, so it was left unchanged."
        }
    }

    func currentMode() -> DeploymentMode? {
        (try? load())?[Self.key].flatMap { $0 as? String }.flatMap(DeploymentMode.init)
    }

    /// Changes only `deploymentMode`. Throws without touching the file if it can't be parsed.
    func setMode(_ mode: DeploymentMode) throws {
        var config = try load()
        config[Self.key] = mode.rawValue
        let data = try JSONSerialization.data(
            withJSONObject: config, options: [.prettyPrinted, .withoutEscapingSlashes])

        // An atomic write replaces the file, so follow symlinks and carry permissions over.
        let target = url.resolvingSymlinksInPath()
        let files = FileManager.default
        let permissions = (try? files.attributesOfItem(atPath: target.path))?[.posixPermissions] ?? 0o600
        try files.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try data.write(to: target, options: .atomic)
        try files.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path)
    }

    private func load() throws -> [String: Any] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return [:]
        }
        guard let config = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InvalidConfigError(url: url)
        }
        return config
    }
}
