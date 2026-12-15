import Foundation
import AVFoundation
import CoreImage
import CoreVideo
import VideoToolbox

public enum VideoCodec: String, Sendable, CaseIterable {
    case h264, hevc, hevcAlpha = "hevc-alpha", proRes4444 = "prores4444"

    var avCodec: AVVideoCodecType {
        switch self {
        case .h264: .h264
        case .hevc: .hevc
        case .hevcAlpha: .hevcWithAlpha
        case .proRes4444: .proRes4444
        }
    }
    /// ProRes and alpha HEVC live in QuickTime; H.264/HEVC default to MP4.
    public var defaultFileType: AVFileType { self == .h264 || self == .hevc ? .mp4 : .mov }
    public var hasAlpha: Bool { self == .hevcAlpha || self == .proRes4444 }
}

public enum VideoExportError: Error, Equatable {
    case badSettings(String), writerFailed(String), cancelled
}

/// Plays an animation over a project and writes it with AVAssetWriter. Every frame is rendered by Core Image
/// on the GPU straight into an IOSurface-backed pixel buffer from the writer's pool and handed to
/// VideoToolbox (hardware encoder where the machine has one), with no PNG/JPEG round trip.
public final class VideoExporter: @unchecked Sendable {
    public struct Settings: Sendable {
        public var codec: VideoCodec = .h264
        public var fps: Int = 30
        public var durationMs: Double = 3000
        /// Output pixel scale over the canvas size: 1...3, or below 1 to shrink a large canvas (for example to fit 1080p).
        public var scale: Double = 1
        public var steps: [Animation.Step] = []
        public var relative = false
        /// Times the whole clip is written back to back (the web "loop" writes it twice).
        public var repeatCount = 1
        /// Average bit rate in bits per second; nil lets the encoder choose from the quality target.
        public var bitRate: Int?
        public init() {}
    }

    public struct Stats: Sendable {
        public var frames: Int, width: Int, height: Int
        public var wallSeconds: Double, renderSeconds: Double, waitSeconds: Double
        public var bytes: Int64
        public var framesPerSecond: Double { Double(frames) / max(wallSeconds, 1e-9) }
    }

    public let renderer: MonkrRenderer
    public init(renderer: MonkrRenderer) { self.renderer = renderer }

    public func export(_ project: MonkrProject, settings s: Settings, to url: URL,
                       fileType: AVFileType? = nil, progress: (@Sendable (Double) -> Void)? = nil) async throws -> Stats {
        guard s.fps > 0, s.fps <= 120, s.durationMs > 0, (0.05...3).contains(s.scale), s.repeatCount >= 1 else { throw VideoExportError.badSettings("fps/duration/scale/repeat out of range") }
        guard !project.sceneObjects.isEmpty else { throw VideoExportError.badSettings("project has no scene objects") }
        let tracks = try Animation.sequenceTracks(s.steps, objectIDs: project.sceneObjects.map(\.id))
        let clipFrames = Int((s.durationMs / 1000 * Double(s.fps)).rounded())
        guard clipFrames > 0 else { throw VideoExportError.badSettings("clip has no frames") }

        // Encoders want even dimensions; the canvas is padded by repeating its edge pixel.
        let w0 = Int((project.canvasSize.width * s.scale).rounded()), h0 = Int((project.canvasSize.height * s.scale).rounded())
        let W = w0 + (w0 % 2), H = h0 + (h0 % 2)
        try? FileManager.default.removeItem(at: url)

        let writer = try AVAssetWriter(outputURL: url, fileType: fileType ?? s.codec.defaultFileType)
        var compression: [String: Any] = [:]
        if let b = s.bitRate { compression[AVVideoAverageBitRateKey] = b }
        if s.codec == .h264 || s.codec == .hevc { compression[AVVideoExpectedSourceFrameRateKey] = s.fps }
        var out: [String: Any] = [
            AVVideoCodecKey: s.codec.avCodec, AVVideoWidthKey: W, AVVideoHeightKey: H,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        ]
        if !compression.isEmpty { out[AVVideoCompressionPropertiesKey] = compression }
        guard writer.canApply(outputSettings: out, forMediaType: .video) else { throw VideoExportError.badSettings("this machine cannot encode \(s.codec.rawValue) at \(W)x\(H)") }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: out)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true])
        guard writer.canAdd(input) else { throw VideoExportError.writerFailed("cannot add video input") }
        writer.add(input)
        guard writer.startWriting() else { throw VideoExportError.writerFailed(writer.error?.localizedDescription ?? "startWriting failed") }
        writer.startSession(atSourceTime: .zero)

        let total = clipFrames * s.repeatCount
        let started = Date()
        var renderTime = 0.0, waitTime = 0.0
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let bounds = CGRect(x: 0, y: 0, width: W, height: H)

        for n in 0..<total {
            if Task.isCancelled { writer.cancelWriting(); try? FileManager.default.removeItem(at: url); throw VideoExportError.cancelled }
            let t0 = Date()
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed { throw VideoExportError.writerFailed(writer.error?.localizedDescription ?? "writer failed") }
                try await Task.sleep(nanoseconds: 500_000)
            }
            waitTime += Date().timeIntervalSince(t0)

            let r0 = Date()
            let i = n % clipFrames
            var frame = project
            if !tracks.isEmpty { frame.sceneObjects = Animation.apply(tracks: tracks, to: project.sceneObjects, at: Double(i) * 1000 / Double(s.fps), relative: s.relative) }
            var image = try renderer.render(frame, scale: s.scale)
            if W != w0 || H != h0 { image = image.clampedToExtent().cropped(to: bounds) }
            if !s.codec.hasAlpha { image = image.composited(over: CIImage(color: .black).cropped(to: bounds)) }
            guard let pool = adaptor.pixelBufferPool else { throw VideoExportError.writerFailed("no pixel buffer pool") }
            var pb: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb) == kCVReturnSuccess, let buffer = pb else { throw VideoExportError.writerFailed("pixel buffer allocation failed") }
            renderer.context.render(image, to: buffer, bounds: bounds, colorSpace: space)
            renderTime += Date().timeIntervalSince(r0)

            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: CMTimeScale(s.fps))) else {
                throw VideoExportError.writerFailed(writer.error?.localizedDescription ?? "append failed at frame \(n)")
            }
            progress?(Double(n + 1) / Double(total))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw VideoExportError.writerFailed(writer.error?.localizedDescription ?? "finish failed") }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        return Stats(frames: total, width: W, height: H, wallSeconds: Date().timeIntervalSince(started), renderSeconds: renderTime, waitSeconds: waitTime, bytes: size)
    }
}
