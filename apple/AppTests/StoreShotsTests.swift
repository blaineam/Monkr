import XCTest
import SwiftUI
@testable import Monkr
import MonkrKit

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Draws the real editor into PNGs for the store listing: the views are hosted in a window that is fully transparent
/// and never shown, so no UI appears and nothing of the person's own is involved (a sample screenshot is seeded).
/// Set MONKR_SNAP_DIR to write them; otherwise the test skips.
@MainActor
final class StoreShotsTests: XCTestCase {
    private func outDir() throws -> URL {
        guard let dir = ProcessInfo.processInfo.environment["MONKR_SNAP_DIR"] else { throw XCTSkip("MONKR_SNAP_DIR not set") }
        let url = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// The canvas aspect that fills the editor's canvas area on each layout, so the artboard has no empty margins.
    private func document(scene: String, canvas: CGSize? = nil, deviceScale: Double = 1.15) -> MonkrDocument {
        UserDefaults.standard.set(scene, forKey: "MonkrScreenshotScene")
        var d = MonkrDocument()
        MonkrDocument.seedScreenshotScene(&d.project)
        #if os(macOS)
        d.project.canvasSize = .init(width: 1600, height: 1000)
        d.project.sceneObjects[0].scale = 1.12
        #else
        d.project.sceneObjects[0].scale = deviceScale
        #endif
        if let canvas { d.project.canvasSize = .init(width: canvas.width, height: canvas.height) }
        return d
    }

    private func editor(scene: String, model: EditorModel, canvasSize: CGSize?) throws -> some View {
        var d = document(scene: scene)
        let project = d.project
        let image = try model.renderer.previewImage(project, longEdge: 1800)
        model.selectedObjectID = project.sceneObjects[0].id
        let binding = Binding(get: { d }, set: { d = $0 })
        return HStack(spacing: 0) {
            CanvasPreview(image: image, size: project.canvasSize, error: nil, artMissing: false, needsScreenshot: false, hasDevice: true, importing: .constant(false), showPhotoPicker: .constant(false), addDevice: {},
                          move: { _, _ in }, resize: { _ in }, gestureEnded: {})
            Divider()
            InspectorView(document: binding, model: model, commit: { _, _ in }, beginGesture: {}, endGesture: { _ in },
                          importing: .constant(false), showPhotoPicker: .constant(false), importingProject: .constant(false))
                .frame(width: 340)
        }
    }

    #if os(macOS)
    private func png<V: View>(_ view: V, size: CGSize, scale: CGFloat) async throws -> Data {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).environment(\.colorScheme, .dark))
        host.frame = CGRect(origin: .zero, size: size)
        let win = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        win.contentView = host
        win.alphaValue = 0
        win.ignoresMouseEvents = true
        win.orderFrontRegardless()
        try await Task.sleep(for: .seconds(2))
        host.layoutSubtreeIfNeeded()
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        win.orderOut(nil)
        return rep.representation(using: .png, properties: [:])!
    }

    func testMacStoreShots() async throws {
        let dir = try outDir()
        let size = CGSize(width: 1440, height: 900)   // x2 = 2880x1800, an accepted Mac App Store size
        for scene in ["hero", "tilt", "light"] {
            let model = EditorModel()
            let view = try editor(scene: scene, model: model, canvasSize: nil)
            try await png(view, size: size, scale: 2).write(to: dir.appendingPathComponent("mac-\(scene).png"))
        }
    }

    /// The 3D phone in the editor, and the export sheet with its note about the optional upgrade.
    func testMacPhone3DShots() async throws {
        let dir = try outDir()
        let view = try editor(scene: "3d", model: EditorModel(), canvasSize: nil)
        try await png(view, size: CGSize(width: 1440, height: 900), scale: 2).write(to: dir.appendingPathComponent("mac-3d.png"))
        let sheet = ExportSheet(project: document(scene: "3d").project, renderer: EditorModel().renderer)
        try await png(sheet, size: CGSize(width: 480, height: 560), scale: 2).write(to: dir.appendingPathComponent("mac-3d-export.png"))
    }
    #else
    private func png<V: View>(_ view: V, size: CGSize, scale: CGFloat, wide: Bool = false) async throws -> Data {
        let host = UIHostingController(rootView: NavigationStack { view }.environment(\.colorScheme, .dark))
        host.overrideUserInterfaceStyle = .dark
        host.view.backgroundColor = .black
        if wide { host.traitOverrides.horizontalSizeClass = .regular }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let win = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: CGRect(origin: .zero, size: size))
        win.frame = CGRect(origin: .zero, size: size)
        win.rootViewController = host
        win.alpha = 1
        win.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(7))
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = scale; fmt.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            if !host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) { host.view.layer.render(in: ctx.cgContext) }
        }
        win.isHidden = true
        return img.pngData()!
    }

    /// The editor, or for the "export" scene the export sheet itself (a sheet does not present inside an off-screen host).
    private func sceneView(_ scene: String, _ d: MonkrDocument, _ binding: Binding<MonkrDocument>) -> AnyView {
        if scene == "export" { return AnyView(ExportSheet(project: d.project, renderer: EditorModel().renderer)) }
        return AnyView(EditorView(document: binding))
    }

    func testPhoneAndPadStoreShots() async throws {
        let dir = try outDir()
        let idiom = UIDevice.current.userInterfaceIdiom
        let (size, scale, key, canvas): (CGSize, CGFloat, String, CGSize) = idiom == .pad
            ? (CGSize(width: 1032, height: 1376), 2, "ipad", CGSize(width: 1000, height: 1900))
            : (CGSize(width: 440, height: 956), 3, "iphone", CGSize(width: 1110, height: 1990))
        for scene in ["hero", "tilt", "light", "3d", "export"] {
            var d = document(scene: scene, canvas: canvas)
            let binding = Binding(get: { d }, set: { d = $0 })
            try await png(sceneView(scene, d, binding), size: size, scale: scale).write(to: dir.appendingPathComponent("\(key)-\(scene).png"))
        }
    }

    /// iPhone Duo: the two panels are rendered at their logical sizes (cover 466x678, inner 951x669 at 3x = the exact App Store
    /// pixels, 1398x2034 and 2853x2007). The inner panel is a regular-width layout, so it is hosted with that size class.
    /// Not a capture of the Duo simulator (the fold cannot be scripted); layout is driven by the size the view is given.
    func testDuoStoreShots() async throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("Duo renders run on the iPhone simulator") }
        let dir = try outDir()
        let panels: [(String, CGSize, CGSize, Bool)] = [
            ("duo-cover", CGSize(width: 466, height: 678), CGSize(width: 1000, height: 1500), false),
            ("duo-inner", CGSize(width: 951, height: 669), CGSize(width: 1300, height: 1250), true)
        ]
        for (key, size, canvas, wide) in panels {
            for scene in ["hero", "tilt", "light", "export"] {
                var d = document(scene: scene, canvas: canvas)
                let binding = Binding(get: { d }, set: { d = $0 })
                try await png(sceneView(scene, d, binding), size: size, scale: 3, wide: wide).write(to: dir.appendingPathComponent("\(key)-\(scene).png"))
            }
        }
    }
    #endif
}
