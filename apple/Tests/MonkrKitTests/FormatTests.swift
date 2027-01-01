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

    @Test func numbersOutOfRangeAreBroughtBackIn() throws {
        for n in ["1e300", "-1e300", "9223372036854775808"] {
            let json = #"{"version":\#(n),"canvasSize":{"width":\#(n),"height":\#(n)},"exportConfig":{"scale":\#(n)},"sceneObjects":[{"bodyDepth":\#(n),"shadow":{"opacity":\#(n)}}]}"#
            let p = try MonkrProject(data: Data(json.utf8))
            #expect(p.version == MonkrProject.currentVersion)
            #expect((1...16_384).contains(p.canvasSize.width) && (1...16_384).contains(p.canvasSize.height))
            #expect((1...4).contains(p.exportConfig.scale))
            #expect((0...60).contains(p.sceneObjects[0].bodyDepth ?? 0))
            #expect((0...1).contains(p.sceneObjects[0].shadow.opacity ?? 0))
            #expect(try MonkrProject(data: p.encoded()) == p)
        }
        // The largest canvas the editor makes, and everything else in range, is left alone.
        let big = try MonkrProject(data: Data(#"{"version":3,"canvasSize":{"width":8192,"height":8192},"exportConfig":{"scale":3}}"#.utf8))
        #expect(big.canvasSize.width == 8192 && big.exportConfig.scale == 3)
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

@Suite struct WebParityRoundTripTests {
    @Test func bodyDepthTextBlocksAndShadowOpacitySurviveAnOpenAndSave() throws {
        let json = ##"{"version":3,"background":{"type":"image","solidColor":"#000","gradientCss":"","gradientName":"","imageUrl":"data:image/png;base64,AAAA"},"canvasSize":{"width":1000,"height":500,"presetName":"Custom"},"padding":40,"exportConfig":{"scale":2,"format":"png"},"textBlocks":[{"id":"t1","text":"Hello","fontSize":64,"position":"custom","x":30,"y":20,"arcDegrees":12,"pathType":"wave","shadow":{"enabled":true,"color":"rgba(0,0,0,0.5)","blur":8,"offsetX":1,"offsetY":2}}],"sceneObjects":[{"id":"a","deviceId":"iphone-17-pro-max","deviceColorId":"cosmic-orange","x":50,"y":50,"scale":1,"rotation":0,"tiltX":5,"tiltY":-20,"shadow":{"enabled":true,"color":"#000000","blur":40,"spread":2,"offsetX":0,"offsetY":20,"opacity":0.35},"frameStyle":"default","bodyDepth":24,"borderRadius":16,"glow":{"enabled":false,"color":"#fff","blur":20},"extraScreenshots":[],"futureField":{"keep":true}}]}"##
        let p = try MonkrProject(data: Data(json.utf8))
        #expect(p.sceneObjects[0].bodyDepth == 24)
        #expect(p.sceneObjects[0].shadow.opacity == 0.35)
        #expect(p.textBlocks.count == 1 && p.textBlocks[0].object?["pathType"]?.string == "wave")
        let back = try MonkrProject(data: try p.encoded())
        #expect(back.sceneObjects[0].bodyDepth == 24)
        #expect(back.sceneObjects[0].extras["futureField"] != nil)
        #expect(back.background.imageUrl == "data:image/png;base64,AAAA")
        #expect(back.textBlocks == p.textBlocks)
    }
}
