import SwiftUI
import UniformTypeIdentifiers
import MonkrKit

/// A `.monkr` file as a SwiftUI document. The format is the web editor's, so files open in both.
struct MonkrDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.monkrProject, .json]
    static let writableContentTypes: [UTType] = [.monkrProject]

    var project: MonkrProject

    init() {
        var p = BatchRender.defaultProject(device: "iphone-17-pro-max", color: "cosmic-orange", canvas: "1320x2868")
        p.sceneObjects[0].shadow = .init(enabled: true, color: "rgba(0, 0, 0, 0.4)", blur: 60, offsetY: 24)
        #if DEBUG
        // Store screenshots only (compiled out of release builds): `-MonkrScreenshotMode YES` seeds a sample screenshot
        // so nothing of the person's own is ever in a capture; `-MonkrScreenshotScene hero|tilt|3d|export` picks the look.
        if UserDefaults.standard.bool(forKey: "MonkrScreenshotMode") { Self.seedScreenshotScene(&p) }
        #endif
        project = p
    }

    #if DEBUG
    static func seedScreenshotScene(_ p: inout MonkrProject) {
        if let url = Bundle.main.url(forResource: "DemoScreen", withExtension: "jpg"), let data = try? Data(contentsOf: url) {
            p.sceneObjects[0].screenshotUrl = ScreenshotLoader.dataURL(from: data)
        }
        if UserDefaults.standard.string(forKey: "MonkrScreenshotScene") == "light" {
            p.background.gradientCss = "linear-gradient(160deg, #fdf2f8 0%, #e0e7ff 100%)"
            p.background.gradientName = "Soft Sky"
            p.sceneObjects[0].tiltY = 12
        }
        if UserDefaults.standard.string(forKey: "MonkrScreenshotScene") == "3d" {
            p.sceneObjects[0].deviceId = "iphone-18-pro"; p.sceneObjects[0].deviceColorId = "burgundy"
            p.sceneObjects[0].model3d = .init(); p.sceneObjects[0].tiltX = 8; p.sceneObjects[0].tiltY = -34
            p.background.gradientCss = "linear-gradient(160deg, #f5e9ee 0%, #d9c3d8 100%)"
            p.background.gradientName = "Custom"
        }
        if UserDefaults.standard.string(forKey: "MonkrScreenshotScene") == "tilt" {
            p.sceneObjects[0].tiltX = 14; p.sceneObjects[0].tiltY = -22; p.sceneObjects[0].rotation = -4
            p.background.gradientCss = "linear-gradient(145deg, #0f766e 0%, #1d4ed8 55%, #312e81 100%)"
            p.background.gradientName = "Deep Sea"
        }
    }
    #endif

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        do { project = try MonkrProject(data: data) } catch { throw CocoaError(.fileReadCorruptFile) }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try project.encoded())
    }
}

/// A rendered file handed to `fileExporter`; wraps a file on disk so large videos are not loaded into memory.
struct ExportFile: FileDocument {
    static let readableContentTypes: [UTType] = [.png, .jpeg, .mpeg4Movie, .quickTimeMovie]
    var url: URL
    init(url: URL) { self.url = url }
    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { try FileWrapper(url: url) }
}
