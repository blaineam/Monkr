import Foundation

/// Port of `src/lib/animation.ts` (presets, keyframe evaluation, chained sequences, relative mode).
/// The web file is the reference: the numbers here must match it exactly.
public struct AnimationKeyframe: Equatable, Sendable {
    public var time: Double              // ms
    public var value: Double
    public init(time: Double, value: Double) { self.time = time; self.value = value }
}

public struct AnimationTrack: Equatable, Sendable {
    public var targetID: String
    public var property: String          // rotation x y scale tiltX tiltY
    public var keyframes: [AnimationKeyframe]
    public init(targetID: String, property: String, keyframes: [AnimationKeyframe]) {
        self.targetID = targetID; self.property = property; self.keyframes = keyframes
    }
}

public struct AnimationPreset: Sendable {
    public let id: String, name: String, duration: Double
    let make: @Sendable (String) -> [AnimationTrack]
    public func tracks(for ids: [String]) -> [AnimationTrack] { ids.flatMap(make) }
}

public enum Animation {
    public static func easeInOut(_ t: Double) -> Double {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    /// Value of a track at `time` ms; eased between keyframes, clamped outside them.
    public static func value(of track: AnimationTrack, at time: Double) -> Double? {
        let k = track.keyframes
        guard let first = k.first, let last = k.last else { return nil }
        if k.count == 1 || time <= first.time { return first.value }
        if time >= last.time { return last.value }
        for i in 0..<(k.count - 1) where time >= k[i].time && time <= k[i + 1].time {
            let t = (time - k[i].time) / (k[i + 1].time - k[i].time)
            return k[i].value + (k[i + 1].value - k[i].value) * easeInOut(t)
        }
        return last.value
    }

    private static func preset(_ id: String, _ name: String, _ duration: Double, property: String, _ frames: [(Double, Double)]) -> AnimationPreset {
        AnimationPreset(id: id, name: name, duration: duration) { oid in
            [AnimationTrack(targetID: oid, property: property, keyframes: frames.map { .init(time: $0.0, value: $0.1) })]
        }
    }

    public static let presets: [AnimationPreset] = [
        preset("spin-360", "Full Spin", 2000, property: "rotation", [(0, 0), (2000, 360)]),
        preset("rock", "Rock", 2000, property: "rotation", [(0, -8), (500, 8), (1000, -8), (1500, 8), (2000, -8)]),
        AnimationPreset(id: "tilt-showcase", name: "Tilt Showcase", duration: 3000) { id in
            [AnimationTrack(targetID: id, property: "tiltY", keyframes: [.init(time: 0, value: -20), .init(time: 1500, value: 20), .init(time: 3000, value: -20)]),
             AnimationTrack(targetID: id, property: "tiltX", keyframes: [.init(time: 0, value: 5), .init(time: 750, value: -5), .init(time: 1500, value: 5), .init(time: 2250, value: -5), .init(time: 3000, value: 5)])]
        },
        preset("float", "Float", 2500, property: "y", [(0, 48), (1250, 52), (2500, 48)]),
        preset("zoom-in-out", "Zoom Pulse", 2000, property: "scale", [(0, 1), (1000, 1.15), (2000, 1)]),
        preset("rise", "Rise", 1500, property: "y", [(0, 130), (1500, 50)]),
        preset("slide-in", "Slide In", 1500, property: "x", [(0, 120), (1500, 50)]),
    ]

    /// Moves that only make sense for a 3D phone, whose back exists. Native only, so not part of the web's list.
    public static let phonePresets: [AnimationPreset] = [
        preset("turntable", "Turntable", 5000, property: "tiltY", [(0, 0), (5000, 360)]),
        preset("reveal", "Turn to Front", 2200, property: "tiltY", [(0, 180), (2200, 0)]),
        AnimationPreset(id: "orbit", name: "Orbit", duration: 5000) { id in
            [AnimationTrack(targetID: id, property: "tiltY", keyframes: [.init(time: 0, value: -38), .init(time: 2500, value: 38), .init(time: 5000, value: -38)]),
             AnimationTrack(targetID: id, property: "tiltX", keyframes: [.init(time: 0, value: 8), .init(time: 2500, value: -6), .init(time: 5000, value: 8)])]
        },
    ]

    /// The presets that suit a project: the 3D moves join when it has a 3D phone.
    public static func available(for project: MonkrProject) -> [AnimationPreset] {
        project.sceneObjects.contains { $0.isPhone3D() } ? phonePresets + presets : presets
    }

    public static func preset(id: String) -> AnimationPreset? { (presets + phonePresets).first { $0.id == id } }

    public static func scale(_ tracks: [AnimationTrack], from: Double, to: Double) -> [AnimationTrack] {
        guard from != to, from > 0 else { return tracks }
        let r = to / from
        return tracks.map { t in var t = t; t.keyframes = t.keyframes.map { .init(time: $0.time * r, value: $0.value) }; return t }
    }

    public struct Step: Equatable, Sendable {
        public var preset: String, start: Double, end: Double
        public init(preset: String, start: Double, end: Double) { self.preset = preset; self.start = start; self.end = end }
    }

    public enum SequenceError: Error, Equatable { case badStep(String), unknownPreset(String), emptyStep(String) }

    /// Parses the CLI's `rise@0:1400,float@1400:7000`; a bare name runs the whole clip.
    public static func parseSequence(_ spec: String, duration: Double) throws -> [Step] {
        try spec.split(separator: ",", omittingEmptySubsequences: false).map { part in
            let s = part.trimmingCharacters(in: .whitespaces)
            let m = s.split(separator: "@", maxSplits: 1)
            let name = String(m.first ?? "")
            guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { throw SequenceError.badStep(s) }
            if m.count == 1 { return Step(preset: name, start: 0, end: duration) }
            let r = m[1].split(separator: ":", omittingEmptySubsequences: false)
            guard r.count == 2, let a = Double(r[0]), let b = Double(r[1]) else { throw SequenceError.badStep(s) }
            return Step(preset: name, start: a, end: b)
        }
    }

    /// A chain of presets. A step longer than its preset repeats whole cycles, and a step that continues a
    /// property shifts to start where the previous one ended, so the chain never jumps.
    public static func sequenceTracks(_ steps: [Step], objectIDs: [String]) throws -> [AnimationTrack] {
        var order: [String] = []
        var merged: [String: AnimationTrack] = [:]
        for step in steps.sorted(by: { $0.start < $1.start }) {
            guard let p = preset(id: step.preset) else { throw SequenceError.unknownPreset(step.preset) }
            let length = step.end - step.start
            guard length > 0 else { throw SequenceError.emptyStep("\(step.preset)@\(Int(step.start)):\(Int(step.end))") }
            let cycles = max(1, Int((length / p.duration).rounded()))
            let cycleLength = length / Double(cycles)
            for c in 0..<cycles {
                let offset = step.start + Double(c) * cycleLength
                for track in scale(p.tracks(for: objectIDs), from: p.duration, to: cycleLength) {
                    let key = track.targetID + "\u{0}" + track.property
                    let prevLast = merged[key]?.keyframes.last?.value
                    let shift = (prevLast != nil && track.keyframes.first != nil) ? prevLast! - track.keyframes[0].value : 0
                    let frames = track.keyframes.map { AnimationKeyframe(time: $0.time + offset, value: $0.value + shift) }
                    if merged[key] != nil { merged[key]!.keyframes += frames }
                    else { order.append(key); merged[key] = AnimationTrack(targetID: track.targetID, property: track.property, keyframes: frames) }
                }
            }
        }
        return order.map { key in var t = merged[key]!; t.keyframes.sort { $0.time < $1.time }; return t }
    }

    public static let restValue: [String: Double] = ["x": 50, "y": 50, "rotation": 0, "tiltX": 0, "tiltY": 0, "scale": 1]

    /// Absolute mode returns the preset value; relative mode treats it as an offset from the preset's rest.
    public static func resolve(property: String, value: Double, base: Double, relative: Bool) -> Double {
        guard relative else { return value }
        let rest = restValue[property] ?? 0
        return property == "scale" ? base * (value / rest) : base + (value - rest)
    }

    /// The pose of every object at `time` ms: its base pose with every track applied.
    public static func apply(tracks: [AnimationTrack], to objects: [MonkrProject.SceneObject], at time: Double, relative: Bool) -> [MonkrProject.SceneObject] {
        var out = objects
        for i in out.indices {
            for t in tracks where t.targetID == out[i].id {
                guard let v = value(of: t, at: time) else { continue }
                switch t.property {
                case "x": out[i].x = resolve(property: "x", value: v, base: objects[i].x, relative: relative)
                case "y": out[i].y = resolve(property: "y", value: v, base: objects[i].y, relative: relative)
                case "rotation": out[i].rotation = resolve(property: "rotation", value: v, base: objects[i].rotation, relative: relative)
                case "tiltX": out[i].tiltX = resolve(property: "tiltX", value: v, base: objects[i].tiltX, relative: relative)
                case "tiltY": out[i].tiltY = resolve(property: "tiltY", value: v, base: objects[i].tiltY, relative: relative)
                case "scale": out[i].scale = resolve(property: "scale", value: v, base: objects[i].scale, relative: relative)
                default: break
                }
            }
        }
        return out
    }
}
