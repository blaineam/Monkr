import Testing
import Foundation
@testable import MonkrKit

@Suite("`.monkr` format")
struct FormatTests {
    func fixture() throws -> Data {
        try Data(contentsOf: Bundle.module.url(forResource: "web-v3", withExtension: "monkr", subdirectory: "Fixtures")!)
    }

    @Test func readsAFileTheWebWrote() throws {
        let p = try MonkrProject(data: fixture())
        #expect(p.version == 3)
        #expect(p.sceneObjects.count == 1)
        #expect(p.canvasSize.width > 0 && p.canvasSize.height > 0)
        #expect(!p.sceneObjects[0].deviceId.isEmpty)
        #expect(p.sceneObjects[0].screenshotUrl?.hasPrefix("data:image/png") == true)
    }

    @Test func unknownTopLevelFieldsSurviveARoundTrip() throws {
        let p = try MonkrProject(data: fixture())
        #expect(p.extras["futureWebField"] != nil)
        let again = try MonkrProject(data: p.encoded())
        #expect(again == p)
        #expect(again.extras["futureWebField"] == .object(["keep": .array([.number(1), .number(2), .string("me")])]))
    }

    @Test func unknownSceneObjectFieldsSurvive() throws {
        let json = #"{"version":3,"sceneObjects":[{"id":"a","deviceId":"ipad-air","novel":{"k":true},"x":10}]}"#
        let p = try MonkrProject(data: Data(json.utf8))
        #expect(p.sceneObjects[0].extras["novel"] == .object(["k": .bool(true)]))
        #expect(p.sceneObjects[0].x == 10)
        #expect(p.sceneObjects[0].y == 50)           // default filled in, like the web loader
        let out = try MonkrProject(data: p.encoded())
        #expect(out.sceneObjects[0].extras["novel"] == .object(["k": .bool(true)]))
    }

    @Test func rejectsWhatTheWebRejects() {
        #expect(throws: MonkrFormatError.invalidVersion) { try MonkrProject(data: Data(#"{"sceneObjects":[]}"#.utf8)) }
        #expect(throws: MonkrFormatError.invalidVersion) { try MonkrProject(data: Data(#"{"version":0}"#.utf8)) }
        #expect(throws: MonkrFormatError.notAProject) { try MonkrProject(data: Data("[1,2]".utf8)) }
        #expect(throws: MonkrFormatError.notAProject) { try MonkrProject(data: Data("nope".utf8)) }
    }

    @Test func emptyProjectGetsDefaults() throws {
        let p = try MonkrProject(data: Data(#"{"version":3}"#.utf8))
        #expect(p.padding == 60 && p.exportConfig.scale == 1 && p.exportConfig.format == "png")
        #expect(p.sceneObjects.isEmpty)
    }

    @Test func writesTheKeysTheWebLoaderReads() throws {
        var p = MonkrProject()
        p.sceneObjects = [.init(id: "o1", screenshotUrl: "data:image/png;base64,AA==")]
        let root = try #require(try JSONDecoder().decode(JSONValue.self, from: p.encoded()).object)
        for k in ["version", "background", "canvasSize", "padding", "exportConfig", "textBlocks", "sceneObjects"] { #expect(root[k] != nil, "\(k)") }
        #expect(root["version"] == .number(3))
        let o = try #require(root["sceneObjects"]?.array?.first?.object)
        for k in ["id", "deviceId", "screenshotUrl", "extraScreenshots", "x", "y", "scale", "shadow", "glow", "frameStyle", "borderRadius"] { #expect(o[k] != nil, "\(k)") }
    }

    @Test func wholeNumbersAreWrittenAsIntegers() throws {
        let s = String(decoding: try MonkrProject().encoded(pretty: false), as: UTF8.self)
        #expect(s.contains("\"padding\":60"))
        #expect(!s.contains("60.0"))
    }
}
