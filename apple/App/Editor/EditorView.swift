import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import MonkrKit
#if canImport(MillerSuite)
import MillerSuite
#endif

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
    @State private var showInspector = !CaptureMode.isOn
    @State private var inspectorDetent: PresentationDetent = .medium
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showExport = false
    @State private var importing = false
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var importingProject = false
    @State private var projectError: String?
    @State private var gestureStart: MonkrProject?
    @State private var dragOrigin: (x: Double, y: Double, scale: Double)?
    @FocusState private var canvasFocused: Bool
    @Environment(\.undoManager) private var undoManager
    @Environment(\.displayScale) private var displayScale

    private var project: MonkrProject { document.project }

    /// Height the compact-width inspector sheet covers at its current detent (0 when it is a side column or hidden).
    private func sheetInset(in height: CGFloat) -> CGFloat {
        #if os(iOS)
        guard sizeClass == .compact, showInspector else { return 0 }
        if inspectorDetent == .large { return 0 }
        return inspectorDetent == .medium ? height * 0.5 : 220
        #else
        return 0
        #endif
    }

    var body: some View {
        GeometryReader { geo in
            CanvasPreview(image: model.preview, size: project.canvasSize, error: model.renderError, artMissing: model.artMissing,
                          needsScreenshot: !model.isPlaying && !project.sceneObjects.isEmpty && selectedObject?.screenshotUrl == nil,
                          hasDevice: !project.sceneObjects.isEmpty,
                          importing: $importing, showPhotoPicker: $showPhotoPicker,
                          addDevice: { addDeviceFromCanvas() },
                          move: { dx, dy in moveSelected(dxPercent: dx, dyPercent: dy) },
                          resize: { factor in resizeSelected(by: factor) },
                          gestureEnded: { endCanvasGesture() })
                // Compact width: the inspector is a bottom sheet, so keep the preview in the part of the screen the sheet leaves free.
                .padding(.bottom, sheetInset(in: geo.size.height))
                .animation(.snappy, value: inspectorDetent)
                .focusable().focused($canvasFocused).focusEffectDisabled()
                .defaultFocus($canvasFocused, true)
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first, let data = try? ScreenshotLoader.dataURL(from: url) else { return false }
                    commit("Set Screenshot") { if !$0.sceneObjects.isEmpty { $0.sceneObjects[selectedIndex(in: $0)].screenshotUrl = data } }
                    return true
                }
                .task(id: PreviewKey(project: project, edge: max(geo.size.width, geo.size.height))) {
                    guard !model.isPlaying else { return }
                    await model.refreshPreview(project: project, longEdge: max(geo.size.width, geo.size.height) * displayScale)
                }
                .onAppear {
                    if model.selectedObjectID == nil { model.selectedObjectID = project.sceneObjects.first?.id }
                    #if DEBUG
                    // QA only (compiled out of release builds): `-qaShowExport YES` opens the export sheet at launch.
                    if UserDefaults.standard.bool(forKey: "qaShowExport") || UserDefaults.standard.string(forKey: "MonkrScreenshotScene") == "export" { showExport = true }
                    PlansOffer.openForCapture()
                    #endif
                }
        }
        .frame(minWidth: 560, minHeight: 420)
        .inspector(isPresented: $showInspector) {
            InspectorView(document: $document, model: model, commit: commit, beginGesture: beginGesture, endGesture: endGesture, importing: $importing, showPhotoPicker: $showPhotoPicker, importingProject: $importingProject)
                .inspectorColumnWidth(min: 290, ideal: 330, max: 440)
                // iPhone/compact: the inspector is a sheet; let it rest at a small or half height so the preview stays visible and editable above it.
                .presentationDetents([.height(220), .medium, .large], selection: $inspectorDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationContentInteraction(.scrolls)
        }
        .toolbar {
            #if canImport(MillerSuite)
            ToolbarItem(placement: .primaryAction) {
                SuitePlansButton(owned: Entitlements.shared.isPro, still: model.isPlaying) { PlansOffer.center.open() }
            }
            #endif
            ToolbarItemGroup {
                Button { toggleExport() } label: { Label("Export", systemImage: "square.and.arrow.up") }
                    .help("Export an image or video")
                Button { model.togglePlayback(project: { document.project }, longEdge: 900) } label: {
                    Label(model.isPlaying ? "Stop" : "Play Animation", systemImage: model.isPlaying ? "stop.fill" : "play.fill")
                }
                .help("Preview the chosen animation")
                Button { showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.trailing") }
            }
            #if canImport(MillerSuite) && os(iOS)
            ToolbarItem(placement: .secondaryAction) {
                Button { PlansOffer.center.open() } label: { Label(SuiteDiscoveryCopy.plans(), systemImage: "sparkles") }
                    .accessibilityIdentifier("editor.plans")
            }
            #endif
        }
        .focusedSceneValue(\.showExport, $showExport)
        .plansOffer()
        .sheet(isPresented: $showExport, onDismiss: { PlansOffer.calmMoment() }) {
            ExportSheet(project: project, renderer: model.renderer)
                #if os(iOS)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                #endif
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .fileImporter(isPresented: $importingProject, allowedContentTypes: [.monkrProject, .json]) { result in
            guard case .success(let url) = result else { return }
            openWebProject(at: url)
        }
        .alert("Can't open that project", isPresented: Binding(get: { projectError != nil }, set: { if !$0 { projectError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(projectError ?? "") }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.png, .jpeg, .heic]) { result in
            guard case .success(let url) = result, let data = try? ScreenshotLoader.dataURL(from: url) else { return }
            commit("Set Screenshot") { if !$0.sceneObjects.isEmpty { $0.sceneObjects[selectedIndex(in: $0)].screenshotUrl = data } }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    commit("Set Screenshot") { if !$0.sceneObjects.isEmpty { $0.sceneObjects[selectedIndex(in: $0)].screenshotUrl = ScreenshotLoader.dataURL(from: data) } }
                }
                photoItem = nil
            }
        }
        .onDisappear { model.stop() }
    }

    /// Replaces this mockup with a `.monkr` project saved from the web editor. One undo step brings the old one back.
    private func openWebProject(at url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let project = try MonkrProject(data: try Data(contentsOf: url))
            let old = document.project
            document.project = project
            registerUndo(restoring: old, name: "Open Web Project")
            model.selectedObjectID = project.sceneObjects.first?.id
        } catch {
            projectError = "That file isn't a Monkr project the editor can read."
        }
    }

    private func addDeviceFromCanvas() {
        var newID = ""
        commit("Add Device") { newID = DeviceEditing.add(to: &$0) }
        model.selectedObjectID = newID
    }

    private var selectedObject: MonkrProject.SceneObject? {
        let i = selectedIndex(in: project)
        return project.sceneObjects.indices.contains(i) ? project.sceneObjects[i] : nil
    }

    // MARK: Direct manipulation on the canvas

    private func moveSelected(dxPercent: Double, dyPercent: Double) {
        let i = selectedIndex(in: document.project)
        guard document.project.sceneObjects.indices.contains(i) else { return }
        if dragOrigin == nil { beginGesture(); let o = document.project.sceneObjects[i]; dragOrigin = (o.x, o.y, o.scale) }
        guard let origin = dragOrigin else { return }
        document.project.sceneObjects[i].x = (origin.x + dxPercent).clamped(to: -20...120)
        document.project.sceneObjects[i].y = (origin.y + dyPercent).clamped(to: -20...120)
    }

    private func resizeSelected(by factor: Double) {
        let i = selectedIndex(in: document.project)
        guard document.project.sceneObjects.indices.contains(i) else { return }
        if dragOrigin == nil { beginGesture(); let o = document.project.sceneObjects[i]; dragOrigin = (o.x, o.y, o.scale) }
        guard let origin = dragOrigin else { return }
        document.project.sceneObjects[i].scale = (origin.scale * factor).clamped(to: 0.2...2.5)
    }

    private func endCanvasGesture() {
        guard dragOrigin != nil else { return }
        dragOrigin = nil
        endGesture("Move Device")
    }

    private func toggleExport() { model.stop(); PlansOffer.startedSomething(); showExport = true }

    private func selectedIndex(in p: MonkrProject) -> Int {
        DeviceEditing.index(of: model.selectedObjectID, in: p) ?? 0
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
/// Drag moves the selected device; pinch (or trackpad zoom) resizes it.
struct CanvasPreview: View {
    let image: CGImage?
    let size: MonkrProject.CanvasSize
    let error: String?
    let artMissing: Bool
    let needsScreenshot: Bool
    let hasDevice: Bool
    @Binding var importing: Bool
    @Binding var showPhotoPicker: Bool
    let addDevice: () -> Void
    let move: (Double, Double) -> Void
    let resize: (Double) -> Void
    let gestureEnded: () -> Void

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 24
            let avail = CGSize(width: max(geo.size.width - inset * 2, 1), height: max(geo.size.height - inset * 2, 1))
            let aspect = size.width / max(size.height, 1)
            let fitted = avail.width / avail.height > aspect ? CGSize(width: avail.height * aspect, height: avail.height) : CGSize(width: avail.width, height: avail.width / aspect)
            ZStack {
                Rectangle().fill(.background.secondary)
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable().interpolation(.high)
                        .frame(width: fitted.width, height: fitted.height)
                        .background(Checkerboard())
                        .clipShape(.rect(cornerRadius: 2))
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 3)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 2)
                            .onChanged { v in move(v.translation.width / fitted.width * 100, v.translation.height / fitted.height * 100) }
                            .onEnded { _ in gestureEnded() })
                        .simultaneousGesture(MagnifyGesture()
                            .onChanged { resize($0.magnification) }
                            .onEnded { _ in gestureEnded() })
                        .accessibilityLabel("Preview of the mockup")
                        .accessibilityHint("Drag to move the device. Use the inspector for exact values.")
                    if !artMissing && (needsScreenshot || !hasDevice) {
                        VStack(spacing: 14) {
                            Image(systemName: hasDevice ? "photo.badge.arrow.down" : "iphone.gen3").font(.system(size: 34, weight: .light)).foregroundStyle(.secondary)
                            if hasDevice {
                                Text("Add your screenshot").font(.headline)
                                Text("Pick one, or drop an image here.").font(.subheadline).foregroundStyle(.secondary)
                                ScreenshotSourceMenu(title: "Choose Screenshot", importing: $importing, showPhotoPicker: $showPhotoPicker, prominent: true)
                            } else {
                                Text("No devices yet").font(.headline)
                                Text("Add a device to frame a screenshot.").font(.subheadline).foregroundStyle(.secondary)
                                Button("Add Device", action: addDevice).buttonStyle(.borderedProminent).controlSize(.large)
                            }
                        }
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28).padding(.vertical, 22)
                        .background(.regularMaterial, in: .rect(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.18), radius: 14, y: 4)
                    }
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
}

extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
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
