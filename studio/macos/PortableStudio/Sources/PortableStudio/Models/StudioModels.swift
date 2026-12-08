import Foundation
import SwiftUI

// MARK: - Workbench & Handheld Theme Palettes (Matches sdk/lua/portable/theme.lua)

public extension Color {
    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}

public enum WorkbenchPalette {
    public static let windowBg     = Color(hex: "#12110E")
    public static let toolbarBg    = Color(hex: "#1C1A16")
    public static let railBg       = Color(hex: "#181612")
    public static let paper        = Color(hex: "#E7E1D4")
    public static let paperCard    = Color(hex: "#FFFCF7")
    public static let ink          = Color(hex: "#16140F")
    public static let etch         = Color(hex: "#8A8175")
    public static let stampRed     = Color(hex: "#D0121A")
    public static let solderGreen  = Color(hex: "#1E3A28")
    public static let brassGold    = Color(hex: "#C6A15B")
}

public struct HandheldTheme: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let name: String
    public let bg: String
    public let surface: String
    public let panel: String
    public let border: String
    public let primary: String
    public let accent: String
    public let text: String
    public let muted: String
    public let focus: String
    public let onPrimary: String

    public static let presets: [HandheldTheme] = [
        HandheldTheme(
            id: "midnight_neon", name: "Midnight Neon",
            bg: "#070B12", surface: "#101826", panel: "#182236", border: "#6A82AE",
            primary: "#5CFFE6", accent: "#FF4D8D", text: "#F4F7FF", muted: "#A9B7D0",
            focus: "#FFE14A", onPrimary: "#070B12"
        ),
        HandheldTheme(
            id: "dmg_olive", name: "DMG Olive",
            bg: "#C6D4A4", surface: "#B7C98A", panel: "#9BBC0F", border: "#306230",
            primary: "#0F380F", accent: "#245624", text: "#0F380F", muted: "#1A4018",
            focus: "#0F380F", onPrimary: "#C6D4A4"
        ),
        HandheldTheme(
            id: "famicom_classic", name: "Famicom Classic",
            bg: "#1A120E", surface: "#2A1B14", panel: "#3A261C", border: "#C4A484",
            primary: "#C8102E", accent: "#E6B325", text: "#FFF4E5", muted: "#D7B89A",
            focus: "#FFD56A", onPrimary: "#FFF4E5"
        ),
        HandheldTheme(
            id: "amoled_black", name: "AMOLED Black",
            bg: "#000000", surface: "#000000", panel: "#101010", border: "#6A6A6A",
            primary: "#7CFFB2", accent: "#FFD56A", text: "#F2F2F2", muted: "#A1A1A1",
            focus: "#FFFFFF", onPrimary: "#000000"
        ),
        HandheldTheme(
            id: "paper_light", name: "Paper Light",
            bg: "#F7F4EC", surface: "#E7E1D4", panel: "#FFFCF7", border: "#1C1915",
            primary: "#0E3A78", accent: "#9A3412", text: "#14120E", muted: "#3A342C",
            focus: "#0B1F4D", onPrimary: "#F7F4EC"
        )
    ]
}

// MARK: - Hardware Profiles & Input Mapping

public struct ConsoleProfile: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let width: Int
    public let height: Int
    public let aspectLabel: String
    public let shellNote: String

    public var aspectRatio: CGFloat {
        CGFloat(width) / CGFloat(max(1, height))
    }

    public static let presets: [ConsoleProfile] = [
        ConsoleProfile(id: "rg351p", name: "RG351P", width: 480, height: 320, aspectLabel: "3:2", shellNote: "RK3326 · Linux KMSDRM · 1GB RAM"),
        ConsoleProfile(id: "rg406h", name: "RG406H", width: 960, height: 720, aspectLabel: "4:3", shellNote: "T820 · Android · Hall Sticks"),
        ConsoleProfile(id: "rgcube", name: "RG Cube", width: 720, height: 720, aspectLabel: "1:1", shellNote: "T820 · Square IPS · 720x720"),
        ConsoleProfile(id: "rg556", name: "RG556", width: 1280, height: 720, aspectLabel: "16:9", shellNote: "T820 · AMOLED Widescreen")
    ]
}

public enum KeycapSet: String, CaseIterable, Identifiable, Codable, Sendable {
    case xbox, ns, ps, kbd
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .xbox: return "Xbox"
        case .ns:   return "Nintendo"
        case .ps:   return "PlayStation"
        case .kbd:  return "Keyboard"
        }
    }

    public func label(for physical: String) -> String {
        switch (self, physical) {
        case (.xbox, "south"): return "A"
        case (.xbox, "east"):  return "B"
        case (.xbox, "west"):  return "X"
        case (.xbox, "north"): return "Y"
        case (.ns, "south"):   return "B"
        case (.ns, "east"):    return "A"
        case (.ns, "west"):    return "Y"
        case (.ns, "north"):   return "X"
        case (.ps, "south"):   return "×"
        case (.ps, "east"):    return "○"
        case (.ps, "west"):    return "□"
        case (.ps, "north"):   return "△"
        case (.kbd, "south"):  return "Z"
        case (.kbd, "east"):   return "X"
        case (.kbd, "west"):   return "C"
        case (.kbd, "north"):  return "V"
        case (_, "l1"):        return self == .xbox ? "LB" : (self == .ns ? "L" : "L1")
        case (_, "r1"):        return self == .xbox ? "RB" : (self == .ns ? "R" : "R1")
        case (_, "select"):    return self == .ns ? "−" : "SEL"
        case (_, "start"):     return self == .ns ? "+" : "STA"
        default: return physical.uppercased()
        }
    }
}

public struct PortableStudioConfig: Codable, Equatable, Sendable {
    public var schemaVersion: Int = 1
    public var themeId: String = "midnight_neon"
    public var keycap: KeycapSet = .xbox
    public var psCircleConfirm: Bool = false
    public var deadzoneLeft: Double = 0.12
    public var deadzoneRight: Double = 0.12
    public var actions: [String: String] = [
        "confirm": "south",
        "cancel": "east",
        "jump": "west",
        "attack": "north",
        "menu": "select"
    ]

    public init() {}
}

// MARK: - Harnesses, Stages & Hardware Fault Simulation

public enum HarnessID: String, CaseIterable, Identifiable, Codable, Sendable {
    case codex, claude, agy, grok, kimi, codexhost

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .codex:     return "Codex"
        case .claude:    return "Claude Code"
        case .agy:       return "Antigravity"
        case .grok:      return "Grok"
        case .kimi:      return "Kimi Code"
        case .codexhost: return "CodexHost"
        }
    }
}

public enum HarnessStatus: String, Sendable {
    case ready, missing, bridgeOnly, authRequired

    public var label: String {
        switch self {
        case .ready:        return "就绪"
        case .missing:      return "未安装"
        case .bridgeOnly:   return "伴侣桥接"
        case .authRequired: return "需登录"
        }
    }
}

public struct DiscoveredHarness: Identifiable, Sendable {
    public var id: HarnessID { harness }
    public let harness: HarnessID
    public let executablePath: String?
    public let version: String
    public let status: HarnessStatus
}

public enum WorkflowStage: Int, CaseIterable, Identifiable, Sendable {
    case vibeBuild = 1
    case assetForge = 2
    case controlsThemes = 3
    case playtestSim = 4
    case packageShip = 5

    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .vibeBuild:      return "自然语言开发"
        case .assetForge:     return "资产工坊"
        case .controlsThemes: return "键位与主题"
        case .playtestSim:    return "试玩与仿真"
        case .packageShip:    return "打包与发布"
        }
    }
    public var shortLabel: String {
        switch self {
        case .vibeBuild:      return "1 对话"
        case .assetForge:     return "2 资产"
        case .controlsThemes: return "3 键位"
        case .playtestSim:    return "4 试玩"
        case .packageShip:    return "5 发布"
        }
    }
    public var sfSymbol: String {
        switch self {
        case .vibeBuild:      return "sparkles"
        case .assetForge:     return "paintpalette"
        case .controlsThemes: return "gamecontroller"
        case .playtestSim:    return "play.rectangle"
        case .packageShip:    return "shippingbox"
        }
    }
}

public struct WorkspaceTarget: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let kind: String      // "app" | "game"
    public let runtime: String   // "love" | "web" | "tic80" | "gba" | "apk"
    public let version: String
    public let relativePath: String
    public let entry: String
    public let directoryURL: URL
    public let isBuiltInSample: Bool
}

public struct VibeTurn: Identifiable, Sendable {
    public let id: UUID
    public let harness: HarnessID
    public let prompt: String
    public let timestamp: Date
    public var title: String
    public var changes: [String]
    public var affectedChips: [String]
    public var risk: String
    public var rawOutput: String
    public var isRunning: Bool
    public var succeeded: Bool?

    public init(
        id: UUID = UUID(),
        harness: HarnessID,
        prompt: String,
        title: String = "正在理解需求并修改作品...",
        changes: [String] = [],
        affectedChips: [String] = [],
        risk: String = "需试玩验证",
        rawOutput: String = "",
        isRunning: Bool = true,
        succeeded: Bool? = nil
    ) {
        self.id = id
        self.harness = harness
        self.prompt = prompt
        self.timestamp = Date()
        self.title = title
        self.changes = changes
        self.affectedChips = affectedChips
        self.risk = risk
        self.rawOutput = rawOutput
        self.isRunning = isRunning
        self.succeeded = succeeded
    }
}

public struct HardwareFaultState: Equatable, Sendable {
    public var batteryPct: Int = 85
    public var tempC: Int = 44
    public var memAvailMiB: Int = 820
    public var netMode: String = "wifi" // "wifi" | "usb-eth" | "offline"

    public init() {}
}

public struct AssetPreset: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let placeholder: String
    public let constraints: String

    public static let all: [AssetPreset] = [
        AssetPreset(id: "sprite", title: "像素精灵图", placeholder: "穿宇航服的像素猫，四帧跑步动画", constraints: "16×16 / 32×32 · 最多4色 · 透明底"),
        AssetPreset(id: "palette", title: "主题调色板", placeholder: "霓虹雨夜便利店配色", constraints: "4色或8色 · 自动对齐当前主题 bg/text"),
        AssetPreset(id: "tilemap", title: "可拼接瓦片", placeholder: "复古太空站金属地板与管道", constraints: "8×8 / 16×16 · 四边无缝拼接"),
        AssetPreset(id: "chiptune", title: "芯片背景音", placeholder: "轻快 120BPM 8-bit 标题曲", constraints: "4 声道 · ≤ 32 小节 · 纯 Lua 合成参数"),
        AssetPreset(id: "sfx", title: "纯 Lua 音效", placeholder: "收集能量币的清脆扫频音效", constraints: "< 200ms · AudioSynth:define 参数表"),
        AssetPreset(id: "icon", title: "掌机桌面图标", placeholder: "红金配色怀旧像素卡带徽章", constraints: "48×48 & 128×128 PNG · 无多余文字")
    ]
}

public struct WorkspaceAssetItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let kind: String
    public let relativePath: String
    public let bytes: Int
    public let url: URL
}
