import Foundation

/// Where a scene object lands on the canvas, replicating `Canvas.svelte` + `DeviceFrame.svelte` sizing:
/// the frame is drawn `min(pngW, 600)` css px wide, scaled so it fits inside the padded canvas (never up),
/// then by the object's scale, rotated about its centre, and centred at x%/y% of the canvas. The 3D tilt
/// runs *inside* that scaled box, so its 1200 px lens scales with the object.
public struct DeviceLayout: Equatable, Sendable {
    public var center: Point
    /// Display size of the unscaled box, in css px.
    public var displayWidth: Double, displayHeight: Double
    /// Total scale from display px to canvas px (fit scale x object scale).
    public var scale: Double
    public var rotationDegrees: Double

    public init(object o: MonkrProject.SceneObject, device: DeviceMeta, canvas: MonkrProject.CanvasSize,
                padding: Double, screenshotSize: (width: Double, height: Double)? = nil) {
        let dW = min(device.pngW, 600)
        let hasShot = (screenshotSize?.width ?? 0) > 0 && (screenshotSize?.height ?? 0) > 0
        let dH: Double
        if o.frameStyle == "none", hasShot, let s = screenshotSize {
            dH = dW * (s.height / s.width)
        } else if device.category == "browser", hasShot, let s = screenshotSize {
            dH = dW * (s.height / s.width) + (device.pngH - device.svgH) / device.pngW * dW
        } else {
            dH = dW * (device.pngH / device.pngW)
        }
        let fit = min((canvas.width - padding * 2) / dW, (canvas.height - padding * 2) / dH, 1)
        displayWidth = dW; displayHeight = dH
        scale = fit * o.scale
        rotationDegrees = o.rotation
        center = Point(canvas.width * o.x / 100, canvas.height * o.y / 100)
    }

    /// Maps a point in the display box (origin at the box centre, css px) to the canvas.
    public func toCanvas(_ p: Point) -> Point {
        let r = rotationDegrees * .pi / 180
        let (x, y) = (p.x * scale, p.y * scale)
        return Point(center.x + x * cos(r) - y * sin(r), center.y + x * sin(r) + y * cos(r))
    }

    /// The four corners (TL, TR, BR, BL) of the device on the canvas after tilt, rotation and scale.
    public func corners(tiltX: Double, tiltY: Double) -> [Point] {
        Camera.quad(width: displayWidth, height: displayHeight, tiltX: tiltX, tiltY: tiltY).map(toCanvas)
    }

    /// The same corners pushed `z` css px along the device's own normal (negative = away from the lens), for the body-depth slices.
    public func corners(tiltX: Double, tiltY: Double, z: Double) -> [Point] {
        let w = displayWidth, h = displayHeight
        return [Point(-w / 2, -h / 2), Point(w / 2, -h / 2), Point(w / 2, h / 2), Point(-w / 2, h / 2)]
            .map { Camera.project($0, z: z, tiltX: tiltX, tiltY: tiltY) }.map(toCanvas)
    }
}
