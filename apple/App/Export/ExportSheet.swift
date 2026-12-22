import SwiftUI
import AVFoundation
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import MonkrKit

struct PaidNote: View {
    let features: Set<ProFeature>
    @State private var showing = false
    @State private var entitlements = Entitlements.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("This option is part of an optional upgrade.", systemImage: "lock")
                .font(.footnote.weight(.semibold))
            Text("Everything else here is free. The upgrade is optional: it helps fund new features and OS fixes for the 24+ apps one person maintains.")
                .font(.footnote).foregroundStyle(.secondary)
            Text("Needs: \(features.map(\.title).sorted().formatted(.list(type: .and)))")
                .font(.footnote).foregroundStyle(.secondary)
            if entitlements.canOfferUpgrade {
                Button("See upgrade options") { showing = true }.buttonStyle(.borderless)
            }
        }
        .sheet(isPresented: $showing) { entitlements.makePaywall?() }
        .onChange(of: showing) { _, open in if open { PlansOffer.plansOpened() } }
    }
}

extension ProFeature {
    var title: String {
        switch self {
        case .highResStills: String(localized: "high-resolution images")
        case .video4K: String(localized: "4K video")
        case .video60fps: String(localized: "60 fps video")
        case .hevcVideo: String(localized: "HEVC video")
        case .alphaVideo: String(localized: "transparent video")
        case .sequences: String(localized: "chained animations")
        case .device3D: String(localized: "3D phones")
        case .batchRender: String(localized: "batch render")
        case .shortcuts: String(localized: "Shortcuts actions")
        case .commandLine: String(localized: "command-line tool")
        case .iCloudLibrary: String(localized: "iCloud library")
        }
    }
}

struct ExportSheet: View {
    let project: MonkrProject
    let renderer: MonkrRenderer
    @Environment(\.dismiss) private var dismiss
    @State private var entitlements = Entitlements.shared

    enum Kind: Hashable { case image, video }
    enum VideoSize: Hashable { case fit, x1, x2, x3 }
    @State private var kind = Kind.image
    @State private var stillFormat = StillFormat.png
    @State private var stillScale = 1
    @State private var codec = VideoCodec.h264
    @State private var fps = 30
    @State private var videoSize = VideoSize.fit
    @State private var seconds = 4.0
    @State private var presetID = "float"
    @State private var progress: Double?
    @State private var errorText: String?
    @State private var file: ExportFile?
    @State private var exporting = false
    @State private var name = "Monkr"
    @State private var copied = false

    #if DEBUG
    /// QA only: `-qaExportKind video -qaFPS 60` opens the video tab with 60 fps to show the locked state.
    private func applyQAOverrides() {
        let d = UserDefaults.standard
        if d.string(forKey: "qaExportKind") == "video" { kind = .video }
        if d.integer(forKey: "qaFPS") > 0 { fps = d.integer(forKey: "qaFPS") }
    }
    #endif

    private var settings: VideoExporter.Settings {
        var s = VideoExporter.Settings()
        s.codec = codec; s.fps = fps; s.scale = videoScaleValue; s.durationMs = seconds * 1000; s.relative = true
        s.steps = [.init(preset: presetID, start: 0, end: seconds * 1000)]
        return s
    }
    private var videoScaleValue: Double {
        switch videoSize {
        case .fit: ExportPolicy.fitScale(for: project.canvasSize)
        case .x1: 1
        case .x2: 2
        case .x3: 3
        }
    }
    private var videoPixels: (Int, Int) {
        (Int((project.canvasSize.width * videoScaleValue).rounded()), Int((project.canvasSize.height * videoScaleValue).rounded()))
    }
    private var needed: Set<ProFeature> {
        (kind == .video ? ExportPolicy.required(for: settings, canvas: project.canvasSize) : ExportPolicy.required(forStillScale: stillScale, canvas: project.canvasSize))
            .union(ExportPolicy.required(for: project))
    }
    private var locked: Set<ProFeature> { entitlements.missing(needed) }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Export", selection: $kind) { Text("Image").tag(Kind.image); Text("Video").tag(Kind.video) }.pickerStyle(.segmented)
                if kind == .image { imageOptions } else { videoOptions }
                if !locked.isEmpty { PaidNote(features: locked) }
                if copied { Label("Copied to the clipboard", systemImage: "checkmark.circle").font(.footnote).foregroundStyle(.secondary) }
                if let errorText { Text(errorText).foregroundStyle(.red).font(.footnote) }
                if let progress { ProgressView(value: progress) { Text("Rendering…") } }
            }
            .formStyle(.grouped)
            .navigationTitle("Export")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Export") { Task { await run() } }
                        .disabled(!locked.isEmpty || progress != nil)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .frame(minWidth: 420, minHeight: 380)
        #if DEBUG
        .onAppear { applyQAOverrides() }
        #endif
        .fileExporter(isPresented: $exporting, document: file, contentType: contentType, defaultFilename: name) { result in
            if case .success = result { PlansOffer.finishedSomething() }
            dismiss()
        }
    }

    private var contentType: UTType {
        kind == .image ? (stillFormat == .png ? .png : .jpeg) : (codec.defaultFileType == .mp4 ? .mpeg4Movie : .quickTimeMovie)
    }

    private var imageOptions: some View {
        Section("Image") {
            Picker("Format", selection: $stillFormat) { Text("PNG").tag(StillFormat.png); Text("JPEG").tag(StillFormat.jpg) }
            Picker("Scale", selection: $stillScale) { Text("1×").tag(1); Text("2×").tag(2); Text("3×").tag(3) }
            Text("\(Int(project.canvasSize.width) * stillScale) × \(Int(project.canvasSize.height) * stillScale) px").font(.footnote).foregroundStyle(.secondary)
            Button { Task { await copyImage() } } label: { Label("Copy Image", systemImage: "doc.on.doc") }
                .disabled(!locked.isEmpty)
        }
    }

    private var videoOptions: some View {
        Section("Video") {
            Picker("Animation", selection: $presetID) { ForEach(Animation.available(for: project), id: \.id) { Text($0.name).tag($0.id) } }
            LabeledContent("Length") { Slider(value: $seconds, in: 1...15, step: 0.5) { Text("Length") }.labelsHidden(); Text("\(seconds, format: .number.precision(.fractionLength(1))) s").monospacedDigit() }
            Picker("Frame rate", selection: $fps) { Text("24").tag(24); Text("30").tag(30); Text("60").tag(60) }
            Picker("Size", selection: $videoSize) {
                Text("Fit 1080p").tag(VideoSize.fit); Text("Full size").tag(VideoSize.x1); Text("2×").tag(VideoSize.x2); Text("3×").tag(VideoSize.x3)
            }
            Picker("Format", selection: $codec) {
                Text("H.264 (MP4)").tag(VideoCodec.h264)
                Text("HEVC").tag(VideoCodec.hevc)
                Text("HEVC with transparency").tag(VideoCodec.hevcAlpha)
                Text("ProRes 4444 with transparency").tag(VideoCodec.proRes4444)
            }
            Text("\(videoPixels.0) × \(videoPixels.1) px, rendered on the GPU and encoded by the hardware encoder where available.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func copyImage() async {
        errorText = nil
        do {
            let r = renderer, p = project, sc = stillScale
            let data = try await Task.detached(priority: .userInitiated) { try StillExporter(renderer: r).data(p, format: .png, scale: sc) }.value
            #if canImport(AppKit)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(data, forType: .png)
            #else
            if let image = UIImage(data: data) { UIPasteboard.general.image = image }
            #endif
            copied = true
            PlansOffer.finishedSomething()
        } catch { errorText = String(describing: error) }
    }

    private func run() async {
        errorText = nil; progress = 0
        defer { progress = nil }
        do {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("monkr-export-\(UUID().uuidString)")
            if kind == .image {
                let r = renderer, p = project, f = stillFormat, sc = stillScale
                let data = try await Task.detached(priority: .userInitiated) { try StillExporter(renderer: r).data(p, format: f, scale: sc) }.value
                let url = tmp.appendingPathExtension(f == .png ? "png" : "jpg")
                try data.write(to: url)
                file = ExportFile(url: url)
            } else {
                let ext = codec.defaultFileType == .mp4 ? "mp4" : "mov"
                let url = tmp.appendingPathExtension(ext)
                let r = renderer, p = project, s = settings
                _ = try await Task.detached(priority: .userInitiated) {
                    try await VideoExporter(renderer: r).export(p, settings: s, to: url) { frac in Task { @MainActor in progress = frac } }
                }.value
                file = ExportFile(url: url)
            }
            exporting = true
        } catch { errorText = String(describing: error) }
    }
}
