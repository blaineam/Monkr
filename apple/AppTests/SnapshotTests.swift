import XCTest
import ImageIO
import SwiftUI
@testable import Monkr
import MonkrKit

/// Renders real views off-screen to PNG for visual review (no window is opened). Set MONKR_SNAP_DIR to write them.
@MainActor
final class SnapshotTests: XCTestCase {
    func write<V: View>(_ name: String, _ view: V, size: CGSize) throws {
        guard let dir = ProcessInfo.processInfo.environment["MONKR_SNAP_DIR"] else { throw XCTSkip("MONKR_SNAP_DIR not set") }
        let r = ImageRenderer(content: view.frame(width: size.width, height: size.height).background(Color(white: 0.12)).environment(\.colorScheme, .dark))
        r.scale = 2
        guard let cg = r.cgImage else { return XCTFail("no image for \(name)") }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let rep = NSBitmapImageRepresentationShim.png(cg)
        try rep.write(to: url)
    }

    func testEditorSnapshots() throws {
        let model = EditorModel()
        let doc = MonkrDocument()
        var project = doc.project
        project.sceneObjects[0].screenshotUrl = nil
        let image = try model.renderer.previewImage(project, longEdge: 900)
        try write("canvas", CanvasPreview(image: image, size: project.canvasSize, error: nil, artMissing: false, needsScreenshot: true, hasDevice: true, importing: .constant(false), showPhotoPicker: .constant(false), addDevice: {}, move: { _, _ in }, resize: { _ in }, gestureEnded: {}), size: CGSize(width: 520, height: 700))
        model.selectedObjectID = project.sceneObjects[0].id
        var d = doc
        let binding = Binding(get: { d }, set: { d = $0 })
        try write("inspector", InspectorView(document: binding, model: model, commit: { _, _ in }, beginGesture: {}, endGesture: { _ in },
                                             importing: .constant(false), showPhotoPicker: .constant(false), importingProject: .constant(false)), size: CGSize(width: 360, height: 1500))
        try write("export", ExportSheet(project: project, renderer: model.renderer), size: CGSize(width: 440, height: 520))
    }
}

enum NSBitmapImageRepresentationShim {
    static func png(_ cg: CGImage) -> Data {
        let d = NSMutableData()
        let dest = CGImageDestinationCreateWithData(d, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, cg, nil); CGImageDestinationFinalize(dest)
        return d as Data
    }
}
extension Data { func write(to url: URL) throws { try (self as NSData).write(to: url) } }
