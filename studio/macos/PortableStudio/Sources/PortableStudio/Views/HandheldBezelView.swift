import SwiftUI
import WebKit

struct H5WebPreviewView: NSViewRepresentable {
    let htmlURL: URL?
    let theme: HandheldTheme
    let faultState: HardwareFaultState
    let reloadToken: UUID

    func makeNSView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.setValue(false, forKey: "drawsBackground")
        return wv
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if let htmlURL, FileManager.default.fileExists(atPath: htmlURL.path) {
            if context.coordinator.lastLoaded != htmlURL || context.coordinator.lastToken != reloadToken {
                context.coordinator.lastLoaded = htmlURL
                context.coordinator.lastToken = reloadToken
                webView.loadFileURL(htmlURL, allowingReadAccessTo: htmlURL.deletingLastPathComponent())
            }
        }
        let js = """
        window.studioTheme={bg:'\(theme.bg)',surface:'\(theme.surface)',primary:'\(theme.primary)',accent:'\(theme.accent)',text:'\(theme.text)',warn:'#FFC857'};
        window.studioFault={battery:\(faultState.batteryPct),tempC:\(faultState.tempC),memMiB:\(faultState.memAvailMiB),net:'\(faultState.netMode)'};
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator {
        var lastLoaded: URL?
        var lastToken: UUID?
    }
}

struct HandheldBezelView: View {
    @ObservedObject var store: StudioStore
    @State private var reloadToken = UUID()

    private var activeHTMLURL: URL? {
        guard let target = store.activeTarget, target.runtime == "web" else { return nil }
        let url = target.directoryURL.appendingPathComponent(target.entry)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    var body: some View {
        let theme = store.selectedTheme
        let profile = store.selectedProfile
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("掌机实机框预览")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(WorkbenchPalette.paper)
                Spacer()
                Text("\(profile.name) · \(profile.width)×\(profile.height) · \(profile.aspectLabel)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(WorkbenchPalette.brassGold)
            }

            // Anodized handheld shell bezel
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(hex: theme.bg))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color(hex: theme.border), lineWidth: 2)
                        )

                    if let htmlURL = activeHTMLURL {
                        H5WebPreviewView(
                            htmlURL: htmlURL,
                            theme: theme,
                            faultState: store.faultState,
                            reloadToken: reloadToken
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        SimulatedConsoleScreen(
                            theme: theme,
                            profile: profile,
                            target: store.activeTarget,
                            config: store.studioConfig,
                            fault: store.faultState
                        )
                    }

                    if store.showSafeZoneOverlay {
                        GeometryReader { geo in
                            let pad = ceil(min(geo.size.width, geo.size.height) * 0.05)
                            Rectangle()
                                .strokeBorder(Color.green.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .padding(pad)
                        }
                    }
                }
                .aspectRatio(profile.aspectRatio, contentMode: .fit)
                .frame(maxWidth: .infinity)

                HStack {
                    Text("SELECT + START (800ms) = 系统菜单")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(WorkbenchPalette.etch)
                    Spacer()
                    if activeHTMLURL != nil {
                        Button("刷新") { reloadToken = UUID() }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                }
            }
            .padding(12)
            .background(Color(hex: "#1E1C18"))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(WorkbenchPalette.etch.opacity(0.45), lineWidth: 1.5))
        }
    }
}

struct SimulatedConsoleScreen: View {
    let theme: HandheldTheme
    let profile: ConsoleProfile
    let target: WorkspaceTarget?
    let config: PortableStudioConfig
    let fault: HardwareFaultState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(target?.name ?? "PORTABLE OS")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(hex: theme.primary))
                    .lineLimit(1)
                Spacer()
                Text("BAT \(fault.batteryPct)%")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(fault.batteryPct <= 15 ? WorkbenchPalette.stampRed : Color(hex: theme.text))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color(hex: theme.surface))
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color(hex: theme.focus))
                        .frame(width: 4, height: 14)
                    Text("▶ 启动 \(target?.runtime.uppercased() ?? "LOVE") 试玩")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: theme.text))
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: theme.focus), lineWidth: 1.5))

                Text("主题：\(theme.name) · \(config.keycap.displayName)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(Color(hex: theme.muted))
                    .padding(.horizontal, 6)

                Text("工况：\(fault.tempC)°C · 可用 \(fault.memAvailMiB) MiB · \(fault.netMode.uppercased())")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(fault.memAvailMiB < 96 ? WorkbenchPalette.stampRed : Color(hex: theme.muted))
                    .padding(.horizontal, 6)
            }

            Spacer(minLength: 0)

            HStack {
                Text("[\(config.keycap.label(for: config.actions["confirm"] ?? "south"))] 确认")
                Spacer()
                Text("[\(config.keycap.label(for: config.actions["cancel"] ?? "east"))] 返回")
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundColor(Color(hex: theme.onPrimary))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(hex: theme.primary))
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .padding(12)
    }
}
