import SwiftUI
import Observation
import MonkrKit

/// Everything the editor needs that is not the document itself: the renderer, the selection, the live preview
/// and the playback clock. The project lives in the document; this class never owns a second copy.
@MainActor @Observable
final class EditorModel {
    let renderer: MonkrRenderer
    let presets = Presets.bundled
    let devices = DeviceRegistry.bundled
    var selectedObjectID: String?
    var preview: CGImage?
    var artMissing = false
    var renderError: String?

    // Playback
    var isPlaying = false
    var presetID = "float"
    var playbackTime: Double = 0
    private var playTask: Task<Void, Never>?

    init() {
        let art: DeviceArtSource
        if let bundled = BundleArtSource() { art = bundled } else { art = MissingArtSource(); artMissing = true }
        renderer = MonkrRenderer(registry: .bundled, art: art)
    }

    // MARK: Preview

    /// Renders the still preview. Called from `.task(id:)`, so a newer edit cancels an older render.
    func refreshPreview(project: MonkrProject, longEdge: Double) async {
        let r = renderer
        let result = await Task.detached(priority: .userInitiated) { () -> Result<CGImage, Error> in
            Result { try r.previewImage(project, longEdge: longEdge) }
        }.value
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let image): preview = image; renderError = nil
        case .failure(let e): renderError = String(describing: e)
        }
    }

    // MARK: Playback

    func togglePlayback(project: @escaping @MainActor () -> MonkrProject, longEdge: Double) {
        if isPlaying { stop(); return }
        isPlaying = true
        let preset = presetID
        playTask = Task { [weak self] in
            guard let self else { return }
            let start = Date()
            while !Task.isCancelled {
                let base = project()
                let duration = Animation.preset(id: preset)?.duration ?? 2000
                let t = (Date().timeIntervalSince(start) * 1000).truncatingRemainder(dividingBy: duration)
                var frame = base
                if let tracks = try? Animation.sequenceTracks([.init(preset: preset, start: 0, end: duration)], objectIDs: base.sceneObjects.map(\.id)) {
                    frame.sceneObjects = Animation.apply(tracks: tracks, to: base.sceneObjects, at: t, relative: true)
                }
                let r = renderer
                let image = await Task.detached(priority: .userInitiated) { try? r.previewImage(frame, longEdge: longEdge) }.value
                if Task.isCancelled { break }
                if let image { preview = image; playbackTime = t }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
        }
    }

    func stop() { isPlaying = false; playTask?.cancel(); playTask = nil }
}

/// Reads a picked or dropped image file as a `data:` URL, the way the web editor stores screenshots.
enum ScreenshotLoader {
    static func dataURL(from url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return dataURL(from: try Data(contentsOf: url))
    }

    static func dataURL(from data: Data) -> String {
        let mime = data.starts(with: [0xFF, 0xD8]) ? "image/jpeg" : "image/png"      // HEIC etc. are re-encoded by the picker
        return "data:\(mime);base64," + data.base64EncodedString()
    }
}
