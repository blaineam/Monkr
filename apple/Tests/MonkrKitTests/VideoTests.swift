import Testing
import Foundation
import AVFoundation
import CoreGraphics
@testable import MonkrKit

@Suite("Video export (AVAssetWriter, VideoToolbox)")
struct VideoTests {
    func tmp(_ ext: String) -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("monkr-\(UUID().uuidString).\(ext)") }

    func frame(_ url: URL, at seconds: Double) async throws -> Pixels {
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
        let (cg, _) = try await gen.image(at: CMTime(seconds: seconds, preferredTimescale: 600))
        return Pixels(cg)
    }

    func slideIn(codec: VideoCodec = .h264, frames: Int = 12, fps: Int = 12) -> VideoExporter.Settings {
        var s = VideoExporter.Settings()
        s.codec = codec; s.fps = fps; s.durationMs = Double(frames) / Double(fps) * 1000
        s.steps = [.init(preset: "slide-in", start: 0, end: s.durationMs)]
        return s
    }

    @Test func h264ClipHasTheRightShapeAndTheAnimationMoves() async throws {
        let r = try Synthetic.renderer()
        let url = tmp("mp4"); defer { try? FileManager.default.removeItem(at: url) }
        let stats = try await VideoExporter(renderer: r).export(Synthetic.project(), settings: slideIn(), to: url)
        #expect(stats.frames == 12 && stats.width == 400 && stats.height == 800 && stats.bytes > 0)

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let size = try await track.load(.naturalSize)
        #expect(Int(size.width) == 400 && Int(size.height) == 800)
        let dur = try await asset.load(.duration).seconds
        #expect(abs(dur - 1.0) < 0.1)
        let fmts = try await track.load(.formatDescriptions)
        #expect(CMFormatDescriptionGetMediaSubType(fmts[0]) == kCMVideoCodecType_H264)

        // Slide-in: the phone starts off the right edge and ends centred.
        let first = try await frame(url, at: 0), last = try await frame(url, at: 11.0 / 12)
        #expect(first.at(200, 400).b > 150 && first.at(200, 400).r < 60)       // background (blue) where the phone will be
        #expect(last.at(200, 400).r > 180 && last.at(200, 400).b < 90)         // red screenshot in the middle
    }

    @Test func hevcWritesAnHEVCTrack() async throws {
        let url = tmp("mp4"); defer { try? FileManager.default.removeItem(at: url) }
        _ = try await VideoExporter(renderer: try Synthetic.renderer()).export(Synthetic.project(), settings: slideIn(codec: .hevc), to: url)
        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
        let fmts = try await track.load(.formatDescriptions)
        #expect(CMFormatDescriptionGetMediaSubType(fmts[0]) == kCMVideoCodecType_HEVC)
    }

    @Test func proRes4444KeepsTransparency() async throws {
        let url = tmp("mov"); defer { try? FileManager.default.removeItem(at: url) }
        let p = Synthetic.project(background: .init(type: "transparent"))
        _ = try await VideoExporter(renderer: try Synthetic.renderer()).export(p, settings: slideIn(codec: .proRes4444, frames: 4, fps: 4), to: url)
        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
        let fmts = try await track.load(.formatDescriptions)
        #expect(CMFormatDescriptionGetMediaSubType(fmts[0]) == kCMVideoCodecType_AppleProRes4444)
        let f = try await frame(url, at: 0)
        #expect(f.at(5, 5).a == 0)
    }

    @Test func oddCanvasIsPaddedToEven() async throws {
        let url = tmp("mp4"); defer { try? FileManager.default.removeItem(at: url) }
        let p = Synthetic.project(canvas: (401, 801))
        let stats = try await VideoExporter(renderer: try Synthetic.renderer()).export(p, settings: slideIn(frames: 3, fps: 3), to: url)
        #expect(stats.width == 402 && stats.height == 802)
    }

    @Test func repeatWritesTheClipBackToBack() async throws {
        let url = tmp("mp4"); defer { try? FileManager.default.removeItem(at: url) }
        var s = slideIn(frames: 6, fps: 6); s.repeatCount = 2
        let stats = try await VideoExporter(renderer: try Synthetic.renderer()).export(Synthetic.project(), settings: s, to: url)
        #expect(stats.frames == 12)
        #expect(abs(try await AVURLAsset(url: url).load(.duration).seconds - 2.0) < 0.15)
    }

    @Test func badSettingsAreRefusedBeforeAnyWork() async throws {
        var s = VideoExporter.Settings(); s.fps = 0
        let exporter = VideoExporter(renderer: try Synthetic.renderer())
        await #expect(throws: VideoExportError.self) { _ = try await exporter.export(Synthetic.project(), settings: s, to: tmp("mp4")) }
        var empty = Synthetic.project(); empty.sceneObjects = []
        await #expect(throws: VideoExportError.self) { _ = try await exporter.export(empty, settings: slideIn(), to: tmp("mp4")) }
    }

    @Test func unknownPresetFails() async throws {
        var s = slideIn(); s.steps = [.init(preset: "nope", start: 0, end: 1000)]
        let exporter = VideoExporter(renderer: try Synthetic.renderer())
        await #expect(throws: Animation.SequenceError.self) { _ = try await exporter.export(Synthetic.project(), settings: s, to: tmp("mp4")) }
    }
}
