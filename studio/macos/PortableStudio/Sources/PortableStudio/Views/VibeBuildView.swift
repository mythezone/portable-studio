import SwiftUI

struct VibeBuildView: View {
    @ObservedObject var store: StudioStore
    @State private var promptInput: String = ""
    @State private var expandedRawTurns: Set<UUID> = []

    private let quickChips = [
        "把主菜单改成极简复古卡片并支持主题实时切换",
        "为玩家加入二段跳与 120ms 跳跃输入缓冲和震屏效果",
        "适配 RG351P 480×320 3:2 屏幕并加上 5% 安全区边距",
        "生成一套纯 Lua 程序化复古金币和受伤音效"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 6 Harness CLI Slots Bar
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("本机 AI Harness CLI 引擎槽位")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(WorkbenchPalette.ink)
                    Spacer()
                    if store.bridgeConnected {
                        Text("● 伴侣桥 127.0.0.1:18420 已连接")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(WorkbenchPalette.solderGreen)
                    }
                    Button("重新探测") { store.refreshHarnesses() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }

                HStack(spacing: 8) {
                    ForEach(store.harnesses) { item in
                        Button {
                            store.selectedHarness = item.harness
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(item.status == .ready ? Color.green : (item.status == .bridgeOnly ? WorkbenchPalette.brassGold : Color.gray))
                                    .frame(width: 7, height: 7)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.harness.displayName)
                                        .font(.system(size: 11, weight: .bold))
                                    Text(item.status.label)
                                        .font(.system(size: 9, design: .monospaced))
                                        .opacity(0.75)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(store.selectedHarness == item.harness ? WorkbenchPalette.solderGreen : WorkbenchPalette.paperCard)
                            .foregroundColor(store.selectedHarness == item.harness ? WorkbenchPalette.paper : WorkbenchPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(store.selectedHarness == item.harness ? WorkbenchPalette.brassGold : WorkbenchPalette.etch.opacity(0.4), lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(12)
            .background(WorkbenchPalette.paper)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            // Natural language composer (Zero code editor!)
            VStack(alignment: .leading, spacing: 8) {
                Text("用自然语言描述你想修改的画面、手感或玩法（无需手动改代码）")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(WorkbenchPalette.ink)

                HStack(spacing: 8) {
                    TextField("例如：把跳跃高度调高一点，换成夜间霓虹主题，并在顶栏显示电量", text: $promptInput)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { submitPrompt() }

                    if store.isBusy {
                        Button("停止") { store.cancelActiveJob() }
                            .buttonStyle(.borderedProminent)
                            .tint(WorkbenchPalette.stampRed)
                    } else {
                        Button("生成修改") { submitPrompt() }
                            .buttonStyle(.borderedProminent)
                            .tint(WorkbenchPalette.solderGreen)
                            .disabled(promptInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(quickChips, id: \.self) { chip in
                            Button(chip) {
                                promptInput = chip
                            }
                            .font(.system(size: 11))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(WorkbenchPalette.paperCard)
                            .foregroundColor(WorkbenchPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(WorkbenchPalette.etch.opacity(0.4), lineWidth: 1))
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(12)
            .background(WorkbenchPalette.paper)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            // Non-IDE human-readable Change Summary Cards
            ScrollView {
                if store.turns.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("工作台已就绪 — 无文件树、无代码噪音")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(WorkbenchPalette.ink)
                        Text("1. 顶部选择当前打开的作品与目标掌机尺寸（如 RG351P 480×320）。\n2. 挑一个本机已就绪的 CLI 引擎，在上方直接描述需求。\n3. 修改结果将以摘要卡形式出现，随后即可在右侧试玩或一键打包。")
                            .font(.system(size: 12))
                            .foregroundColor(WorkbenchPalette.etch)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(WorkbenchPalette.paperCard)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    VStack(spacing: 10) {
                        ForEach(store.turns) { turn in
                            VibeSummaryCard(
                                turn: turn,
                                showRaw: expandedRawTurns.contains(turn.id),
                                onToggleRaw: {
                                    if expandedRawTurns.contains(turn.id) {
                                        expandedRawTurns.remove(turn.id)
                                    } else {
                                        expandedRawTurns.insert(turn.id)
                                    }
                                },
                                onPlaytest: { store.stage = .playtestSim }
                            )
                        }
                    }
                }
            }
        }
    }

    private func submitPrompt() {
        let text = promptInput
        promptInput = ""
        store.sendPrompt(text, stageContext: "vibe-build")
    }
}

private struct VibeSummaryCard: View {
    let turn: VibeTurn
    let showRaw: Bool
    let onToggleRaw: () -> Void
    let onPlaytest: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(turn.title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(WorkbenchPalette.ink)
                Spacer()
                Text(turn.harness.displayName)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(WorkbenchPalette.paper)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }

            Text("需求：「\(turn.prompt)」")
                .font(.system(size: 12))
                .foregroundColor(WorkbenchPalette.etch)

            HStack(spacing: 6) {
                ForEach(turn.affectedChips, id: \.self) { chip in
                    Text(chip)
                        .font(.system(size: 10, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(WorkbenchPalette.solderGreen.opacity(0.14))
                        .foregroundColor(WorkbenchPalette.solderGreen)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }

            if !turn.changes.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(turn.changes, id: \.self) { line in
                        Text("• \(line)")
                            .font(.system(size: 11))
                            .foregroundColor(WorkbenchPalette.ink)
                    }
                }
            }

            HStack {
                Button("去试玩验证") { onPlaytest() }
                    .buttonStyle(.borderedProminent)
                    .tint(WorkbenchPalette.solderGreen)
                    .controlSize(.small)
                Button(showRaw ? "收起记录" : "查看执行记录") { onToggleRaw() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Spacer()
                if turn.isRunning {
                    ProgressView().controlSize(.small)
                }
            }

            if showRaw && !turn.rawOutput.isEmpty {
                ScrollView {
                    Text(turn.rawOutput)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(WorkbenchPalette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120)
                .padding(8)
                .background(WorkbenchPalette.paper)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(12)
        .background(WorkbenchPalette.paperCard)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(WorkbenchPalette.ink.opacity(0.25), lineWidth: 1))
    }
}
