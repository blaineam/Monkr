import Foundation
import MonkrKit

/// The device list edits the inspector offers, kept apart from the views so they can be tested without a window.
enum DeviceEditing {
    /// The index of the device with `id`, else the first one, else nil when the mockup has no device.
    static func index(of id: String?, in p: MonkrProject) -> Int? {
        if let i = p.sceneObjects.firstIndex(where: { $0.id == id }) { return i }
        return p.sceneObjects.isEmpty ? nil : 0
    }

    /// Adds a device next to the last one (or a fresh default when there is none). Returns the new device's id.
    @discardableResult
    static func add(to p: inout MonkrProject) -> String {
        var o = p.sceneObjects.last ?? MonkrProject.SceneObject()
        o.id = UUID().uuidString
        o.screenshotUrl = nil
        o.extraScreenshots = []
        if p.sceneObjects.isEmpty { o.x = 50; o.y = 50; o.scale = 1 } else { o.x = min(o.x + 10, 100); o.scale *= 0.9 }
        p.sceneObjects.append(o)
        return o.id
    }

    /// Removes the device (the last one too: an empty mockup is allowed and shows how to add a device).
    /// Returns the id to select next, if any.
    @discardableResult
    static func remove(id: String, from p: inout MonkrProject) -> String? {
        guard let i = p.sceneObjects.firstIndex(where: { $0.id == id }) else { return p.sceneObjects.first?.id }
        p.sceneObjects.remove(at: i)
        guard !p.sceneObjects.isEmpty else { return nil }
        return p.sceneObjects[min(i, p.sceneObjects.count - 1)].id
    }

    /// Turns the 3D phone on or off. A phone that is still flat gets a first angle, so the change is there to see;
    /// turning it off brings a far-turned phone back within what the flat frame can show.
    static func set3D(_ on: Bool, at i: Int, in p: inout MonkrProject) {
        guard p.sceneObjects.indices.contains(i) else { return }
        var m = p.sceneObjects[i].model3d ?? .init()
        m.enabled = on
        p.sceneObjects[i].model3d = m
        if on {
            if p.sceneObjects[i].tiltX == 0 && p.sceneObjects[i].tiltY == 0 { p.sceneObjects[i].tiltX = 8; p.sceneObjects[i].tiltY = -28 }
        } else {
            p.sceneObjects[i].tiltX = max(-60, min(60, p.sceneObjects[i].tiltX))
            p.sceneObjects[i].tiltY = max(-60, min(60, p.sceneObjects[i].tiltY))
        }
    }

    /// Swaps the model, keeping the screenshot, position and look. The colour falls back to the new model's first.
    static func change(id: String, to device: DeviceMeta, in p: inout MonkrProject) {
        guard let i = p.sceneObjects.firstIndex(where: { $0.id == id }) else { return }
        p.sceneObjects[i].deviceId = device.id
        p.sceneObjects[i].deviceColorId = device.colors.first?.id ?? ""
    }
}
