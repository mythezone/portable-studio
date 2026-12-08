import XCTest
@testable import PortableStudio

final class PortableStudioTests: XCTestCase {
    func testHarnessLaunchSpecsForAllSixCLIs() {
        let ws = URL(fileURLWithPath: "/tmp/test-portable-ws")
        for hid in HarnessID.allCases {
            let spec = HarnessBuilder.buildLaunchSpec(
                harness: hid,
                executablePath: "/usr/local/bin/\(hid.rawValue)",
                workspaceURL: ws,
                prompt: "Add double jump"
            )
            XCTAssertFalse(spec.arguments.isEmpty, "Arguments must not be empty for \(hid)")
            XCTAssertEqual(spec.workingDirectory, ws)
            switch hid {
            case .codex:
                XCTAssertEqual(spec.arguments.first, "exec")
                XCTAssertNotNil(spec.stdinData)
            case .claude:
                XCTAssertTrue(spec.arguments.contains("-p"))
                XCTAssertNotNil(spec.stdinData)
            case .agy, .grok, .kimi:
                XCTAssertTrue(spec.arguments.contains("-p"))
            case .codexhost:
                XCTAssertEqual(Array(spec.arguments.prefix(2)), ["delegate", "start"])
                XCTAssertNotNil(spec.stdinData)
            }
        }
    }

    func testAllFiveThemesAndKeycapsDefined() {
        XCTAssertEqual(HandheldTheme.presets.count, 5)
        XCTAssertEqual(ConsoleProfile.presets.count, 4)
        XCTAssertEqual(KeycapSet.xbox.label(for: "south"), "A")
        XCTAssertEqual(KeycapSet.ns.label(for: "south"), "B")
        XCTAssertEqual(KeycapSet.ps.label(for: "south"), "×")
    }

    func testConfigRoundTripPersistence() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ps_test_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var cfg = PortableStudioConfig()
        cfg.themeId = "dmg_olive"
        cfg.keycap = .ns
        cfg.deadzoneLeft = 0.22
        try WorkspaceService.saveConfig(cfg, to: tmp)

        let loaded = WorkspaceService.loadConfig(from: tmp)
        XCTAssertEqual(loaded, cfg)
    }

    func testBuiltInSampleWorkspaceScansAndPackagesCleanly() throws {
        let sample = WorkspaceService.ensureBuiltInSampleWorkspace()
        let targets = WorkspaceService.scanTargets(in: sample)
        XCTAssertEqual(targets.count, 1)
        XCTAssertEqual(targets[0].id, "portable.sample.pocketshift")
        let pkg = try WorkspaceService.packageTarget(targets[0], workspaceURL: sample)
        XCTAssertEqual(pkg.sha256.count, 64)
        XCTAssertGreaterThan(pkg.byteCount, 100)
        XCTAssertTrue(pkg.storeEntryJSON.contains("portable.sample.pocketshift"))
    }
}
