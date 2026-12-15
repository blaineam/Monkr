import SwiftUI
import PhotosUI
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
    @Binding var photoItem: PhotosPickerItem?

    private var project: MonkrProject { document.project }
    private var index: Int { project.sceneObjects.firstIndex { $0.id == model.selectedObjectID } ?? 0 }
    private var object: MonkrProject.SceneObject? { project.sceneObjects.indices.contains(index) ? project.sceneObjects[index] : nil }

    var body: some View {
        Form {
            devicesSection
            if object != nil {
                deviceSection
                positionSection
            }
            backgroundSection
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
                Text("Image backgrounds come from the web editor for now. Open a project that has one.").font(.footnote).foregroundStyle(.secondary)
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
            Picker("Editing", selection: Binding(get: { model.selectedObjectID ?? project.sceneObjects.first?.id ?? "" }, set: { model.selectedObjectID = $0 })) {
                ForEach(Array(project.sceneObjects.enumerated()), id: \.element.id) { i, o in
                    Text("\(i + 1). \(model.devices.device(id: o.deviceId)?.name ?? o.deviceId)").tag(o.id)
                }
            }
            HStack {
                Button { addDevice() } label: { Label("Add Device", systemImage: "plus") }
                Button(role: .destructive) { removeDevice() } label: { Label("Remove", systemImage: "minus") }
                    .disabled(project.sceneObjects.count < 2)
            }
            Menu("Layout") {
                ForEach(model.presets.templates) { t in
                    Button(t.name) { commit("Apply Layout") { $0.apply(template: t) } }
                }
            }
        }
    }

    private var deviceSection: some View {
        Section("Device") {
            Picker("Model", selection: Binding(get: { object?.deviceId ?? "" }, set: { id in
                guard let d = model.devices.device(id: id) else { return }
                commit("Change Device") { p in
                    guard p.sceneObjects.indices.contains(index) else { return }
                    p.sceneObjects[index].deviceId = id
                    p.sceneObjects[index].deviceColorId = d.colors.first?.id ?? ""
                }
            })) {
                ForEach(deviceGroups, id: \.0) { category, list in
                    Section(category.capitalized) { ForEach(list) { Text($0.name).tag($0.id) } }
                }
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
            HStack {
                #if os(iOS)
                PhotosPicker(selection: $photoItem, matching: .images) { Label("Photo Library…", systemImage: "photo") }
                #endif
                Button { importing = true } label: { Label(object?.screenshotUrl == nil ? "Choose Screenshot…" : "Replace Screenshot…", systemImage: "photo.badge.plus") }
                if object?.screenshotUrl != nil {
                    Button(role: .destructive) { commit("Remove Screenshot") { $0.sceneObjects[index].screenshotUrl = nil } } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Remove screenshot")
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
            slider("Tilt Forward", \.tiltX, -60...60, name: "Tilt Device", unit: "°")
            slider("Tilt Sideways", \.tiltY, -60...60, name: "Tilt Device", unit: "°")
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
                ForEach(Animation.presets, id: \.id) { Text($0.name).tag($0.id) }
            }
            Text("Press Play in the toolbar to preview it here. Choose Export to save it as a video.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    // MARK: Devices

    private func addDevice() {
        commit("Add Device") { p in
            var o = p.sceneObjects.last ?? MonkrProject.SceneObject()
            o.id = UUID().uuidString; o.screenshotUrl = nil; o.extraScreenshots = []; o.x = min(o.x + 10, 100); o.scale *= 0.9
            p.sceneObjects.append(o)
            model.selectedObjectID = o.id
        }
    }

    private func removeDevice() {
        let id = object?.id
        commit("Remove Device") { p in
            p.sceneObjects.removeAll { $0.id == id }
            model.selectedObjectID = p.sceneObjects.first?.id
        }
    }
}
