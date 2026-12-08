import SwiftUI

public struct StudioRootView: View {
    @ObservedObject public var store: StudioStore

    public init(store: StudioStore) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Top Workbench Toolbar
            topToolbar

            Divider().background(WorkbenchPalette.etch.opacity(0.35))

            // Main 3-Pane Body (Left 5-Stage Rail | Center Workspace Stage | Right Handheld Preview)
            HStack(spacing: 0) {
                leftRail
                Divider().background(WorkbenchPalette.etch.opacity(0.35))

                centerStage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(14)
                    .background(WorkbenchPalette.windowBg)

                if store.previewShowDrawer {
                    Divider().background(WorkbenchPalette.etch.opacity(0.35))
                    HandheldBezelView(store: store)
                        .frame(width: 340)
                        .padding(14)
                        .background(WorkbenchPalette.railBg)
                }
            }

            Divider().background(WorkbenchPalette.etch.opacity(0.35))
            bottomBar
        }
        .background(WorkbenchPalette.windowBg)
        .frame(minWidth: 1080, minHeight: 700)
    }

    private var topToolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(WorkbenchPalette.solderGreen)
                    .frame(width: 24, height: 24)
                    .overlay(
                        Image(systemName: "gamecontroller.fill")
                            .font(.system(size: 12))
                            .foregroundColor(WorkbenchPalette.paper)
                    )
                VStack(alignment: .leading, spacing: 0) {
                    Text("PORTABLE STUDIO")
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .foregroundColor(WorkbenchPalette.paper)
                    Text("自然语言掌机工作台 · 无代码编辑")
                        .font(.system(size: 9))
                        .foregroundColor(WorkbenchPalette.etch)
                }
            }

            Spacer()

            Button("打开目录…") { store.openFolderPanel() }
                .buttonStyle(.borderedProminent)
                .tint(WorkbenchPalette.solderGreen)
                .controlSize(.small)

            Button("内置示例") { store.openBuiltInSample() }
                .buttonStyle(.bordered)
                .controlSize(.small)

            if !store.targets.isEmpty {
                Picker("作品", selection: Binding(
                    get: { store.activeTarget?.id ?? "" },
                    set: { id in
                        if let t = store.targets.first(where: { $0.id == id }) {
                            store.selectTarget(t)
                        }
                    }
                )) {
                    ForEach(store.targets) { t in
                        Text("\(t.name) [\(t.runtime)]").tag(t.id)
                    }
                }
                .frame(maxWidth: 230)
            }

            Picker("机型", selection: $store.selectedProfile) {
                ForEach(ConsoleProfile.presets) { prof in
                    Text("\(prof.name) \(prof.aspectLabel)").tag(prof)
                }
            }
            .frame(maxWidth: 145)

            Button {
                store.previewShowDrawer.toggle()
            } label: {
                Image(systemName: store.previewShowDrawer ? "sidebar.right" : "sidebar.left")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("显示/隐藏右侧实机框")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(WorkbenchPalette.toolbarBg)
    }

    private var leftRail: some View {
        VStack(spacing: 8) {
            ForEach(WorkflowStage.allCases) { s in
                let isCurrent = (store.stage == s)
                Button {
                    store.stage = s
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: s.sfSymbol)
                            .font(.system(size: 16, weight: .semibold))
                        Text(s.shortLabel)
                            .font(.system(size: 10, weight: .bold))
                    }
                    .frame(width: 82, height: 58)
                    .background(isCurrent ? WorkbenchPalette.solderGreen : WorkbenchPalette.toolbarBg)
                    .foregroundColor(isCurrent ? WorkbenchPalette.paper : WorkbenchPalette.etch)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(isCurrent ? WorkbenchPalette.brassGold : Color.clear, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(s.rawValue)")), modifiers: .command)
            }
            Spacer()
        }
        .padding(10)
        .frame(width: 102)
        .background(WorkbenchPalette.railBg)
    }

    @ViewBuilder
    private var centerStage: some View {
        if store.workspaceURL == nil {
            emptyDropZone
        } else {
            switch store.stage {
            case .vibeBuild:      VibeBuildView(store: store)
            case .assetForge:     AssetForgeView(store: store)
            case .controlsThemes: ControlsThemeView(store: store)
            case .playtestSim:    PlaytestSimView(store: store)
            case .packageShip:    PackageShipView(store: store)
            }
        }
    }

    private var emptyDropZone: some View {
        VStack(spacing: 16) {
            Image(systemName: "arcade.stick.console.fill")
                .font(.system(size: 44))
                .foregroundColor(WorkbenchPalette.brassGold)
            Text("把作品或仓库文件夹打开到这里")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(WorkbenchPalette.ink)
            Text("不需要看源码、不需要写配置。画面、资源、键位映射、硬件仿真和商店打包全都在左侧五步里完成。")
                .font(.system(size: 13))
                .foregroundColor(WorkbenchPalette.etch)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            HStack(spacing: 12) {
                Button("选择本地工作区目录…") { store.openFolderPanel() }
                    .buttonStyle(.borderedProminent)
                    .tint(WorkbenchPalette.solderGreen)
                Button("体验内置示例 Pocket Shift") { store.openBuiltInSample() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WorkbenchPalette.paper)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var bottomBar: some View {
        HStack {
            Text(store.statusMessage)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(WorkbenchPalette.paper)
                .lineLimit(1)
            Spacer()
            if let pkg = store.lastPackage {
                Text("SHA256: \(pkg.sha256.prefix(12))")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(WorkbenchPalette.brassGold)
            }
            Text("Theme: \(store.selectedTheme.name)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(WorkbenchPalette.etch)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(WorkbenchPalette.toolbarBg)
    }
}
