import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// `.monkr`: the same JSON the web editor reads and writes.
    static let monkrProject = UTType(exportedAs: "com.blainemiller.monkr.project", conformingTo: .json)
}

@main
struct MonkrApp: App {
    init() {
        #if canImport(MillerSuite)
        MonkrSuite.shared.start()
        #endif
    }

    var body: some Scene {
        DocumentGroup(newDocument: MonkrDocument()) { file in
            EditorView(document: file.$document)
        }
        .defaultSize(width: 1180, height: 820)
        .commands {
            EditorCommands()
            #if canImport(MillerSuite)
            PlansCommands()
            #endif
        }
    }
}
