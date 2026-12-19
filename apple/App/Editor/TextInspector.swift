import SwiftUI
import MonkrKit

/// The Text section: the same blocks and controls as the web editor (`textBlocks` in the project file), edited in place.
struct TextInspector: View {
    @Binding var document: MonkrDocument
    let commit: CommitAction
    let beginGesture: () -> Void
    let endGesture: (String) -> Void
    @State private var selectedID: String?

    private var blocks: [JSONValue] { document.project.textBlocks }
    private func id(_ b: JSONValue) -> String { b.object?["id"]?.string ?? "" }
    private var selectedIndex: Int? { blocks.firstIndex { id($0) == selectedID } ?? (blocks.isEmpty ? nil : 0) }

    static let fonts = ["Inter", "SF Pro", "Helvetica Neue", "Avenir Next", "Georgia", "Times New Roman", "Menlo", "Courier New",
                        "Futura", "Gill Sans", "Optima", "Palatino", "Baskerville", "Didot", "Impact", "Marker Felt",
                        "Roboto", "Montserrat", "Poppins", "Open Sans", "Lato", "Playfair Display", "DM Sans", "Space Grotesk"]

    // MARK: Reads and writes on the selected block

    private func num(_ key: String, _ d: Double) -> Double { selectedIndex.flatMap { blocks[$0].object?[key]?.double } ?? d }
    private func str(_ key: String, _ d: String) -> String { selectedIndex.flatMap { blocks[$0].object?[key]?.string } ?? d }
    private func shadowNum(_ key: String, _ d: Double) -> Double { selectedIndex.flatMap { blocks[$0].object?["shadow"]?.object?[key]?.double } ?? d }
    private func shadowOn() -> Bool { selectedIndex.flatMap { blocks[$0].object?["shadow"]?.object?["enabled"]?.bool } ?? false }

    private func set(_ key: String, _ v: JSONValue, in p: inout MonkrProject, at i: Int) {
        guard p.textBlocks.indices.contains(i), var o = p.textBlocks[i].object else { return }
        o[key] = v; p.textBlocks[i] = .object(o)
    }
    private func setShadow(_ key: String, _ v: JSONValue, in p: inout MonkrProject, at i: Int) {
        guard p.textBlocks.indices.contains(i), var o = p.textBlocks[i].object else { return }
        var s = o["shadow"]?.object ?? ["enabled": .bool(false), "color": .string("rgba(0, 0, 0, 0.5)"), "blur": .number(10), "offsetX": .number(0), "offsetY": .number(4)]
        s[key] = v; o["shadow"] = .object(s); p.textBlocks[i] = .object(o)
    }

    private func slider(_ title: LocalizedStringKey, _ key: String, _ d: Double, _ range: ClosedRange<Double>, step: Double = 1, unit: String = "", shadow: Bool = false) -> some View {
        let binding = Binding<Double>(
            get: { shadow ? shadowNum(key, d) : num(key, d) },
            set: { v in guard let i = selectedIndex else { return }
                if shadow { setShadow(key, .number(v), in: &document.project, at: i) } else { set(key, .number(v), in: &document.project, at: i) } })
        return LabeledContent {
            HStack {
                Slider(value: binding, in: range, step: step) { editing in editing ? beginGesture() : endGesture("Edit Text") }.accessibilityLabel(Text(title))
                Text("\(binding.wrappedValue, format: .number.precision(.fractionLength(0...1)))\(unit)")
                    .monospacedDigit().frame(width: 52, alignment: .trailing).foregroundStyle(.secondary)
            }
        } label: { Text(title) }
    }

    private func picker(_ title: LocalizedStringKey, _ key: String, _ d: String, _ options: [(String, String)]) -> some View {
        Picker(title, selection: Binding(get: { str(key, d) }, set: { v in guard let i = selectedIndex else { return }; commit("Edit Text") { set(key, .string(v), in: &$0, at: i) } })) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
    }

    // MARK: Body

    var body: some View {
        Section("Text") {
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                let isSel = selectedIndex == i
                HStack {
                    Button { selectedID = id(b) } label: {
                        Label(((b.object?["text"]?.string ?? "").isEmpty ? "Empty text" : (b.object?["text"]?.string ?? "")), systemImage: isSel ? "checkmark.circle.fill" : "circle").lineLimit(1)
                    }.buttonStyle(.plain).foregroundStyle(isSel ? Color.accentColor : .primary)
                    Spacer()
                    Button { duplicate(i) } label: { Image(systemName: "plus.square.on.square") }.buttonStyle(.borderless).accessibilityLabel("Duplicate text")
                    Button(role: .destructive) { remove(i) } label: { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel("Remove text")
                }
            }
            Button { add() } label: { Label("Add Text", systemImage: "textformat") }.accessibilityIdentifier("add-text")
        }
        if selectedIndex != nil {
            Section("Text Style") {
                TextField("Text", text: Binding(get: { str("text", "") }, set: { v in guard let i = selectedIndex else { return }; commit("Edit Text") { set("text", .string(v), in: &$0, at: i) } }), axis: .vertical)
                    .lineLimit(1...4)
                Picker("Font", selection: Binding(get: { str("fontFamily", "Inter") }, set: { v in guard let i = selectedIndex else { return }; commit("Edit Text") { set("fontFamily", .string(v), in: &$0, at: i) } })) {
                    let current = str("fontFamily", "Inter")
                    ForEach(Self.fonts.contains(current) ? Self.fonts : [current] + Self.fonts, id: \.self) { Text($0).tag($0) }
                }
                picker("Position", "position", "custom", [("above", "Above"), ("below", "Below"), ("custom", "Custom")])
                if str("position", "custom") == "custom" {
                    slider("Left–Right", "x", 50, 0...100, unit: "%")
                    slider("Up–Down", "y", 15, 0...100, unit: "%")
                    slider("Tilt Forward", "tiltX", 0, -60...60, unit: "°")
                    slider("Tilt Sideways", "tiltY", 0, -60...60, unit: "°")
                }
                picker("Align", "textAlign", "center", [("left", "Left"), ("center", "Center"), ("right", "Right")])
                slider("Font Size", "fontSize", 48, 12...200, step: 2, unit: "px")
                slider("Weight", "fontWeight", 600, 100...900, step: 100)
                slider("Letter Spacing", "letterSpacing", -0.5, -3...10, step: 0.5, unit: "px")
                slider("Line Height", "lineHeight", 1.2, 0.8...3, step: 0.1)
                slider("Max Width", "maxWidth", 0, 0...100, step: 5, unit: "%")
                ColorPicker("Color", selection: Binding(get: { Color(css: str("color", "#ffffff")) }, set: { c in guard let i = selectedIndex else { return }; commit("Edit Text") { set("color", .string(c.cssString), in: &$0, at: i) } }))
                slider("Rotation", "rotation", 0, -180...180, unit: "°")
                picker("Path", "pathType", "arc", [("arc", "Arc"), ("wave", "Wave")])
                slider("Curve", "arcDegrees", 0, -30...30, unit: "°")
                Toggle("Text Shadow", isOn: Binding(get: { shadowOn() }, set: { v in guard let i = selectedIndex else { return }; commit("Edit Text") { setShadow("enabled", .bool(v), in: &$0, at: i) } }))
                if shadowOn() {
                    slider("Blur", "blur", 10, 0...40, unit: "px", shadow: true)
                    slider("Offset X", "offsetX", 0, -20...20, unit: "px", shadow: true)
                    slider("Offset Y", "offsetY", 4, -20...20, unit: "px", shadow: true)
                    ColorPicker("Shadow Color", selection: Binding(get: { Color(css: selectedIndex.flatMap { blocks[$0].object?["shadow"]?.object?["color"]?.string } ?? "rgba(0, 0, 0, 0.5)") },
                        set: { c in guard let i = selectedIndex else { return }; commit("Edit Text") { setShadow("color", .string(c.cssString), in: &$0, at: i) } }))
                }
            }
        }
    }

    // MARK: Actions

    private func newBlock() -> JSONValue {
        .object(["id": .string("text-\(UUID().uuidString.prefix(8))"), "text": .string("Your text"), "fontSize": .number(48), "color": .string("#ffffff"),
                 "position": .string("custom"), "fontWeight": .number(600), "fontFamily": .string("Inter"), "textAlign": .string("center"),
                 "letterSpacing": .number(-0.5), "lineHeight": .number(1.2), "x": .number(50), "y": .number(15), "tiltX": .number(0), "tiltY": .number(0), "rotation": .number(0),
                 "shadow": .object(["enabled": .bool(false), "color": .string("rgba(0, 0, 0, 0.5)"), "blur": .number(10), "offsetX": .number(0), "offsetY": .number(4)]),
                 "arcDegrees": .number(0), "pathType": .string("arc"), "maxWidth": .number(0)])
    }
    private func add() {
        let b = newBlock(); let newID = id(b)
        commit("Add Text") { $0.textBlocks.append(b) }
        selectedID = newID
    }
    private func duplicate(_ i: Int) {
        guard blocks.indices.contains(i), var o = blocks[i].object else { return }
        o["id"] = .string("text-\(UUID().uuidString.prefix(8))"); o["y"] = .number(min(100, (o["y"]?.double ?? 50) + 6))
        let newID = o["id"]?.string
        commit("Duplicate Text") { $0.textBlocks.insert(.object(o), at: min(i + 1, $0.textBlocks.count)) }
        selectedID = newID
    }
    private func remove(_ i: Int) {
        commit("Remove Text") { if $0.textBlocks.indices.contains(i) { $0.textBlocks.remove(at: i) } }
        selectedID = nil
    }
}
