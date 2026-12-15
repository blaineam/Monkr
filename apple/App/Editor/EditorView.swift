import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import MonkrKit

extension FocusedValues {
    @Entry var showExport: Binding<Bool>?
}

struct EditorCommands: Commands {
    @FocusedValue(\.showExport) private var showExport
    var body: some Commands {
        CommandGroup(replacing: .importExport) {
            Button("Export…") { showExport?.wrappedValue = true }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(showExport == nil)
        }
    }
}

struct EditorView: View {
    @Binding var document: MonkrDocument
    @State private var model = EditorModel()
    @State private var showInspector = true
    @State private var showExport = false
    @State private var importing = false
    @State private var photoItem: PhotosPickerItem?
    @State private var gestureStart: MonkrProject?
    @Environment(\.undoManager) private var undoManager
    @Environment(\.displayScale) private var displayScale

    private var project: MonkrProject { document.project }

    var body: some View {
        GeometryReader { geo in
            CanvasPreview(image: model.preview, size: project.canvasSize, error: model.renderError, artMissing: model.artMissing)
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first, let data = try? ScreenshotLoader.dataURL(from: url) else { return false }
                    commit("Set Screenshot") { $0.sceneObjects[selectedIndex(in: $0)].screenshotUrl = data }
                    return true
                }
                .task(id: PreviewKey(project: project, edge: max(geo.size.width, geo.size.height))) {
                    guard !model.isPlaying else { return }
                    await model.refreshPreview(project: project, longEdge: max(geo.size.width, geo.size.height) * displayScale)
                }
                .onAppear { if model.selectedObjectID == nil { model.selectedObjectID = project.sceneObjects.first?.id } }
        }
        .inspector(isPresented: $showInspector) {
            InspectorView(document: $document, model: model, commit: commit, beginGesture: beginGesture, endGesture: endGesture, importing: $importing, photoItem: $photoItem)
                .inspectorColumnWidth(min: 290, ideal: 330, max: 440)
        }
        .toolbar {
            ToolbarItemGroup {
                Button { toggleExport() } label: { Label("Export", systemImage: "square.and.arrow.up") }
                    .help("Export an image or video")
                Button { model.togglePlayback(project: { document.project }, longEdge: 900) } label: {
                    Label(model.isPlaying ? "Stop" : "Play Animation", systemImage: model.isPlaying ? "stop.fill" : "play.fill")
                }
                .help("Preview the chosen animation")
                Button { showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.trailing") }
            }
        }
        .focusedSceneValue(\.showExport, $showExport)
        .sheet(isPresented: $showExport) { ExportSheet(project: project, renderer: model.renderer) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.png, .jpeg, .heic]) { result in
            guard case .success(let url) = result, let data = try? ScreenshotLoader.dataURL(from: url) else { return }
            commit("Set Screenshot") { $0.sceneObjects[selectedIndex(in: $0)].screenshotUrl = data }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    commit("Set Screenshot") { $0.sceneObjects[selectedIndex(in: $0)].screenshotUrl = ScreenshotLoader.dataURL(from: data) }
                }
                photoItem = nil
            }
        }
        .onDisappear { model.stop() }
    }

    private func toggleExport() { model.stop(); showExport = true }

    private func selectedIndex(in p: MonkrProject) -> Int {
        p.sceneObjects.firstIndex { $0.id == model.selectedObjectID } ?? 0
    }

    // MARK: Editing with undo

    /// One undoable change (a picker, a toggle, a drop).
    private func commit(_ name: String, _ change: (inout MonkrProject) -> Void) {
        let old = document.project
        var p = old
        change(&p)
        guard p != old else { return }
        document.project = p
        registerUndo(restoring: old, name: name)
    }

    /// Sliders edit live and register one undo step for the whole drag.
    private func beginGesture() { if gestureStart == nil { gestureStart = document.project } }
    private func endGesture(_ name: String) {
        defer { gestureStart = nil }
        guard let old = gestureStart, old != document.project else { return }
        registerUndo(restoring: old, name: name)
    }

    private func registerUndo(restoring old: MonkrProject, name: String) {
        guard let undoManager else { return }
        let current = document.project
        undoManager.registerUndo(withTarget: model) { [binding = $document] _ in
            binding.wrappedValue.project = old
            // Redo: put the change back.
            undoManager.registerUndo(withTarget: model) { _ in binding.wrappedValue.project = current }
        }
        undoManager.setActionName(name)
    }
}

private struct PreviewKey: Equatable {
    var project: MonkrProject
    var edge: Double
}

/// The rendered canvas on a checkerboard (so transparency reads), fitted to the window.
struct CanvasPreview: View {
    let image: CGImage?
    let size: MonkrProject.CanvasSize
    let error: String?
    let artMissing: Bool

    var body: some View {
        ZStack {
            Rectangle().fill(.background.secondary)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable().interpolation(.high).aspectRatio(size.width / max(size.height, 1), contentMode: .fit)
                    .background(Checkerboard())
                    .padding(24)
                    .accessibilityLabel("Preview of the mockup")
            } else {
                ProgressView()
            }
            if artMissing {
                ContentUnavailableView("Device art is missing", systemImage: "exclamationmark.triangle",
                                       description: Text("This build was made without the device frames. Reinstall the app."))
            } else if let error {
                Text(error).font(.callout).foregroundStyle(.secondary).padding().background(.regularMaterial, in: .rect(cornerRadius: 8))
            }
        }
    }
}

struct Checkerboard: View {
    var body: some View {
        Canvas { ctx, size in
            let s: CGFloat = 12
            for row in 0..<Int(ceil(size.height / s)) {
                for col in 0..<Int(ceil(size.width / s)) {
                    let light = (row + col) % 2 == 0
                    ctx.fill(Path(CGRect(x: CGFloat(col) * s, y: CGFloat(row) * s, width: s, height: s)), with: .color(light ? Color(white: 0.30) : Color(white: 0.22)))
                }
            }
        }
    }
}
