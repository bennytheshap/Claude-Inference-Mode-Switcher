import XCTest

final class ConfigStoreTests: XCTestCase {
    private var directory: URL!
    private var file: URL!
    private var store: ConfigStore!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent("config.json")
        store = ConfigStore(url: file)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func write(_ text: String) throws {
        try Data(text.utf8).write(to: file)
    }

    private func object() throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSDictionary)
    }

    func testSwitchesBothWaysAndKeepsOtherSettings() throws {
        let rest = #""mcpServers":{"a":{"command":"/bin/x","args":["é"]}},"n":1.5,"flag":true,"none":null"#
        try write(#"{"deploymentMode":"1p",\#(rest)}"#)
        for mode in [DeploymentMode.thirdParty, .subscription] {
            try store.setMode(mode)
            XCTAssertEqual(store.currentMode(), mode)
            let expected = try JSONSerialization.jsonObject(
                with: Data(#"{"deploymentMode":"\#(mode.rawValue)",\#(rest)}"#.utf8)) as? NSDictionary
            XCTAssertEqual(try object(), expected)
        }
    }

    func testRawValues() {
        XCTAssertEqual(DeploymentMode.subscription.rawValue, "1p")
        XCTAssertEqual(DeploymentMode.thirdParty.rawValue, "3p")
    }

    func testAddsMissingKey() throws {
        try write(#"{"preferences":{}}"#)
        XCTAssertNil(store.currentMode())
        try store.setMode(.thirdParty)
        XCTAssertEqual(try object(), ["preferences": [String: Any](), "deploymentMode": "3p"])
    }

    func testInvalidFilesAreLeftUntouched() throws {
        for text in ["{ not json", "[]", ""] {
            try write(text)
            XCTAssertThrowsError(try store.setMode(.thirdParty))
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), text)
        }
    }

    func testCreatesMissingFilePrivately() throws {
        let nested = directory.appendingPathComponent("Claude-3p/config.json")
        try ConfigStore(url: nested).setMode(.thirdParty)
        XCTAssertEqual(ConfigStore(url: nested).currentMode(), .thirdParty)
        XCTAssertEqual(try permissions(nested), 0o600)
    }

    func testKeepsPermissions() throws {
        try write("{}")
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        try store.setMode(.thirdParty)
        XCTAssertEqual(try permissions(file), 0o600)
    }

    func testKeepsSymlink() throws {
        let target = directory.appendingPathComponent("real.json")
        try Data("{}".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        try store.setMode(.thirdParty)
        XCTAssertEqual(ConfigStore(url: target).currentMode(), .thirdParty)
        XCTAssertNoThrow(try FileManager.default.destinationOfSymbolicLink(atPath: file.path))
    }

    private func permissions(_ url: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    }
}
