import Foundation

public struct HarnessLaunchSpec: Equatable, Sendable {
    public let executablePath: String
    public let arguments: [String]
    public let workingDirectory: URL
    public let stdinData: Data?
}

public enum HarnessBuilder {
    public static let knownSearchPaths: [HarnessID: [String]] = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            .codex:     ["\(home)/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex"],
            .claude:    ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"],
            .agy:       ["\(home)/.local/bin/agy", "/opt/homebrew/bin/agy", "/usr/local/bin/agy"],
            .grok:      ["\(home)/.grok/bin/grok", "\(home)/.local/bin/grok", "/opt/homebrew/bin/grok"],
            .kimi:      ["\(home)/.kimi-code/bin/kimi", "\(home)/.local/bin/kimi", "/opt/homebrew/bin/kimi"],
            .codexhost: ["/Applications/codexhost.app/Contents/MacOS/codexhost"]
        ]
    }()

    public static func isSandboxedProcess() -> Bool {
        ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }

    public static func discoverInstalled() -> [DiscoveredHarness] {
        let fm = FileManager.default
        let sandboxed = isSandboxedProcess()
        return HarnessID.allCases.map { hid in
            if sandboxed {
                return DiscoveredHarness(
                    harness: hid,
                    executablePath: nil,
                    version: "via Bridge",
                    status: .bridgeOnly
                )
            }
            let candidates = knownSearchPaths[hid] ?? []
            if let path = candidates.first(where: { fm.isExecutableFile(atPath: $0) }) {
                let ver = readShortVersion(executablePath: path, harness: hid)
                return DiscoveredHarness(harness: hid, executablePath: path, version: ver, status: .ready)
            }
            return DiscoveredHarness(harness: hid, executablePath: nil, version: "not found", status: .missing)
        }
    }

    private static func readShortVersion(executablePath: String, harness: HarnessID) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executablePath)
        p.arguments = ["--version"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let txt = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let first = txt.components(separatedBy: .newlines).first, !first.isEmpty {
                return String(first.prefix(40))
            }
        } catch {
            return harness.displayName
        }
        return "ready"
    }

    public static func composePrompt(
        userPrompt: String,
        target: WorkspaceTarget?,
        profile: ConsoleProfile,
        theme: HandheldTheme,
        config: PortableStudioConfig
    ) -> String {
        let targetId = target?.id ?? "portable.workspace.root"
        let runtime = target?.runtime ?? "love"
        let targetPath = target?.relativePath ?? "."
        return """
        [Portable Studio Context]
        Target ID: \(targetId)
        Target Path: \(targetPath)
        Runtime: \(runtime)
        Target Viewport: \(profile.name) (\(profile.width)x\(profile.height), \(profile.aspectLabel))
        Theme ID: \(theme.id) (\(theme.name))
        Keycap Set: \(config.keycap.rawValue)
        Constraints:
        - Do not require touch input; 100% physical D-Pad/Gamepad navigable.
        - Respect 5% short-side safe zone and keep SELECT+START (800ms) reserved for system menu.
        - If writing LÖVE 11.5 Lua, strictly follow LuaJIT 5.1 syntax and reuse sdk/lua/portable/ modules when present.

        [User Request]
        \(userPrompt)
        """
    }

    public static func buildLaunchSpec(
        harness: HarnessID,
        executablePath: String,
        workspaceURL: URL,
        prompt: String
    ) -> HarnessLaunchSpec {
        let cwdPath = workspaceURL.path
        switch harness {
        case .codex:
            return HarnessLaunchSpec(
                executablePath: executablePath,
                arguments: ["exec", "-C", cwdPath, "--sandbox", "workspace-write", "--skip-git-repo-check", "--json", "-"],
                workingDirectory: workspaceURL,
                stdinData: prompt.data(using: .utf8)
            )
        case .claude:
            return HarnessLaunchSpec(
                executablePath: executablePath,
                arguments: ["-p", "--verbose", "--output-format", "stream-json", "--include-partial-messages"],
                workingDirectory: workspaceURL,
                stdinData: prompt.data(using: .utf8)
            )
        case .agy:
            return HarnessLaunchSpec(
                executablePath: executablePath,
                arguments: ["-p", prompt, "--sandbox", "--output-format", "stream-json"],
                workingDirectory: workspaceURL,
                stdinData: nil
            )
        case .grok:
            return HarnessLaunchSpec(
                executablePath: executablePath,
                arguments: ["--cwd", cwdPath, "--output-format", "stream-json", "--include-partial-messages", "-p", prompt],
                workingDirectory: workspaceURL,
                stdinData: nil
            )
        case .kimi:
            return HarnessLaunchSpec(
                executablePath: executablePath,
                arguments: ["-p", prompt, "--output-format", "stream-json"],
                workingDirectory: workspaceURL,
                stdinData: nil
            )
        case .codexhost:
            let reqId = "studio_\(UUID().uuidString.prefix(12))"
            return HarnessLaunchSpec(
                executablePath: executablePath,
                arguments: ["delegate", "start", "--harness", "codex", "--cwd", cwdPath, "--task-file", "-", "--request-id", reqId, "--format", "json"],
                workingDirectory: workspaceURL,
                stdinData: prompt.data(using: .utf8)
            )
        }
    }
}

public actor HarnessRunner {
    private var activeProcess: Process?

    public func cancel() {
        activeProcess?.terminate()
        activeProcess = nil
    }

    public func run(
        spec: HarnessLaunchSpec,
        onLine: @escaping @Sendable (String) -> Void
    ) async -> Int32 {
        await withCheckedContinuation { continuation in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: spec.executablePath)
            proc.arguments = spec.arguments
            proc.currentDirectoryURL = spec.workingDirectory

            var env = ProcessInfo.processInfo.environment
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let extraPaths = ["\(home)/.local/bin", "\(home)/.grok/bin", "\(home)/.kimi-code/bin", "/opt/homebrew/bin", "/usr/local/bin"]
            env["PATH"] = (extraPaths + [env["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
            proc.environment = env

            let outPipe = Pipe()
            let inPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = outPipe
            proc.standardInput = spec.stdinData != nil ? inPipe : FileHandle.nullDevice

            outPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty, let str = String(data: data, encoding: .utf8) else { return }
                for line in str.components(separatedBy: .newlines) where !line.isEmpty {
                    onLine(line)
                }
            }

            proc.terminationHandler = { finished in
                outPipe.fileHandleForReading.readabilityHandler = nil
                continuation.resume(returning: finished.terminationStatus)
            }

            self.activeProcess = proc
            do {
                try proc.run()
                if let stdinData = spec.stdinData {
                    try inPipe.fileHandleForWriting.write(contentsOf: stdinData)
                    try inPipe.fileHandleForWriting.close()
                }
            } catch {
                outPipe.fileHandleForReading.readabilityHandler = nil
                onLine("ERROR: \(error.localizedDescription)")
                continuation.resume(returning: -1)
            }
        }
    }

    public func checkBridgeAvailable(baseURL: URL = URL(string: "http://127.0.0.1:18420")!) async -> [DiscoveredHarness]? {
        let helloURL = baseURL.appendingPathComponent("v1/hello")
        var req = URLRequest(url: helloURL)
        req.timeoutInterval = 1.5
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let msg = json["msg"] as? [String: Any],
                  let hello = msg["hello.ok"] as? [String: Any],
                  let tools = hello["tools"] as? [[String: Any]] else {
                return nil
            }
            return tools.compactMap { item in
                guard let runnerStr = item["runner"] as? String,
                      let hid = HarnessID(rawValue: runnerStr) else { return nil }
                let stStr = item["status"] as? String ?? "missing"
                let ver = item["version"] as? String ?? stStr
                let status: HarnessStatus = (stStr == "ready") ? .ready : .missing
                return DiscoveredHarness(harness: hid, executablePath: "bridge://127.0.0.1:18420/\(runnerStr)", version: ver, status: status)
            }
        } catch {
            return nil
        }
    }
}
