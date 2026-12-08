import CryptoKit
import Foundation

public struct PackageBuildResult: Sendable {
    public let artifactURL: URL
    public let sha256: String
    public let byteCount: Int
    public let storeEntryJSON: String
}

public enum WorkspaceService {
    private struct ManifestMeta: Decodable {
        let id: String
        let name: String
        let kind: String
        let version: String
        let entry: String
        let runtime: RuntimeMeta
        struct RuntimeMeta: Decodable {
            let type: String
            let version: String
        }
    }

    public static func ensureBuiltInSampleWorkspace() -> URL {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let sampleRoot = appSupport.appendingPathComponent("PortableStudio/SampleWorkspace/PocketShift", isDirectory: true)
        let gameDir = sampleRoot.appendingPathComponent("games/pocket-shift", isDirectory: true)
        try? fm.createDirectory(at: gameDir, withIntermediateDirectories: true)

        let manifestURL = gameDir.appendingPathComponent("portable.manifest.json")
        if !fm.fileExists(atPath: manifestURL.path) {
            let manifest = """
            {
              "schemaVersion": 1,
              "id": "portable.sample.pocketshift",
              "name": "Pocket Shift (内置示例)",
              "kind": "game",
              "version": "1.0.0",
              "variant": "web",
              "platforms": ["android", "linux"],
              "runtime": { "type": "web", "version": "portable-web-1" },
              "entry": "index.html",
              "display": { "orientation": "landscape", "fit": "reflow", "aspects": ["3:2", "4:3", "1:1", "16:9"], "fps": 60 },
              "controls": { "navigation": "gamepad", "mapping": "physical-v1", "touch": "optional", "requiredCaps": [] },
              "permissions": { "grants": ["storage_local"], "origins": [] },
              "ota": { "registry": "portable-official", "channel": "beta", "saveFormat": 1 }
            }
            """
            try? manifest.write(to: manifestURL, atomically: true, encoding: .utf8)
        }

        let htmlURL = gameDir.appendingPathComponent("index.html")
        if !fm.fileExists(atPath: htmlURL.path) {
            try? builtInSampleHTML.write(to: htmlURL, atomically: true, encoding: .utf8)
        }
        return sampleRoot
    }

    public static func scanTargets(in workspaceURL: URL) -> [WorkspaceTarget] {
        let fm = FileManager.default
        var results: [WorkspaceTarget] = []

        for category in ["apps", "games"] {
            let base = workspaceURL.appendingPathComponent(category, isDirectory: true)
            guard let subdirs = try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                continue
            }
            for dir in subdirs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let manifestURL = dir.appendingPathComponent("portable.manifest.json")
                guard let data = try? Data(contentsOf: manifestURL),
                      let meta = try? JSONDecoder().decode(ManifestMeta.self, from: data) else {
                    continue
                }
                results.append(WorkspaceTarget(
                    id: meta.id,
                    name: meta.name,
                    kind: meta.kind,
                    runtime: meta.runtime.type,
                    version: meta.version,
                    relativePath: "\(category)/\(dir.lastPathComponent)",
                    entry: meta.entry,
                    directoryURL: dir,
                    isBuiltInSample: false
                ))
            }
        }

        // Also support opening a single project folder directly
        if results.isEmpty {
            let directManifest = workspaceURL.appendingPathComponent("portable.manifest.json")
            if let data = try? Data(contentsOf: directManifest),
               let meta = try? JSONDecoder().decode(ManifestMeta.self, from: data) {
                results.append(WorkspaceTarget(
                    id: meta.id,
                    name: meta.name,
                    kind: meta.kind,
                    runtime: meta.runtime.type,
                    version: meta.version,
                    relativePath: ".",
                    entry: meta.entry,
                    directoryURL: workspaceURL,
                    isBuiltInSample: false
                ))
            }
        }
        return results
    }

    public static func scanAssets(in targetDir: URL) -> [WorkspaceAssetItem] {
        let fm = FileManager.default
        let exts: [String: String] = [
            "png": "Sprite/Image", "jpg": "Image", "svg": "Vector",
            "wav": "Audio", "ogg": "Chiptune", "mp3": "Audio",
            "lua": "Lua Script", "html": "H5 Bundle", "json": "Config/Data"
        ]
        guard let enumerator = fm.enumerator(at: targetDir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        var items: [WorkspaceAssetItem] = []
        for case let fileURL as URL in enumerator {
            let ext = fileURL.pathExtension.lowercased()
            guard let kind = exts[ext] else { continue }
            let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let rel = fileURL.path.replacingOccurrences(of: targetDir.path + "/", with: "")
            items.append(WorkspaceAssetItem(
                id: rel,
                name: fileURL.lastPathComponent,
                kind: kind,
                relativePath: rel,
                bytes: size,
                url: fileURL
            ))
        }
        return items.sorted { $0.relativePath < $1.relativePath }
    }

    public static func loadConfig(from workspaceURL: URL) -> PortableStudioConfig {
        let url = workspaceURL.appendingPathComponent("portable.studio.json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(PortableStudioConfig.self, from: data) else {
            return PortableStudioConfig()
        }
        return decoded
    }

    public static func saveConfig(_ config: PortableStudioConfig, to workspaceURL: URL) throws {
        let url = workspaceURL.appendingPathComponent("portable.studio.json")
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try enc.encode(config)
        try data.write(to: url, options: .atomic)
    }

    public static func sha256Hex(for fileURL: URL) throws -> String {
        let data = try Data(contentsOf: fileURL)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func packageTarget(_ target: WorkspaceTarget, workspaceURL: URL) throws -> PackageBuildResult {
        let fm = FileManager.default
        let outDir = workspaceURL.appendingPathComponent("dist", isDirectory: true)
        try fm.createDirectory(at: outDir, withIntermediateDirectories: true)

        let slug = target.directoryURL.lastPathComponent
        let ext = (target.runtime == "love") ? "love" : "zip"
        let outURL = outDir.appendingPathComponent("\(slug)-\(target.version).\(ext)")
        if fm.fileExists(atPath: outURL.path) {
            try fm.removeItem(at: outURL)
        }

        // Stage clean copy (and include sdk/lua/portable if it's a LÖVE project using Portable SDK)
        let stageDir = fm.temporaryDirectory.appendingPathComponent("portable_pkg_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stageDir) }

        let targetFiles = try fm.contentsOfDirectory(at: target.directoryURL, includingPropertiesForKeys: nil)
        for item in targetFiles where !item.lastPathComponent.hasPrefix(".") {
            try fm.copyItem(at: item, to: stageDir.appendingPathComponent(item.lastPathComponent))
        }
        if target.runtime == "love" {
            let sdkLua = workspaceURL.appendingPathComponent("sdk/lua/portable", isDirectory: true)
            if fm.fileExists(atPath: sdkLua.path) {
                let dstSDK = stageDir.appendingPathComponent("portable", isDirectory: true)
                if !fm.fileExists(atPath: dstSDK.path) {
                    try fm.copyItem(at: sdkLua, to: dstSDK)
                }
            }
        }

        let zipProc = Process()
        zipProc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zipProc.arguments = ["-r", "-q", outURL.path, "."]
        zipProc.currentDirectoryURL = stageDir
        try zipProc.run()
        zipProc.waitUntilExit()
        guard zipProc.terminationStatus == 0 else {
            throw NSError(domain: "PortableStudio", code: Int(zipProc.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "zip packaging failed"])
        }

        let sha = try sha256Hex(for: outURL)
        let bytes = (try? outURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let entryJSON = buildRegistryEntryJSON(target: target, slug: slug, assetExt: ext)
        return PackageBuildResult(artifactURL: outURL, sha256: sha, byteCount: bytes, storeEntryJSON: entryJSON)
    }

    public static func buildRegistryEntryJSON(target: WorkspaceTarget, slug: String, assetExt: String) -> String {
        let targetMacro = (target.runtime == "love") ? "%PORTS%" : "%APPS%"
        return """
        {
          "schemaVersion": 1,
          "id": "\(target.id)",
          "title": "\(target.name)",
          "author": "portable-creator",
          "description": "Created & verified with Portable Studio.",
          "kind": "\(target.kind)",
          "runtime": "\(target.runtime)",
          "category": ["portable", "\(target.runtime)"],
          "consoles": ["RG351P", "RG406H", "RG556", "RG Cube"],
          "source": {
            "type": "git",
            "repoUrl": "https://github.com/mythezone/portable-studio.git",
            "track": "latest_release",
            "assetPattern": "*.\(assetExt)"
          },
          "install": {
            "targetDir": "\(targetMacro)",
            "entryFile": "\(slug).\(assetExt)"
          }
        }
        """
    }

    public static func findLoveBinary() -> String? {
        let candidates = ["/opt/homebrew/bin/love", "/usr/local/bin/love", "/Applications/love.app/Contents/MacOS/love"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static let builtInSampleHTML = """
    <!DOCTYPE html>
    <html lang="en">
    <head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>Pocket Shift Sample</title>
    <style>html,body{margin:0;width:100%;height:100%;background:#070B12;overflow:hidden;font-family:monospace}canvas{display:block;width:100%;height:100%}</style>
    </head><body><canvas id="c"></canvas><script>
    const c=document.getElementById('c'),x=c.getContext('2d');
    let px=0.5,py=0.72,vy=0,score=0,t=0,keys=new Set(),coins=[{x:0.25,y:0.5},{x:0.75,y:0.5}];
    window.addEventListener('keydown',e=>{keys.add(e.code);if(['Space','ArrowUp','ArrowDown','ArrowLeft','ArrowRight'].includes(e.code))e.preventDefault();});
    window.addEventListener('keyup',e=>keys.delete(e.code));
    window.studioTheme={bg:'#070B12',surface:'#101826',primary:'#5CFFE6',accent:'#FF4D8D',text:'#F4F7FF',warn:'#FFC857'};
    window.studioFault={battery:85,tempC:44,memMiB:820,net:'wifi'};
    function fit(){c.width=Math.max(320,innerWidth);c.height=Math.max(240,innerHeight);}
    addEventListener('resize',fit);fit();
    function loop(){
      t+=0.016;
      const th=window.studioTheme, fl=window.studioFault;
      if(keys.has('ArrowLeft')||keys.has('KeyA'))px=Math.max(0.08,px-0.012);
      if(keys.has('ArrowRight')||keys.has('KeyD'))px=Math.min(0.92,px+0.012);
      if((keys.has('Space')||keys.has('KeyZ')||keys.has('ArrowUp'))&&py>=0.72)vy=-0.032;
      py+=vy;vy+=0.0018;if(py>0.72){py=0.72;vy=0;}
      for(const k of coins){if(Math.hypot(px-k.x,py-k.y)<0.07){score+=10;k.x=0.15+Math.random()*0.7;k.y=0.35+Math.random()*0.3;}}
      const W=c.width,H=c.height,pad=Math.ceil(Math.min(W,H)*0.05);
      x.fillStyle=th.bg;x.fillRect(0,0,W,H);
      x.fillStyle=th.surface;x.fillRect(pad,pad,W-pad*2,H-pad*2);
      x.strokeStyle=th.primary;x.lineWidth=2;x.strokeRect(pad,pad,W-pad*2,H-pad*2);
      x.fillStyle=th.text;x.font='bold 14px monospace';
      x.fillText('POCKET SHIFT SAMPLE · SCORE '+score,pad+10,pad+22);
      x.fillStyle=fl.battery<=15?'#FF8A96':th.primary;
      x.fillText('BAT '+fl.battery+'% · '+fl.tempC+'C · '+fl.memMiB+'MB · '+fl.net.toUpperCase(),pad+10,H-pad-10);
      for(const k of coins){x.fillStyle=th.warn;x.beginPath();x.arc(k.x*W,k.y*H,8,0,6.28);x.fill();}
      x.fillStyle=th.accent;x.fillRect(px*W-12,py*H-12,24,24);
      requestAnimationFrame(loop);
    }
    loop();
    </script></body></html>
    """
}
