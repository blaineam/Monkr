import Foundation
import MonkrKit

// monkr-native: the command-line twin of `monkr render` (bin/monkr.mjs), using the native renderer.
//   monkr-native render <project.monkr> --out <dir> [--screenshots <files|dirs>...] [--save]
//                       [--format png|jpg] [--scale 1|2|3] [--trim|--no-trim]
//                       [--device <id>] [--color <id>] [--canvas WxH] [--art <static/devices dir>]

func fail(_ m: String) -> Never { FileHandle.standardError.write(Data("✗ \(m)\n".utf8)); exit(1) }
func log(_ m: String) { FileHandle.standardError.write(Data("\(m)\n".utf8)) }

let help = """
monkr-native render <project.monkr> --out <dir> [options]
  --screenshots <paths>  files and/or directories of PNG/JPG; one framed image per screenshot, in order
  --save                 write the project back with the new screenshots
  --format <png|jpg>     --scale <1|2|3>     --trim / --no-trim
  --device <id> --color <id> --canvas <WxH>   a default frame when the project does not exist yet
  --art <dir>            device art folder (default: ./static/devices, or $MONKR_ART)
"""

var args = Array(CommandLine.arguments.dropFirst())
let cmd = args.first
if cmd == "compare" {
    guard args.count == 3, let a = ImageDiff.load(URL(fileURLWithPath: args[1])), let b = ImageDiff.load(URL(fileURLWithPath: args[2])) else { fail("usage: monkr-native compare <a.png> <b.png>") }
    let r = ImageDiff.compare(a, b)
    print(String(format: "same-size=%@ mean|d|=%.3f over8=%.3f%% over32=%.3f%%", r.sameSize ? "yes" : "no", r.meanAbs, r.over8 * 100, r.over32 * 100))
    exit(0)
}
if cmd == nil { print(help); exit(1) }
if cmd != "render" { print(help); exit(["-h", "--help", "help"].contains(cmd!) ? 0 : 2) }
args.removeFirst()

var projectPath: String?, out: String?, shots: [String] = [], save = false
var format: StillFormat?, scale: Int?, trim: Bool?, device: String?, color: String?, canvas: String?, artPath: String?
var i = 0
while i < args.count {
    let t = args[i]
    func value() -> String { i += 1; guard i < args.count else { fail("\(t) needs a value") }; return args[i] }
    switch t {
    case "--out": out = value()
    case "--save": save = true
    case "--format": guard let f = StillFormat(rawValue: value()) else { fail("--format is png or jpg") }; format = f
    case "--scale": guard let s = Int(value()), (1...3).contains(s) else { fail("--scale is 1, 2 or 3") }; scale = s
    case "--trim": trim = true
    case "--no-trim": trim = false
    case "--device": device = value()
    case "--color": color = value()
    case "--canvas": canvas = value()
    case "--art": artPath = value()
    case "--screenshots", "--shots":
        while i + 1 < args.count, !args[i + 1].hasPrefix("--") { i += 1; shots.append(args[i]) }
    default:
        if t.hasPrefix("--") { fail("Unknown option: \(t)") }
        if projectPath == nil { projectPath = t } else { shots.append(t) }
    }
    i += 1
}
guard let out else { fail("--out <dir> is required") }

let fm = FileManager.default
func dataURL(_ path: String) throws -> String {
    let ext = (path as NSString).pathExtension.lowercased()
    guard let mime = ["png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg"][ext] else { fail("Unsupported screenshot type: \(path)") }
    return "data:\(mime);base64," + (try Data(contentsOf: URL(fileURLWithPath: path))).base64EncodedString()
}
var shotFiles: [String] = []
for s in shots {
    var isDir: ObjCBool = false
    guard fm.fileExists(atPath: s, isDirectory: &isDir) else { fail("Screenshot not found: \(s)") }
    if isDir.boolValue {
        shotFiles += try fm.contentsOfDirectory(atPath: s).filter { $0.range(of: #"\.(png|jpe?g)$"#, options: [.regularExpression, .caseInsensitive]) != nil }.sorted().map { (s as NSString).appendingPathComponent($0) }
    } else { shotFiles.append(s) }
}

var project: MonkrProject
if let projectPath, fm.fileExists(atPath: projectPath) {
    do { project = try MonkrProject(data: try Data(contentsOf: URL(fileURLWithPath: projectPath))) } catch { fail("Cannot read \(projectPath): \(error)") }
} else {
    log("• No .monkr at \(projectPath ?? "(unset)"): synthesizing a default frame")
    project = BatchRender.defaultProject(device: device, color: color, canvas: canvas)
}
guard !project.sceneObjects.isEmpty else { fail("Project has no sceneObjects") }

let dataURLs = try shotFiles.map(dataURL)
if !dataURLs.isEmpty, save, let projectPath {
    project.sceneObjects[0].screenshotUrl = dataURLs[0]
    project.sceneObjects[0].extraScreenshots = dataURLs.dropFirst().map { .init(url: $0) }
    try project.encoded().write(to: URL(fileURLWithPath: projectPath))
    log("• Saved updated .monkr → \(projectPath)")
}

let artRoot = artPath ?? ProcessInfo.processInfo.environment["MONKR_ART"] ?? "static/devices"
guard fm.fileExists(atPath: artRoot) else { fail("Device art not found at \(artRoot) (use --art or MONKR_ART)") }
let renderer = MonkrRenderer(art: DirectoryArtSource(root: URL(fileURLWithPath: artRoot)))
let started = Date()
let results = try BatchRender(renderer: renderer).render(project, screenshots: dataURLs, options: .init(format: format, scale: scale, trim: trim))
try fm.createDirectory(atPath: out, withIntermediateDirectories: true)
for r in results {
    let base = r.index < shotFiles.count ? ((shotFiles[r.index] as NSString).lastPathComponent as NSString).deletingPathExtension : "\(r.index + 1)"
    let path = (out as NSString).appendingPathComponent("\(base).\(r.format.rawValue)")
    try r.data.write(to: URL(fileURLWithPath: path))
    log("    \(path)")
}
for w in renderer.warnings.sorted() { log("  note: \(w)") }
log("✓ Wrote \(results.count) framed image(s) → \(out) in \(String(format: "%.2f", Date().timeIntervalSince(started))) s")
