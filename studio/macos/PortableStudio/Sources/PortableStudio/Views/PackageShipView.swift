import AppKit
import SwiftUI

struct PackageShipView: View {
    @ObservedObject var store: StudioStore
    @State private var showJSON = false
    @State private var copiedNote = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // One-Click Bundle & SHA-256
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("一键打包掌机分发包（.love / .zip + SHA-256）")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(WorkbenchPalette.ink)
                            Text("自动打包当前作品并附带所需 sdk/lua/portable 模块，自动校验完整哈希")
                                .font(.system(size: 11))
                                .foregroundColor(WorkbenchPalette.etch)
                        }
                        Spacer()
                        Button("立即打包") {
                            store.packageActiveTarget()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(WorkbenchPalette.solderGreen)
                        .disabled(store.activeTarget == nil)
                    }

                    if let pkg = store.lastPackage {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("产物：\(pkg.artifactURL.lastPathComponent)（\(pkg.byteCount) 字节）")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(WorkbenchPalette.ink)
                                Spacer()
                                Button("在访达中显示") {
                                    NSWorkspace.shared.activateFileViewerSelecting([pkg.artifactURL])
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            HStack {
                                Text("SHA-256: \(pkg.sha256)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(WorkbenchPalette.solderGreen)
                                    .lineLimit(2)
                                Spacer()
                                Button("复制 SHA-256") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(pkg.sha256, forType: .string)
                                    copiedNote = "已复制 SHA-256"
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            Divider()

                            HStack {
                                Text("UniStore PR 商店注册卡（提交 PR 合入后自动追踪更新）")
                                    .font(.system(size: 11, weight: .bold))
                                Spacer()
                                Button("复制注册 JSON") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(pkg.storeEntryJSON, forType: .string)
                                    copiedNote = "已复制 registry/packages/<id>.json"
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(WorkbenchPalette.solderGreen)
                                .controlSize(.small)
                                Button(showJSON ? "收起 JSON" : "展开查看") {
                                    showJSON.toggle()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            if showJSON {
                                Text(pkg.storeEntryJSON)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(WorkbenchPalette.ink)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                                    .background(WorkbenchPalette.paper)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }

                            if !copiedNote.isEmpty {
                                Text(copiedNote)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(WorkbenchPalette.solderGreen)
                            }
                        }
                        .padding(10)
                        .background(WorkbenchPalette.paperCard)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                .padding(12)
                .background(WorkbenchPalette.paper)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                // Edition & Store Distribution Notes
                VStack(alignment: .leading, spacing: 6) {
                    Text("双轨发行模式说明")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(WorkbenchPalette.ink)
                    Text(HarnessBuilder.isSandboxedProcess()
                        ? "当前为 Mac App Store 沙箱安全版本：仅在你主动选择的工作区目录读写；如需调用本机外部 CLI，请另行启动伴侣桥接 portable-studio-bridge。"
                        : "当前为 Direct DMG 开发版（Hardened Runtime）：可直接调度本机 Codex / Claude / Antigravity / Grok / Kimi / CodexHost、LÖVE 11.5 与 RG351P 硬件孪生。")
                        .font(.system(size: 11))
                        .foregroundColor(WorkbenchPalette.etch)
                }
                .padding(12)
                .background(WorkbenchPalette.paper)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}
