import Foundation

/// The optional paid extras, named once so the app, the paywall and the tests agree. Nothing the web app does
/// for free is on this list except performance-class video formats (see docs/native/DESIGN.md section 6).
public enum ProFeature: String, CaseIterable, Sendable {
    case video4K, video60fps, hevcVideo, alphaVideo, sequences, batchRender, shortcuts, commandLine, iCloudLibrary
}

/// What the free tier covers, as a pure function so it can be tested without a UI.
/// Free: stills at any scale, H.264 MP4 up to 1080p at 30 fps with one preset.
public enum ExportPolicy {
    public static let freeMaxLongEdge = 1920.0
    public static let freeMaxFPS = 30

    /// The paid features a video export needs. Empty means it is free.
    public static func required(for s: VideoExporter.Settings, canvas: MonkrProject.CanvasSize) -> Set<ProFeature> {
        var need: Set<ProFeature> = []
        if max(canvas.width, canvas.height) * s.scale > freeMaxLongEdge + 0.5 { need.insert(.video4K) }
        if s.fps > freeMaxFPS { need.insert(.video60fps) }
        switch s.codec {
        case .h264: break
        case .hevc: need.insert(.hevcVideo)
        case .hevcAlpha, .proRes4444: need.insert(.alphaVideo)
        }
        if s.steps.count > 1 { need.insert(.sequences) }
        return need
    }

    /// The scale that fits a canvas inside the free size cap (1 when it already fits). Free video uses this, so any
    /// canvas, App Store sizes included, can be exported as a 1080p clip without the paid options.
    public static func fitScale(for canvas: MonkrProject.CanvasSize) -> Double {
        min(1, freeMaxLongEdge / max(max(canvas.width, canvas.height), 1))
    }

    /// The largest integer scale (1...3) that stays inside the free size cap for this canvas.
    public static func freeScale(for canvas: MonkrProject.CanvasSize) -> Int {
        let long = max(canvas.width, canvas.height)
        return max(1, min(3, Int((freeMaxLongEdge / max(long, 1)).rounded(.down))))
    }
}
