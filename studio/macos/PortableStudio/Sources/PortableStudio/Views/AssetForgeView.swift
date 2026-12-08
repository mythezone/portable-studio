import SwiftUI

struct AssetForgeView: View {
    @ObservedObject var store: StudioStore
    @State private var selectedPreset: AssetPreset = AssetPreset.all[0]
    @State private var customSubject: String = AssetPreset.all[0].placeholder

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Asset Preset Strip with read-only pixel/audio stamps
            VStack(alignment: .leading, spacing: 8) {
                Text("掌机资源生成工坊（自动附带点阵 / 声道硬件约束戳记）")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(WorkbenchPalette.ink)

                HStack(spacing: 8) {
                    ForEach(AssetPreset.all) { preset in
                        Button {
                            selectedPreset = preset
                            customSubject = preset.placeholder
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title)
                                    .font(.system(size: 11, weight: .bold))
                                Text(preset.id.uppercased())
                                    .font(.system(size: 9, design: .monospaced))
                                    .opacity(0.75)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selectedPreset.id == preset.id ? WorkbenchPalette.solderGreen : WorkbenchPalette.paperCard)
                            .foregroundColor(selectedPreset.id == preset.id ? WorkbenchPalette.paper : WorkbenchPalette.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(WorkbenchPalette.etch.opacity(0.35), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    Text("只读硬件约束：\(selectedPreset.constraints)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(WorkbenchPalette.solderGreen)
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(WorkbenchPalette.paperCard)
                .clipShape(RoundedRectangle(cornerRadius: 4))

                HStack(spacing: 8) {
                    TextField("填写资源内容描述", text: $customSubject)
                        .textFieldStyle(.roundedBorder)

                    Button("生成资产到作品") {
                        let prompt = "为当前掌机作品生成【\(selectedPreset.title)】资源：\(customSubject)。必须严格遵守约束：\(selectedPreset.constraints)，并适配 \(store.selectedTheme.name) 主题调色板。"
                        store.sendPrompt(prompt, stageContext: "asset-\(selectedPreset.id)")
                        store.stage = .vibeBuild
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(WorkbenchPalette.solderGreen)
                    .disabled(store.isBusy)
                }
            }
            .padding(12)
            .background(WorkbenchPalette.paper)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            // Asset Gallery
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("当前作品资产清单（\(store.assetItems.count) 项）")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(WorkbenchPalette.ink)
                    Spacer()
                    Button("刷新资产") { store.refreshAssets() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }

                ScrollView {
                    if store.assetItems.isEmpty {
                        Text("当前作品暂无可展示资产，可在上方用自然语言生成精灵、调色板或音效。")
                            .font(.system(size: 12))
                            .foregroundColor(WorkbenchPalette.etch)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 10)], spacing: 10) {
                            ForEach(store.assetItems) { item in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(item.kind)
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(WorkbenchPalette.solderGreen.opacity(0.15))
                                            .foregroundColor(WorkbenchPalette.solderGreen)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                        Spacer()
                                        Text("\(item.bytes) B")
                                            .font(.system(size: 9, design: .monospaced))
                                            .foregroundColor(WorkbenchPalette.etch)
                                    }
                                    Text(item.name)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(WorkbenchPalette.ink)
                                        .lineLimit(1)
                                    Text(item.relativePath)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(WorkbenchPalette.etch)
                                        .lineLimit(1)
                                }
                                .padding(10)
                                .background(WorkbenchPalette.paperCard)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(WorkbenchPalette.etch.opacity(0.35), lineWidth: 1))
                            }
                        }
                    }
                }
            }
            .padding(12)
            .background(WorkbenchPalette.paper)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}
