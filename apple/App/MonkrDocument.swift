import SwiftUI
import UniformTypeIdentifiers
import MonkrKit

/// A `.monkr` file as a SwiftUI document. The format is the web editor's, so files open in both.
struct MonkrDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.monkrProject, .json]
    static let writableContentTypes: [UTType] = [.monkrProject]

    var project: MonkrProject

    init() {
        var p = BatchRender.defaultProject(device: "iphone-17-pro-max", color: "cosmic-orange", canvas: "1320x2868")
        p.sceneObjects[0].shadow = .init(enabled: true, color: "rgba(0, 0, 0, 0.4)", blur: 60, offsetY: 24)
        project = p
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        do { project = try MonkrProject(data: data) } catch { throw CocoaError(.fileReadCorruptFile) }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try project.encoded())
    }
}

/// A rendered file handed to `fileExporter`; wraps a file on disk so large videos are not loaded into memory.
struct ExportFile: FileDocument {
    static let readableContentTypes: [UTType] = [.png, .jpeg, .mpeg4Movie, .quickTimeMovie]
    var url: URL
    init(url: URL) { self.url = url }
    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { try FileWrapper(url: url) }
}
