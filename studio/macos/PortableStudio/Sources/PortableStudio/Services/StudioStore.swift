import AppKit
import Foundation
import SwiftUI

@MainActor
public final class StudioStore: ObservableObject {
    @Published public var workspaceURL: URL?
    @Published public var targets: [WorkspaceTarget] = []
    @Published public var activeTarget: WorkspaceTarget?
    @Published public var stage: WorkflowStage = .vibeBuild

    @Published public var harnesses: [DiscoveredHarness] = []
    @Published public var selectedHarness: HarnessID = .codex
    @Published public var bridgeConnected: Bool = false

    @Published public var selectedProfile: ConsoleProfile = ConsoleProfile.presets[0]
    @Published public var selectedTheme: HandheldTheme = HandheldTheme.presets[0]
    @Published public var studioConfig: PortableStudioConfig = PortableStudioConfig()
    @Published public var showSafeZoneOverlay: Bool = true
    @Published public var previewShowDrawer: Bool = true

    @Published public var turns: [VibeTurn] = []
    @Published public var assetItems: [WorkspaceAssetItem] = []
    @Published public var faultState: HardwareFaultState = HardwareFaultState()
    @Published public var matrixReport: String = ""

    @Published public var lastPackage: PackageBuildResult?
    @Published public var statusMessage: String = "请打开本地项目目录或内置示例作品"
    @Published public var isBusy: Bool = false

    private let runner = HarnessRunner()

    public init() {
        refreshHarnesses()
    }

    public func refreshHarnesses() {
        let local = HarnessBuilder.discoverInstalled()
        harnesses = local
        if let readyFirst = local.first(where: { $0.status == .ready })?.harness {
            selectedHarness = readyFirst
        }
        Task {
            if let bridgeTools = await runner.checkBridgeAvailable() {
                self.bridgeConnected = true
                if HarnessBuilder.isSandboxedProcess() {
                    self.harnesses = bridgeTools
                    if let first = bridgeTools.first(where: { $0.status == .ready })?.harness {
                        self.selectedHarness = first
                    }
                }
            } else {
                self.bridgeConnected = false
            }
        }
    }

    public func openFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "选择 Portable 仓库或任意游戏/应用工作目录（无需打开源代码）"
        if panel.runModal() == .OK, let url = panel.url {
            loadWorkspace(url)
        }
    }

    public func openBuiltInSample() {
        let sampleURL = WorkspaceService.ensureBuiltInSampleWorkspace()
        loadWorkspace(sampleURL)
        statusMessage = "已加载沙箱内置示例工作区 Pocket Shift"
    }

    public func loadWorkspace(_ url: URL) {
        _ = url.startAccessingSecurityScopedResource()
        workspaceURL = url
        targets = WorkspaceService.scanTargets(in: url)
        activeTarget = targets.first
        studioConfig = WorkspaceService.loadConfig(from: url)
        if let matchedTheme = HandheldTheme.presets.first(where: { $0.id == studioConfig.themeId }) {
            selectedTheme = matchedTheme
        }
        refreshAssets()
        statusMessage = "已加载工作区：\(url.lastPathComponent)（共 \(targets.count) 个作品）"
    }

    public func selectTarget(_ target: WorkspaceTarget) {
        activeTarget = target
        refreshAssets()
        statusMessage = "当前作品：\(target.name) [\(target.runtime)]"
    }

    public func refreshAssets() {
        guard let dir = activeTarget?.directoryURL ?? workspaceURL else {
            assetItems = []
            return
        }
        assetItems = WorkspaceService.scanAssets(in: dir)
    }

    public func applyTheme(_ theme: HandheldTheme) {
        selectedTheme = theme
        studioConfig.themeId = theme.id
    }

    public func saveStudioConfigToWorkspace() {
        guard let ws = workspaceURL else {
            statusMessage = "请先打开一个工作区目录"
            return
        }
        do {
            try WorkspaceService.saveConfig(studioConfig, to: ws)
            statusMessage = "已写回 \(selectedTheme.name) 与键位映射到 portable.studio.json"
        } catch {
            statusMessage = "保存失败：\(error.localizedDescription)"
        }
    }

    public func sendPrompt(_ promptText: String, stageContext: String = "vibe") {
        let trimmed = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let ws = workspaceURL else {
            statusMessage = "请先打开工作区或加载示例作品"
            return
        }

        let harness = selectedHarness
        let fullPrompt = HarnessBuilder.composePrompt(
            userPrompt: "[\(stageContext)] \(trimmed)",
            target: activeTarget,
            profile: selectedProfile,
            theme: selectedTheme,
            config: studioConfig
        )

        let turn = VibeTurn(
            harness: harness,
            prompt: trimmed,
            title: "正在通过 \(harness.displayName) 生成并更新作品...",
            affectedChips: [selectedProfile.name, selectedTheme.name, activeTarget?.runtime ?? "love"]
        )
        turns.insert(turn, at: 0)
        isBusy = true
        statusMessage = "\(harness.displayName) 正在处理请求..."

        let discovered = harnesses.first(where: { $0.harness == harness })
        guard let exe = discovered?.executablePath, discovered?.status == .ready else {
            if let idx = turns.firstIndex(where: { $0.id == turn.id }) {
                turns[idx].isRunning = false
                turns[idx].succeeded = false
                turns[idx].title = "\(harness.displayName) 当前未就绪（\(discovered?.status.label ?? "未安装")）"
                turns[idx].changes = [
                    "Mac App Store 沙箱版需先启动本地伴侣 portable-studio-bridge，或使用 Direct DMG 版直连本机 CLI。",
                    "其余舞台（主题切换、键位映射、内嵌试玩与打包）当前即可直接使用。"
                ]
            }
            isBusy = false
            return
        }

        if exe.hasPrefix("bridge://") {
            runViaBridge(turnId: turn.id, runnerName: harness.rawValue, workspace: ws, prompt: fullPrompt)
            return
        }

        let spec = HarnessBuilder.buildLaunchSpec(
            harness: harness,
            executablePath: exe,
            workspaceURL: activeTarget?.directoryURL ?? ws,
            prompt: fullPrompt
        )

        Task { [weak self] in
            guard let self else { return }
            let code = await runner.run(spec: spec) { [weak self] line in
                Task { @MainActor in
                    guard let self, let idx = self.turns.firstIndex(where: { $0.id == turn.id }) else { return }
                    self.turns[idx].rawOutput += line + "\n"
                }
            }
            if let idx = self.turns.firstIndex(where: { $0.id == turn.id }) {
                self.turns[idx].isRunning = false
                self.turns[idx].succeeded = (code == 0)
                self.turns[idx].title = (code == 0) ? "已完成修改（请点击右侧试玩验真）" : "执行结束（退出码 \(code)）"
                self.turns[idx].changes = Self.summarizeOutput(self.turns[idx].rawOutput, success: code == 0)
            }
            self.isBusy = false
            self.refreshAssets()
            self.statusMessage = (code == 0) ? "\(harness.displayName) 执行完成" : "\(harness.displayName) 执行返回异常 \(code)"
        }
    }

    private func runViaBridge(turnId: UUID, runnerName: String, workspace: URL, prompt: String) {
        Task {
            do {
                let startURL = URL(string: "http://127.0.0.1:18420/v1/jobs/generate")!
                var req = URLRequest(url: startURL)
                req.httpMethod = "POST"
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try JSONSerialization.data(withJSONObject: [
                    "runner": runnerName,
                    "workspace": (activeTarget?.directoryURL ?? workspace).path,
                    "prompt": prompt
                ])
                let (data, _) = try await URLSession.shared.data(for: req)
                guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let jobId = obj["jobId"] as? String else {
                    throw NSError(domain: "Bridge", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid bridge reply"])
                }
                let evURL = URL(string: "http://127.0.0.1:18420/v1/jobs/\(jobId)/events")!
                let (bytes, _) = try await URLSession.shared.bytes(from: evURL)
                for try await line in bytes.lines {
                    if line.hasPrefix("data: ") {
                        let jsonStr = String(line.dropFirst(6))
                        if let idx = self.turns.firstIndex(where: { $0.id == turnId }) {
                            self.turns[idx].rawOutput += jsonStr + "\n"
                            if jsonStr.contains("\"succeeded\"") {
                                self.turns[idx].isRunning = false
                                self.turns[idx].succeeded = true
                                self.turns[idx].title = "伴侣桥已完成执行"
                            } else if jsonStr.contains("\"failed\"") {
                                self.turns[idx].isRunning = false
                                self.turns[idx].succeeded = false
                                self.turns[idx].title = "伴侣桥执行失败"
                            }
                        }
                    }
                }
            } catch {
                if let idx = self.turns.firstIndex(where: { $0.id == turnId }) {
                    self.turns[idx].isRunning = false
                    self.turns[idx].succeeded = false
                    self.turns[idx].title = "伴侣桥调用失败：\(error.localizedDescription)"
                }
            }
            self.isBusy = false
            self.refreshAssets()
        }
    }

    public func cancelActiveJob() {
        Task {
            await runner.cancel()
            isBusy = false
            statusMessage = "已取消当前 AI 任务"
        }
    }

    public func launchLovePlaytest() {
        guard let target = activeTarget else {
            statusMessage = "未选择可运行的作品"
            return
        }
        guard !HarnessBuilder.isSandboxedProcess() else {
            statusMessage = "沙箱版请启动伴侣桥或用访达打开作品目录试玩 LÖVE"
            return
        }
        guard let loveBin = WorkspaceService.findLoveBinary() else {
            statusMessage = "本机未找到 LÖVE 11.5（可通过 brew install --cask love 安装）"
            return
        }
        let wsRoot = workspaceURL
        Task {
            // Apply simulated fault state first if simulator/simctl.py exists in workspace
            if let ws = wsRoot {
                let simctl = ws.appendingPathComponent("simulator/simctl.py")
                if FileManager.default.fileExists(atPath: simctl.path) {
                    let simProc = Process()
                    simProc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                    simProc.arguments = [
                        "python3", simctl.path, "run", target.directoryURL.path,
                        "--scale", "2"
                    ]
                    var env = ProcessInfo.processInfo.environment
                    env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "")
                    simProc.environment = env
                    // Mutate fault state before running
                    let mutProc = Process()
                    mutProc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                    mutProc.arguments = [
                        "python3", simctl.path, "set",
                        "--battery", "\(faultState.batteryPct)",
                        "--temp-c", "\(faultState.tempC)",
                        "--mem-avail-mib", "\(faultState.memAvailMiB)",
                        "--net", faultState.netMode
                    ]
                    mutProc.environment = env
                    try? mutProc.run()
                    mutProc.waitUntilExit()
                    try? simProc.run()
                    self.statusMessage = "已在 RG351P 硬件孪生中拉起 \(target.name)"
                    return
                }
            }

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: loveBin)
            proc.arguments = [target.directoryURL.path]
            try? proc.run()
            self.statusMessage = "已在 LÖVE 11.5 窗口拉起 \(target.name)"
        }
    }

    public func runFourScenarioSimMatrix() {
        guard let ws = workspaceURL else { return }
        let simctl = ws.appendingPathComponent("simulator/simctl.py")
        guard FileManager.default.fileExists(atPath: simctl.path) else {
            matrixReport = "当前目录未包含 simulator/simctl.py（请打开 PortableConsole 仓库）"
            return
        }
        matrixReport = "正在运行 4 场景 RG351P 硬件故障回归矩阵..."
        Task.detached {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            proc.arguments = ["python3", simctl.path, "test-matrix"]
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "")
            proc.environment = env
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            try? proc.run()
            proc.waitUntilExit()
            let txt = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            await MainActor.run {
                self.matrixReport = txt.trimmingCharacters(in: .whitespacesAndNewlines)
                self.statusMessage = (proc.terminationStatus == 0) ? "4 场景仿真矩阵全部通过" : "仿真矩阵存在异常"
            }
        }
    }

    public func packageActiveTarget() {
        guard let target = activeTarget, let ws = workspaceURL else {
            statusMessage = "请先选择要打包的作品"
            return
        }
        do {
            let pkg = try WorkspaceService.packageTarget(target, workspaceURL: ws)
            lastPackage = pkg
            statusMessage = "已打包 \(pkg.artifactURL.lastPathComponent) · SHA256 \(pkg.sha256.prefix(12))..."
        } catch {
            statusMessage = "打包失败：\(error.localizedDescription)"
        }
    }

    private static func summarizeOutput(_ raw: String, success: Bool) -> [String] {
        let lines = raw.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if lines.isEmpty {
            return [success ? "任务已执行完成，请在右侧试玩或点击 LÖVE 验证。" : "未返回标准输出，请检查 CLI 登录状态。"]
        }
        return Array(lines.suffix(3).map { String($0.prefix(120)) })
    }
}
