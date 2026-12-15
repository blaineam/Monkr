import Foundation

public struct Point: Equatable, Sendable { public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y } }

/// The tilt the web editor draws with CSS `perspective(1200px) rotateX(a) rotateY(b) scale(z)` about the
/// element's centre. The vector is scaled first, then turned about Y, then about X, then projected.
public enum Camera {
    public static let perspective = 1200.0

    /// Projects a point (relative to the element centre, z = 0 plane or `z` given) to the screen plane.
    public static func project(_ p: Point, z: Double = 0, tiltX: Double, tiltY: Double, zoom: Double = 1, lens: Double = perspective) -> Point {
        let a = tiltX * .pi / 180, b = tiltY * .pi / 180
        let (x0, y0, z0) = (p.x * zoom, p.y * zoom, z * zoom)
        let x1 = x0 * cos(b) + z0 * sin(b)
        let z1 = -x0 * sin(b) + z0 * cos(b)
        let y2 = y0 * cos(a) - z1 * sin(a)
        let z2 = y0 * sin(a) + z1 * cos(a)
        let w = 1 - z2 / lens
        return Point(x1 / w, y2 / w)
    }

    /// The four corners (top-left, top-right, bottom-right, bottom-left) of a `w` x `h` element, centred on the origin.
    public static func quad(width w: Double, height h: Double, tiltX: Double, tiltY: Double, zoom: Double = 1) -> [Point] {
        [Point(-w / 2, -h / 2), Point(w / 2, -h / 2), Point(w / 2, h / 2), Point(-w / 2, h / 2)]
            .map { project($0, tiltX: tiltX, tiltY: tiltY, zoom: zoom) }
    }
}

/// Port of `perspective.ts`: the projective map that sends a `w` x `h` rectangle onto any quadrilateral.
public struct Homography: Equatable, Sendable {
    /// Row-major 3x3, [a b c; d e f; g h 1].
    public var m: [Double]

    /// `dst` is top-left, top-right, bottom-left, bottom-right (the web order).
    public init?(width w: Double, height h: Double, dst: [Point]) {
        guard dst.count == 4 else { return nil }
        let src = [Point(0, 0), Point(w, 0), Point(0, h), Point(w, h)]
        var A = [[Double]](), b = [Double]()
        for i in 0..<4 {
            let (sx, sy, dx, dy) = (src[i].x, src[i].y, dst[i].x, dst[i].y)
            A.append([sx, sy, 1, 0, 0, 0, -dx * sx, -dx * sy]); b.append(dx)
            A.append([0, 0, 0, sx, sy, 1, -dy * sx, -dy * sy]); b.append(dy)
        }
        guard let c = Self.solve(A, b) else { return nil }
        m = [c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7], 1]
    }

    public func apply(_ p: Point) -> Point {
        let w = m[6] * p.x + m[7] * p.y + 1
        return Point((m[0] * p.x + m[1] * p.y + m[2]) / w, (m[3] * p.x + m[4] * p.y + m[5]) / w)
    }

    static func solve(_ a: [[Double]], _ b: [Double]) -> [Double]? {
        let n = a.count
        var M = zip(a, b).map { $0 + [$1] }
        for col in 0..<n {
            let maxRow = (col..<n).max { abs(M[$0][col]) < abs(M[$1][col]) }!
            guard abs(M[maxRow][col]) > 1e-12 else { return nil }
            M.swapAt(col, maxRow)
            for r in (col + 1)..<max(col + 1, n) {
                let f = M[r][col] / M[col][col]
                for j in col...n { M[r][j] -= f * M[col][j] }
            }
        }
        var x = [Double](repeating: 0, count: n)
        for r in stride(from: n - 1, through: 0, by: -1) {
            x[r] = M[r][n]
            for j in (r + 1)..<max(r + 1, n) { x[r] -= M[r][j] * x[j] }
            x[r] /= M[r][r]
        }
        return x
    }
}
