import Testing
import Foundation
@testable import MonkrKit

@Suite("Animation (parity with animation.ts)")
struct AnimationTests {
    @Test func easingMatchesTheWebCurve() {
        #expect(Animation.easeInOut(0) == 0 && Animation.easeInOut(1) == 1)
        #expect(Animation.easeInOut(0.5) == 0.5)
        #expect(abs(Animation.easeInOut(0.25) - 4 * 0.25 * 0.25 * 0.25) < 1e-12)
        #expect(abs(Animation.easeInOut(0.75) - (1 - pow(-2 * 0.75 + 2, 3) / 2)) < 1e-12)
    }

    @Test func spinReachesAFullTurn() throws {
        let t = Animation.preset(id: "spin-360")!.tracks(for: ["a"])[0]
        #expect(Animation.value(of: t, at: -5) == 0)
        #expect(Animation.value(of: t, at: 1000) == 180)
        #expect(Animation.value(of: t, at: 9999) == 360)
    }

    @Test func sevenPresetsWithTheWebIDs() {
        #expect(Animation.presets.map(\.id) == ["spin-360", "rock", "tilt-showcase", "float", "zoom-in-out", "rise", "slide-in"])
    }

    @Test func parsesTheCLISequenceSyntax() throws {
        let s = try Animation.parseSequence("rise@0:1400, float@1400:7000", duration: 7000)
        #expect(s == [.init(preset: "rise", start: 0, end: 1400), .init(preset: "float", start: 1400, end: 7000)])
        #expect(try Animation.parseSequence("float", duration: 3000) == [.init(preset: "float", start: 0, end: 3000)])
        #expect(throws: Animation.SequenceError.self) { try Animation.parseSequence("rise@x:y", duration: 1) }
    }

    @Test func chainDoesNotJump() throws {
        // Rise ends at y=50, Float starts at 48: float is shifted by +2 so the chain is continuous.
        let tracks = try Animation.sequenceTracks(try Animation.parseSequence("rise@0:1500,float@1500:4000", duration: 4000), objectIDs: ["a"])
        #expect(tracks.count == 1)
        let t = tracks[0]
        let before = Animation.value(of: t, at: 1499.999)!, at = Animation.value(of: t, at: 1500)!
        #expect(abs(before - 50) < 0.01)
        #expect(abs(at - 50) < 1e-9)
    }

    @Test func longStepRepeatsWholeCycles() throws {
        // float is 2500 ms; a 7500 ms step is three cycles, not one slow one.
        let t = try Animation.sequenceTracks([.init(preset: "float", start: 0, end: 7500)], objectIDs: ["a"])[0]
        #expect(t.keyframes.count == 9)
        #expect(Animation.value(of: t, at: 1250) == 52)
        #expect(abs(Animation.value(of: t, at: 3750)! - 52) < 1e-9)
    }

    @Test func rejectsUnknownAndEmptySteps() {
        #expect(throws: Animation.SequenceError.unknownPreset("nope")) { try Animation.sequenceTracks([.init(preset: "nope", start: 0, end: 10)], objectIDs: []) }
        #expect(throws: Animation.SequenceError.self) { try Animation.sequenceTracks([.init(preset: "rise", start: 5, end: 5)], objectIDs: []) }
    }

    @Test func relativeModeOffsetsFromTheObjectsOwnPose() {
        #expect(Animation.resolve(property: "y", value: 52, base: 30, relative: true) == 32)
        #expect(Animation.resolve(property: "scale", value: 1.15, base: 2, relative: true) == 2.3)
        #expect(Animation.resolve(property: "y", value: 52, base: 30, relative: false) == 52)
    }

    @Test func applyMovesOnlyTheTargetedObject() {
        let a = MonkrProject.SceneObject(id: "a", y: 30), b = MonkrProject.SceneObject(id: "b", y: 70)
        let tracks = Animation.preset(id: "float")!.tracks(for: ["a"])
        let out = Animation.apply(tracks: tracks, to: [a, b], at: 1250, relative: true)
        #expect(out[0].y == 32 && out[1].y == 70)
    }
}
