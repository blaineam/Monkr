import SwiftUI
import ImageIO
import PhotosUI
import UniformTypeIdentifiers
import MonkrKit

typealias CommitAction = (String, (inout MonkrProject) -> Void) -> Void

/// The right-hand inspector: real platform controls, no web content.
struct InspectorView: View {
    @Binding var document: MonkrDocument
    let model: EditorModel
    let commit: CommitAction
    let beginGesture: () -> Void
    let endGesture: (String) -> Void
    @Binding var importing: Bool
    @Binding var showPhotoPicker: Bool
    @Binding var importingProject: Bool

    private var project: MonkrProject { document.project }
    private var index: Int { DeviceEditing.index(of: model.selectedObjectID, in: project) ?? 0 }
    private var object: MonkrProject.SceneObject? { project.sceneObjects.indices.contains(index) ? project.sceneObjects[index] : nil }

    var body: some View {
        Form {
            devicesSection
            if object != nil {
                deviceSection
                positionSection
            }
            backgroundSection
            TextInspector(document: $document, commit: commit, beginGesture: beginGesture, endGesture: endGesture)
            canvasSection
            if object != nil {
                shadowSection
                glowSection
            }
            animationSection
            #if canImport(MillerSuite)
            MonkrSuiteSection()
            #endif
        }
        .formStyle(.grouped)
    }

    // MARK: Bindings

    /// A binding that writes straight to the document, with no undo step (used inside slider drags).
    private func live<T>(_ kp: WritableKeyPath<MonkrProject.SceneObject, T>) -> Binding<T> {
        Binding {
            project.sceneObjects.indices.contains(index) ? project.sceneObjects[index][keyPath: kp] : MonkrProject.SceneObject()[keyPath: kp]
        } set: { v in
            guard document.project.sceneObjects.indices.contains(index) else { return }
            document.project.sceneObjects[index][keyPath: kp] = v
        }
    }

    /// A binding that registers one undo step per change (pickers, toggles).
    private func undoable<T: Equatable>(_ name: String, _ kp: WritableKeyPath<MonkrProject.SceneObject, T>) -> Binding<T> {
        Binding {
            project.sceneObjects.indices.contains(index) ? project.sceneObjects[index][keyPath: kp] : MonkrProject.SceneObject()[keyPath: kp]
        } set: { v in
            let i = index
            commit(name) { if $0.sceneObjects.indices.contains(i) { $0.sceneObjects[i][keyPath: kp] = v } }
        }
    }

    private func slider(_ title: LocalizedStringKey, _ kp: WritableKeyPath<MonkrProject.SceneObject, Double>, _ range: ClosedRange<Double>, name: String, step: Double = 1, unit: String = "") -> some View {
        LabeledContent {
            HStack {
                Slider(value: live(kp), in: range, step: step) { editing in editing ? beginGesture() : endGesture(name) }
                    .accessibilityLabel(Text(title))
                Text("\(live(kp).wrappedValue, format: .number.precision(.fractionLength(0...2)))\(unit)")
                    .monospacedDigit().frame(width: 52, alignment: .trailing).foregroundStyle(.secondary)
            }
        } label: { Text(title) }
    }

    // MARK: Sections

    private var canvasSection: some View {
        Section("Canvas") {
            let current = model.presets.canvas.first { $0.width == project.canvasSize.width && $0.height == project.canvasSize.height }
            Picker("Size", selection: Binding(get: { current?.name ?? "Custom" }, set: { name in
                guard let p = model.presets.canvas.first(where: { $0.name == name }) else { return }
                commit("Change Canvas Size") { $0.canvasSize = .init(width: p.width, height: p.height, presetName: p.name) }
            })) {
                if current == nil { Text("Custom").tag("Custom") }
                ForEach(Dictionary(grouping: model.presets.canvas, by: { $0.category ?? "Other" }).keys.sorted(by: categoryOrder), id: \.self) { cat in
                    Section(cat) { ForEach(model.presets.canvas.filter { ($0.category ?? "Other") == cat }) { Text($0.name).tag($0.name) } }
                }
            }
            LabeledContent("Pixels") {
                HStack {
                    TextField("Width", value: Binding(get: { project.canvasSize.width }, set: { v in setCanvas(width: v, height: nil) }), format: .number)
                    Text("×")
                    TextField("Height", value: Binding(get: { project.canvasSize.height }, set: { v in setCanvas(width: nil, height: v) }), format: .number)
                }
                .multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder).labelsHidden()
            }
            Button { commit("Swap Orientation") { let w = $0.canvasSize.width; $0.canvasSize.width = $0.canvasSize.height; $0.canvasSize.height = w; $0.canvasSize.presetName = "Custom" } } label: {
                Label("Swap Portrait and Landscape", systemImage: "rectangle.landscape.rotate")
            }
            .accessibilityIdentifier("swap-orientation")
            LabeledContent("Padding") {
                Slider(value: Binding(get: { project.padding }, set: { document.project.padding = $0 }), in: 0...300, step: 1) { editing in editing ? beginGesture() : endGesture("Change Padding") }
            }
        }
    }

    /// Typing a size switches to "Custom", but only when the number really changed (a focus change alone must not edit the file).
    private func setCanvas(width: Double?, height: Double?) {
        let w = width.map { max(16, min($0, 8192)) } ?? project.canvasSize.width
        let h = height.map { max(16, min($0, 8192)) } ?? project.canvasSize.height
        guard w != project.canvasSize.width || h != project.canvasSize.height else { return }
        commit("Change Canvas Size") { $0.canvasSize.width = w; $0.canvasSize.height = h; $0.canvasSize.presetName = "Custom" }
    }

    private func categoryOrder(_ a: String, _ b: String) -> Bool {
        let order = ["App Store", "General", "Social", "Play Store", "Other"]
        return (order.firstIndex(of: a) ?? 99) < (order.firstIndex(of: b) ?? 99)
    }

    private var backgroundSection: some View {
        Section("Background") {
            Picker("Type", selection: Binding(get: { project.background.type == "magic" ? "gradient" : project.background.type }, set: { t in commit("Change Background") { $0.background.type = t } })) {
                Text("Gradient").tag("gradient"); Text("Color").tag("solid"); Text("Image").tag("image"); Text("Transparent").tag("transparent")
            }
            switch project.background.type {
            case "solid":
                ColorPicker("Color", selection: Binding(get: { Color(css: project.background.solidColor) }, set: { c in commit("Change Background Color") { $0.background.solidColor = c.hexString } }), supportsOpacity: false)
            case "image":
                BackgroundImageControls(hasImage: project.background.imageUrl != nil,
                    set: { url in commit("Set Background Image") { $0.background.imageUrl = url; $0.background.type = "image" } },
                    clear: { commit("Remove Background Image") { $0.background.imageUrl = nil } })
            case "transparent":
                Text("Exports keep the transparency (PNG).").font(.footnote).foregroundStyle(.secondary)
            default:
                Picker("Gradient", selection: Binding(get: { project.background.gradientName }, set: { name in
                    guard let g = model.presets.gradients.first(where: { $0.name == name }) else { return }
                    commit("Change Gradient") { $0.background.gradientCss = g.css; $0.background.gradientName = g.name }
                })) {
                    if !model.presets.gradients.contains(where: { $0.name == project.background.gradientName }) { Text(project.background.gradientName.isEmpty ? "Custom" : project.background.gradientName).tag(project.background.gradientName) }
                    ForEach(model.presets.gradients) { Text($0.name).tag($0.name) }
                }
            }
        }
    }

    private var devicesSection: some View {
        Section("Devices") {
            if project.sceneObjects.isEmpty {
                Text("No devices yet. Add one to start a mockup.").font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(Array(project.sceneObjects.enumerated()), id: \.element.id) { i, o in
                let selected = o.id == (model.selectedObjectID ?? project.sceneObjects.first?.id)
                HStack(spacing: 12) {
                    Button { model.selectedObjectID = o.id } label: {
                        Label("\(i + 1). \(model.devices.device(id: o.deviceId)?.name ?? o.deviceId)", systemImage: selected ? "checkmark.circle.fill" : "circle")
                            .labelStyle(.titleAndIcon).foregroundStyle(selected ? Color.accentColor : Color.primary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("device-row-\(i + 1)")
                    Spacer(minLength: 0)
                    Menu {
                        deviceChoices { d in changeDevice(id: o.id, to: d) }
                    } label: { Image(systemName: "arrow.left.arrow.right.circle") }
                    .menuStyle(.borderlessButton).fixedSize()
                    .help("Change this device to another model")
                    .accessibilityLabel("Change device \(i + 1)")
                    .accessibilityIdentifier("change-device-\(i + 1)")
                    Button(role: .destructive) { removeDevice(id: o.id) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Remove this device")
                        .accessibilityLabel("Remove device \(i + 1)")
                        .accessibilityIdentifier("remove-device-\(i + 1)")
                }
            }
            HStack {
                Button { addDevice() } label: { Label("Add Device", systemImage: "plus") }
                    .accessibilityIdentifier("add-device")
                Spacer()
                Menu("Layout") {
                    ForEach(model.presets.templates) { t in
                        Button(t.name) { commit("Apply Layout") { $0.apply(template: t) } }
                    }
                }
                .fixedSize()
            }
            .buttonStyle(.borderless)
            Button { importingProject = true } label: { Label("Open a Web Project…", systemImage: "square.and.arrow.down.on.square") }
                .buttonStyle(.borderless)
                .help("Replace this mockup with a .monkr project saved from the web editor")
                .accessibilityIdentifier("open-web-project")
        }
    }

    /// The model choices, by category, shared by the per-device menu and the Model row.
    @ViewBuilder private func deviceChoices(_ choose: @escaping (DeviceMeta) -> Void) -> some View {
        ForEach(deviceGroups, id: \.0) { category, list in
            Section(category.capitalized) {
                ForEach(list) { d in Button(d.name) { choose(d) } }
            }
        }
    }

    private var deviceSection: some View {
        Section("Device") {
            LabeledContent("Model") {
                Menu {
                    deviceChoices { d in changeDevice(id: object?.id ?? "", to: d) }
                } label: { Text(model.devices.device(id: object?.deviceId ?? "")?.name ?? "Choose…") }
                .menuStyle(.borderlessButton).fixedSize()
                .accessibilityIdentifier("model-menu")
            }
            if let device = model.devices.device(id: object?.deviceId ?? ""), device.colors.count > 1 {
                Picker("Color", selection: Binding(
                    get: { device.colors.contains { $0.id == object?.deviceColorId } ? (object?.deviceColorId ?? "") : (device.colors.first?.id ?? "") },
                    set: { id in commit("Change Color") { p in if p.sceneObjects.indices.contains(index) { p.sceneObjects[index].deviceColorId = id } } })) {
                    ForEach(device.colors, id: \.id) { Text($0.name).tag($0.id) }
                }
            }
            Picker("Frame", selection: undoable("Change Frame", \.frameStyle)) {
                Text("Full").tag("default"); Text("Faded").tag("outline"); Text("None").tag("none")
            }
            .pickerStyle(.segmented)
            if object?.frameStyle == "none" {
                slider("Corner Radius", \.borderRadius, 0...80, name: "Change Corner Radius", unit: "px")
            }
            if object?.frameStyle == "default" { phone3DControls }
            if object?.frameStyle == "default", !is3D, model.devices.device(id: object?.deviceId ?? "")?.supportsBodyDepth == true {
                LabeledContent {
                    HStack {
                        Slider(value: Binding(get: { object?.bodyDepth ?? 0 }, set: { v in
                            guard document.project.sceneObjects.indices.contains(index) else { return }
                            document.project.sceneObjects[index].bodyDepth = v == 0 ? nil : v
                        }), in: 0...60, step: 1) { editing in editing ? beginGesture() : endGesture("Change Body Depth") }
                            .accessibilityLabel(Text("Body Depth")).accessibilityIdentifier("body-depth")
                        Text("\(Int(object?.bodyDepth ?? 0))px").monospacedDigit().frame(width: 52, alignment: .trailing).foregroundStyle(.secondary)
                    }
                } label: { Text("Body Depth") }
            }
            HStack(spacing: 12) {
                if let url = object?.screenshotUrl { ScreenshotThumb(dataURL: url) }
                ScreenshotSourceMenu(title: object?.screenshotUrl == nil ? "Choose Screenshot…" : "Replace Screenshot…", importing: $importing, showPhotoPicker: $showPhotoPicker)
                Spacer(minLength: 0)
                if object?.screenshotUrl != nil {
                    Button(role: .destructive) { commit("Remove Screenshot") { if $0.sceneObjects.indices.contains(index) { $0.sceneObjects[index].screenshotUrl = nil } } } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove screenshot")
                }
            }
            .frame(minHeight: 44, maxHeight: 56)
        }
    }

    private var is3D: Bool { object?.isPhone3D() ?? false }

    @ViewBuilder private var phone3DControls: some View {
        let bodies = PhoneModelLibrary.bundled.bodies(for: object?.deviceId ?? "")
        if !bodies.isEmpty {
            Toggle("3D Phone", isOn: Binding(get: { is3D }, set: { on in
                commit("Toggle 3D Phone") { DeviceEditing.set3D(on, at: index, in: &$0) }
                if !Animation.available(for: document.project).contains(where: { $0.id == model.presetID }) { model.presetID = "float" }
            }))
                .accessibilityIdentifier("phone-3d")
            if is3D {
                if bodies.contains(.device) {
                    Picker("Body", selection: Binding(get: { object?.model3d?.body ?? .device }, set: { b in
                        commit("Change 3D Body") { if $0.sceneObjects.indices.contains(index) { $0.sceneObjects[index].model3d?.body = b } }
                    })) {
                        Text("This Phone").tag(PhoneBody.device); Text("Neutral").tag(PhoneBody.neutral)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("phone-3d-body")
                    if object?.model3d?.body != .neutral {
                        Text("Apple's marketing rules don't allow 3D pictures of its products in App Store marketing. Choose Neutral for those.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Text("This phone is shown with a neutral body.").font(.footnote).foregroundStyle(.secondary)
                }
                LabeledContent {
                    HStack {
                        Slider(value: Binding(get: { object?.model3d?.reflections ?? 0 }, set: { v in
                            guard document.project.sceneObjects.indices.contains(index) else { return }
                            document.project.sceneObjects[index].model3d?.reflections = v
                        }), in: 0...1, step: 0.05) { editing in editing ? beginGesture() : endGesture("Change Reflections") }
                            .accessibilityLabel(Text("Glass Reflections"))
                        Text("\(Int(((object?.model3d?.reflections ?? 0) * 100).rounded()))%").monospacedDigit().frame(width: 52, alignment: .trailing).foregroundStyle(.secondary)
                    }
                } label: { Text("Glass Reflections") }
                if !Entitlements.shared.has(.device3D) {
                    Text("Free to try here. Exporting a 3D phone is part of the optional upgrade.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var deviceGroups: [(String, [DeviceMeta])] {
        let order = ["phone", "tablet", "laptop", "watch", "tv", "browser", "other"]
        return Dictionary(grouping: model.devices.devices, by: \.category)
            .sorted { (order.firstIndex(of: $0.key) ?? 99) < (order.firstIndex(of: $1.key) ?? 99) }
            .map { ($0.key, $0.value) }
    }

    private var positionSection: some View {
        Section("Position") {
            slider("Left–Right", \.x, -20...120, name: "Move Device", step: 0.5, unit: "%")
            slider("Up–Down", \.y, -20...120, name: "Move Device", step: 0.5, unit: "%")
            slider("Size", \.scale, 0.2...2.5, name: "Resize Device", step: 0.01)
            slider("Rotate", \.rotation, -180...180, name: "Rotate Device", unit: "°")
            slider("Tilt Forward", \.tiltX, is3D ? -90...90 : -60...60, name: "Tilt Device", unit: "°")
            slider("Tilt Sideways", \.tiltY, is3D ? -180...180 : -60...60, name: "Tilt Device", unit: "°")
            Button("Reset Position") {
                let d = MonkrProject.SceneObject()
                commit("Reset Position") { p in
                    guard p.sceneObjects.indices.contains(index) else { return }
                    p.sceneObjects[index].x = d.x; p.sceneObjects[index].y = d.y; p.sceneObjects[index].scale = d.scale
                    p.sceneObjects[index].rotation = 0; p.sceneObjects[index].tiltX = 0; p.sceneObjects[index].tiltY = 0
                }
            }
            .disabled(object.map { $0.x == 50 && $0.y == 50 && $0.scale == 1 && $0.rotation == 0 && $0.tiltX == 0 && $0.tiltY == 0 } ?? true)
        }
    }

    private var shadowSection: some View {
        Section("Shadow") {
            Toggle("Shadow", isOn: Binding(get: { object?.shadow.enabled ?? false }, set: { v in commit("Toggle Shadow") { $0.sceneObjects[index].shadow.enabled = v } }))
            if object?.shadow.enabled == true {
                ColorPicker("Color", selection: Binding(get: { Color(css: object?.shadow.color ?? "") }, set: { c in commit("Change Shadow Color") { $0.sceneObjects[index].shadow.color = c.cssString; $0.sceneObjects[index].shadow.opacity = nil } }))
                LabeledContent {
                    HStack {
                        Slider(value: Binding(get: { object?.shadow.opacity ?? CSSColor.parse(object?.shadow.color ?? "")?.a ?? 1 }, set: { v in
                            guard document.project.sceneObjects.indices.contains(index) else { return }
                            document.project.sceneObjects[index].shadow.opacity = v
                        }), in: 0...1, step: 0.01) { editing in editing ? beginGesture() : endGesture("Change Shadow") }
                            .accessibilityLabel(Text("Shadow Opacity"))
                        Text("\(Int(((object?.shadow.opacity ?? CSSColor.parse(object?.shadow.color ?? "")?.a ?? 1) * 100).rounded()))%").monospacedDigit().frame(width: 52, alignment: .trailing).foregroundStyle(.secondary)
                    }
                } label: { Text("Opacity") }
                slider("Blur", \.shadow.blur, 0...200, name: "Change Shadow")
                slider("Offset X", \.shadow.offsetX, -100...100, name: "Change Shadow")
                slider("Offset Y", \.shadow.offsetY, -100...100, name: "Change Shadow")
                slider("Spread", \.shadow.spread, 0...60, name: "Change Shadow")
            }
        }
    }

    private var glowSection: some View {
        Section("Glow") {
            Toggle("Glow", isOn: Binding(get: { object?.glow.enabled ?? false }, set: { v in commit("Toggle Glow") { $0.sceneObjects[index].glow.enabled = v } }))
            if object?.glow.enabled == true {
                ColorPicker("Color", selection: Binding(get: { Color(css: object?.glow.color ?? "") }, set: { c in commit("Change Glow Color") { $0.sceneObjects[index].glow.color = c.cssString } }))
                slider("Blur", \.glow.blur, 0...120, name: "Change Glow")
            }
        }
    }

    private var animationSection: some View {
        @Bindable var model = model
        return Section("Animation") {
            Picker("Preset", selection: $model.presetID) {
                ForEach(Animation.available(for: project), id: \.id) { Text($0.name).tag($0.id) }
            }
            Text("Press Play in the toolbar to preview it here. Choose Export to save it as a video.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    // MARK: Devices

    private func addDevice() {
        var newID = ""
        commit("Add Device") { newID = DeviceEditing.add(to: &$0) }
        model.selectedObjectID = newID
    }

    private func removeDevice(id: String) {
        var next: String?
        commit("Remove Device") { next = DeviceEditing.remove(id: id, from: &$0) }
        model.selectedObjectID = next
    }

    private func changeDevice(id: String, to device: DeviceMeta) {
        commit("Change Device") { DeviceEditing.change(id: id, to: device, in: &$0) }
        model.selectedObjectID = id
    }
}

/// "Choose Screenshot…": asks whether the picture comes from the photo library or the Files app.
struct ScreenshotSourceMenu: View {
    let title: String
    @Binding var importing: Bool
    @Binding var showPhotoPicker: Bool
    var prominent = false

    var body: some View {
        Menu {
            Button { showPhotoPicker = true } label: { Label("Photo Library…", systemImage: "photo.on.rectangle") }
                .accessibilityIdentifier("screenshot-from-photos")
            Button { importing = true } label: { Label("Files…", systemImage: "folder") }
                .accessibilityIdentifier("screenshot-from-files")
        } label: { Label(title, systemImage: "photo.badge.plus").labelStyle(.titleAndIcon) }
        .menuStyle(.button)
        .lineLimit(1)
        .accessibilityIdentifier("choose-screenshot")
        .modifier(ProminentIf(on: prominent))
    }
}

private struct ProminentIf: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.buttonStyle(.borderedProminent).controlSize(.large) } else { content.fixedSize() }
    }
}

/// A small preview of the chosen screenshot, decoded off the main path and cached by the data URL it came from.
struct ScreenshotThumb: View {
    let dataURL: String
    @State private var image: CGImage?
    var body: some View {
        Group {
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() }
            else { Image(systemName: "photo").foregroundStyle(.secondary) }
        }
        .frame(width: 36, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
        .task(id: dataURL.hashValue) {
            let url = dataURL
            image = await Task.detached(priority: .utility) { () -> CGImage? in
                guard let comma = url.firstIndex(of: ","), let data = Data(base64Encoded: String(url[url.index(after: comma)...])),
                      let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
                return CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 160] as CFDictionary)
            }.value
        }
    }
}

/// Pick the background picture from the photo library or the Files app.
struct BackgroundImageControls: View {
    let hasImage: Bool
    let set: (String) -> Void
    let clear: () -> Void
    @State private var pickingPhoto = false
    @State private var pickingFile = false
    @State private var photo: PhotosPickerItem?

    var body: some View {
        HStack {
            Menu {
                Button { pickingPhoto = true } label: { Label("Photo Library…", systemImage: "photo.on.rectangle") }
                Button { pickingFile = true } label: { Label("Files…", systemImage: "folder") }
            } label: { Label(hasImage ? "Replace Image…" : "Choose Image…", systemImage: "photo.badge.plus").labelStyle(.titleAndIcon) }
                .menuStyle(.button).lineLimit(1).accessibilityIdentifier("choose-background-image")
            Spacer(minLength: 0)
            if hasImage { Button(role: .destructive, action: clear) { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel("Remove background image") }
        }
        .photosPicker(isPresented: $pickingPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await MainActor.run { set(ScreenshotLoader.dataURL(from: data)) } }
                await MainActor.run { photo = nil }
            }
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let dataURL = try? ScreenshotLoader.dataURL(from: url) { set(dataURL) }
        }
    }
}
