import SwiftUI

struct PlaytestSimView: View {
    @ObservedObject var store: StudioStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Viewport & Launcher Bar
                VStack(alignment: .leading, spacing: 8) {
                    Text("掌机实机比例与运行环境切换")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(WorkbenchPalette.ink)

                    HStack(spacing: 8) {
                        ForEach(ConsoleProfile.presets) { prof in
                            Button {
                                store.selectedProfile = prof
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(prof.name) (\(prof.aspectLabel))")
                                        .font(.system(size: 11, weight: .bold))
                                    Text("\(prof.width)×\(prof.height)")
                                        .font(.system(size: 10, design: .monospaced))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(store.selectedProfile.id == prof.id ? WorkbenchPalette.solderGreen : WorkbenchPalette.paperCard)
                                .foregroundColor(store.selectedProfile.id == prof.id ? WorkbenchPalette.paper : WorkbenchPalette.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 10) {
                        Toggle("显示 5% 安全区边框", isOn: $store.showSafeZoneOverlay)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 12))

                        Spacer()

                        if store.activeTarget?.runtime == "love" {
                            Button("在 LÖVE 11.5 / 硬件孪生中启动试玩") {
                                store.launchLovePlaytest()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(WorkbenchPalette.solderGreen)
                        }
                    }
                }
                .padding(12)
                .background(WorkbenchPalette.paper)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                // Hardware Fault Injection Panel (wired to simulator/simctl.py!)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("RG351P 硬件故障注入面板（实时作用于预览与 LÖVE 仿真探针）")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(WorkbenchPalette.ink)
                        Spacer()
                        Button("重置健康默认值") {
                            store.faultState = HardwareFaultState()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    HStack(spacing: 16) {
                        VStack(alignment: .leading) {
                            Text("电量：\(store.faultState.batteryPct)%")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(store.faultState.batteryPct <= 15 ? WorkbenchPalette.stampRed : WorkbenchPalette.ink)
                            Slider(
                                value: Binding(
                                    get: { Double(store.faultState.batteryPct) },
                                    set: { store.faultState.batteryPct = Int($0) }
                                ),
                                in: 0...100, step: 1
                            )
                        }
                        VStack(alignment: .leading) {
                            Text("CPU 温度：\(store.faultState.tempC)°C")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(store.faultState.tempC >= 75 ? WorkbenchPalette.stampRed : WorkbenchPalette.ink)
                            Slider(
                                value: Binding(
                                    get: { Double(store.faultState.tempC) },
                                    set: { store.faultState.tempC = Int($0) }
                                ),
                                in: 35...95, step: 1
                            )
                        }
                    }
                    .padding(10)
                    .background(WorkbenchPalette.paperCard)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    HStack(spacing: 16) {
                        VStack(alignment: .leading) {
                            Text("1 GB 剩余可用内存：\(store.faultState.memAvailMiB) MiB")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(store.faultState.memAvailMiB < 96 ? WorkbenchPalette.stampRed : WorkbenchPalette.ink)
                            Slider(
                                value: Binding(
                                    get: { Double(store.faultState.memAvailMiB) },
                                    set: { store.faultState.memAvailMiB = Int($0) }
                                ),
                                in: 32...992, step: 16
                            )
                        }

                        VStack(alignment: .leading) {
                            Text("网络链路模拟")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                            Picker("链路", selection: $store.faultState.netMode) {
                                Text("Wi-Fi (RTL8188)").tag("wifi")
                                Text("USB 有线网").tag("usb-eth")
                                Text("完全断网").tag("offline")
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                    .padding(10)
                    .background(WorkbenchPalette.paperCard)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    HStack {
                        Button("运行 4 场景 RG351P 硬件回归矩阵") {
                            store.runFourScenarioSimMatrix()
                        }
                        .buttonStyle(.bordered)
                        Spacer()
                    }

                    if !store.matrixReport.isEmpty {
                        Text(store.matrixReport)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(WorkbenchPalette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(WorkbenchPalette.paperCard)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                }
                .padding(12)
                .background(WorkbenchPalette.paper)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}
