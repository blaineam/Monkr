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

    private func document(scene: String) -> MonkrDocument {
        UserDefaults.standard.set(scene, forKey: "MonkrScreenshotScene")
        var d = MonkrDocument()
        MonkrDocument.seedScreenshotScene(&d.project)
        #if os(macOS)
        d.project.canvasSize = .init(width: 1600, height: 1000)
        d.project.sceneObjects[0].scale = 1.12
        #else
        d.project.sceneObjects[0].scale = 2.0
        #endif
        return d
    }

    private func editor(scene: String, model: EditorModel, canvasSize: CGSize?) throws -> some View {
        var d = document(scene: scene)
        let project = d.project
        let image = try model.renderer.previewImage(project, longEdge: 1800)
        model.selectedObjectID = project.sceneObjects[0].id
        let binding = Binding(get: { d }, set: { d = $0 })
        return HStack(spacing: 0) {
            CanvasPreview(image: image, size: project.canvasSize, error: nil, artMissing: false, needsScreenshot: false,
                          chooseScreenshot: {}, move: { _, _ in }, resize: { _ in }, gestureEnded: {})
            Divider()
            InspectorView(document: binding, model: model, commit: { _, _ in }, beginGesture: {}, endGesture: { _ in },
                          importing: .constant(false), photoItem: .constant(nil))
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
    #else
    private func png<V: View>(_ view: V, size: CGSize, scale: CGFloat) async throws -> Data {
        let host = UIHostingController(rootView: NavigationStack { view }.environment(\.colorScheme, .dark))
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let win = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: CGRect(origin: .zero, size: size))
        win.frame = CGRect(origin: .zero, size: size)
        win.rootViewController = host
        win.alpha = 1
        win.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(3))
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = scale; fmt.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            if !host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) { host.view.layer.render(in: ctx.cgContext) }
        }
        win.isHidden = true
        return img.pngData()!
    }

    func testPhoneAndPadStoreShots() async throws {
        let dir = try outDir()
        let idiom = UIDevice.current.userInterfaceIdiom
        let (size, scale, key): (CGSize, CGFloat, String) = idiom == .pad ? (CGSize(width: 1032, height: 1376), 2, "ipad") : (CGSize(width: 440, height: 956), 3, "iphone")
        for scene in ["hero", "tilt", "light"] {
            var d = document(scene: scene)
            let binding = Binding(get: { d }, set: { d = $0 })
            let view = EditorView(document: binding)
            try await png(view, size: size, scale: scale).write(to: dir.appendingPathComponent("\(key)-\(scene).png"))
        }
    }
    #endif
}
