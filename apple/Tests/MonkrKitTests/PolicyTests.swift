import Testing
import Foundation
@testable import MonkrKit

@Suite("Free / paid policy and presets")
struct PolicyTests {
    let phone = MonkrProject.CanvasSize(width: 1080, height: 1920)

    func settings(_ edit: (inout VideoExporter.Settings) -> Void = { _ in }) -> VideoExporter.Settings {
        var s = VideoExporter.Settings(); s.steps = [.init(preset: "float", start: 0, end: 3000)]; edit(&s); return s
    }

    @Test func the1080pH264ClipWithOnePresetIsFree() {
        #expect(ExportPolicy.required(for: settings(), canvas: phone).isEmpty)
    }

    @Test func stillsAreFreeUpTo2xAndTheLongEdgeCap() {
        let small = MonkrProject.CanvasSize(width: 1920, height: 1080)
        #expect(ExportPolicy.required(forStillScale: 1, canvas: phone).isEmpty)
        #expect(ExportPolicy.required(forStillScale: 2, canvas: small).isEmpty)          // 3840 px
        #expect(ExportPolicy.required(forStillScale: 3, canvas: small) == [.highResStills])
        let appStorePhone = MonkrProject.CanvasSize(width: 1320, height: 2868)
        #expect(ExportPolicy.required(forStillScale: 1, canvas: appStorePhone).isEmpty)     // the exact App Store size is free
        #expect(ExportPolicy.required(forStillScale: 2, canvas: appStorePhone) == [.highResStills]) // 5736 px
    }

    @Test func eachExtraNeedsItsOwnFeature() {
        #expect(ExportPolicy.required(for: settings { $0.scale = 2 }, canvas: phone) == [.video4K])
        #expect(ExportPolicy.required(for: settings { $0.fps = 60 }, canvas: phone) == [.video60fps])
        #expect(ExportPolicy.required(for: settings { $0.codec = .hevc }, canvas: phone) == [.hevcVideo])
        #expect(ExportPolicy.required(for: settings { $0.codec = .hevcAlpha }, canvas: phone) == [.alphaVideo])
        #expect(ExportPolicy.required(for: settings { $0.codec = .proRes4444 }, canvas: phone) == [.alphaVideo])
        #expect(ExportPolicy.required(for: settings { $0.steps += [.init(preset: "rise", start: 0, end: 1000)] }, canvas: phone) == [.sequences])
    }

    @Test func anyCanvasHasAFreeFitToHD() {
        for canvas in [MonkrProject.CanvasSize(width: 1284, height: 2778), .init(width: 2880, height: 1800), .init(width: 400, height: 600), .init(width: 1920, height: 1080)] {
            let fit = ExportPolicy.fitScale(for: canvas)
            #expect(fit <= 1 && fit > 0)
            #expect(ExportPolicy.required(for: settings { $0.scale = fit }, canvas: canvas).isEmpty)
        }
        #expect(ExportPolicy.fitScale(for: .init(width: 1284, height: 2778)) < 0.7)
    }

    @Test func combinedRequirementsAccumulate() {
        let need = ExportPolicy.required(for: settings { $0.fps = 60; $0.scale = 3; $0.codec = .hevc }, canvas: phone)
        #expect(need == [.video4K, .video60fps, .hevcVideo])
    }

    @Test func freeScaleStaysInsideTheCap() {
        #expect(ExportPolicy.freeScale(for: phone) == 1)
        #expect(ExportPolicy.freeScale(for: .init(width: 400, height: 600)) == 3)
        #expect(ExportPolicy.freeScale(for: .init(width: 2880, height: 1800)) == 1)   // already over the cap: 1x, and the export still flags 4K
        #expect(ExportPolicy.required(for: settings(), canvas: .init(width: 2880, height: 1800)) == [.video4K])
    }

    @Test func bundledPresetsLoadAndLookRight() {
        let p = Presets.bundled
        #expect(p.canvas.contains { $0.name == "iPhone 6.9\"" && $0.width == 1320 && $0.height == 2868 })
        #expect(p.gradients.allSatisfy { !CSSGradient.parse($0.css).isEmpty })
        #expect(p.templates.contains { $0.id == "single-center" })
    }

    @Test func applyingATemplateMovesAndClonesObjects() throws {
        var proj = MonkrProject(sceneObjects: [.init(id: "a", screenshotUrl: "data:image/png;base64,AA==")])
        let two = try #require(Presets.bundled.templates.first { $0.positions.count == 2 })
        proj.apply(template: two)
        #expect(proj.sceneObjects.count == 2)
        #expect(proj.sceneObjects[1].screenshotUrl == nil && proj.sceneObjects[1].id != "a")
        #expect(proj.sceneObjects[0].x == two.positions[0].x && proj.sceneObjects[1].x == two.positions[1].x)
    }
}
