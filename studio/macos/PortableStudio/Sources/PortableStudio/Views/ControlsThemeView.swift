import SwiftUI

struct ControlsThemeView: View {
    @ObservedObject var store: StudioStore
    private let actions = ["confirm", "cancel", "jump", "attack", "menu"]
    private let physicalChoices = ["south", "east", "west", "north", "l1", "r1", "select", "start"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Five WCAG Handheld Themes
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("五套高对比度掌机主题（点击即实时预览，写回项目后同步至真机）")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(WorkbenchPalette.ink)
                        Spacer()
                        Button("写回项目") { store.saveStudioConfigToWorkspace() }
                            .buttonStyle(.borderedProminent)
                            .tint(WorkbenchPalette.solderGreen)
                            .controlSize(.small)
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 8)], spacing: 8) {
                        ForEach(HandheldTheme.presets) { theme in
                            let isSelected = (store.selectedTheme.id == theme.id)
                            Button {
                                store.applyTheme(theme)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 4) {
                                        Circle().fill(Color(hex: theme.bg)).frame(width: 14, height: 14)
                                            .overlay(Circle().stroke(Color(hex: theme.border), lineWidth: 1))
                                        Circle().fill(Color(hex: theme.primary)).frame(width: 14, height: 14)
                                        Circle().fill(Color(hex: theme.accent)).frame(width: 14, height: 14)
                                        Circle().fill(Color(hex: theme.focus)).frame(width: 14, height: 14)
                                        Spacer()
                                        if isSelected {
                                            Text("当前")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundColor(WorkbenchPalette.solderGreen)
                                        }
                                    }
                                    Text(theme.name)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(WorkbenchPalette.ink)
                                    Text(theme.id)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(WorkbenchPalette.etch)
                                }
                                .padding(10)
                                .background(WorkbenchPalette.paperCard)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isSelected ? WorkbenchPalette.solderGreen : WorkbenchPalette.etch.opacity(0.35), lineWidth: isSelected ? 2.5 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(12)
                .background(WorkbenchPalette.paper)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                // Keycap Set & Physical -> Logical Remapper
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("三层操作映射与键帽风格（位置层 → 逻辑动作 → 键帽图例）")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(WorkbenchPalette.ink)
                        Spacer()
                        Picker("键帽", selection: $store.studioConfig.keycap) {
                            ForEach(KeycapSet.allCases) { ks in
                                Text(ks.displayName).tag(ks)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 280)
                    }

                    ForEach(actions, id: \.self) { act in
                        let currentPhys = store.studioConfig.actions[act] ?? "south"
                        HStack {
                            Text(act.uppercased())
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .frame(width: 90, alignment: .leading)
                            Text("当前键帽：[\(store.studioConfig.keycap.label(for: currentPhys))]")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(WorkbenchPalette.solderGreen)
                                .frame(width: 140, alignment: .leading)
                            Spacer()
                            Picker("物理位置", selection: Binding(
                                get: { store.studioConfig.actions[act] ?? "south" },
                                set: { store.studioConfig.actions[act] = $0 }
                            )) {
                                ForEach(physicalChoices, id: \.self) { p in
                                    Text("\(p) (\(store.studioConfig.keycap.label(for: p)))").tag(p)
                                }
                            }
                            .frame(width: 180)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(WorkbenchPalette.paperCard)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                    }

                    HStack(spacing: 20) {
                        VStack(alignment: .leading) {
                            Text(String(format: "左摇杆死区：%.2f", store.studioConfig.deadzoneLeft))
                                .font(.system(size: 11, design: .monospaced))
                            Slider(value: $store.studioConfig.deadzoneLeft, in: 0.0...0.45, step: 0.01)
                        }
                        VStack(alignment: .leading) {
                            Text(String(format: "右摇杆死区：%.2f", store.studioConfig.deadzoneRight))
                                .font(.system(size: 11, design: .monospaced))
                            Slider(value: $store.studioConfig.deadzoneRight, in: 0.0...0.45, step: 0.01)
                        }
                    }
                    .padding(8)
                    .background(WorkbenchPalette.paperCard)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .padding(12)
                .background(WorkbenchPalette.paper)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}
