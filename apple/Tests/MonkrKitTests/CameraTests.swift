import Testing
import Foundation
@testable import MonkrKit

@Suite("Camera and homography")
struct CameraTests {
    @Test func noTiltIsAPureScale() {
        let q = Camera.quad(width: 200, height: 400, tiltX: 0, tiltY: 0, zoom: 1.5)
        #expect(abs(q[0].x + 150) < 1e-9 && abs(q[0].y + 300) < 1e-9)
        #expect(abs(q[2].x - 150) < 1e-9 && abs(q[2].y - 300) < 1e-9)
    }

    @Test func turningAboutYShrinksTheFarEdge() {
        // rotateY(+b) sends the right edge (x>0) away from the lens, so it is drawn smaller.
        let q = Camera.quad(width: 400, height: 800, tiltX: 0, tiltY: 20)
        let left = abs(q[3].y - q[0].y), right = abs(q[2].y - q[1].y)
        #expect(right < left)
        #expect(abs(q[0].y + q[3].y) < 1e-9)           // still symmetric top/bottom
    }

    @Test func turningAboutXShrinksTheFarEdge() {
        let q = Camera.quad(width: 400, height: 800, tiltX: 20, tiltY: 0)
        // rotateX(+a): the top edge (y<0) recedes in CSS, so the top is narrower.
        let top = abs(q[1].x - q[0].x), bottom = abs(q[2].x - q[3].x)
        #expect(top < bottom)
    }

    @Test func homographyMapsTheCornersExactly() throws {
        let dst = [Point(10, 20), Point(310, 5), Point(0, 420), Point(330, 400)]
        let h = try #require(Homography(width: 300, height: 400, dst: dst))
        let src = [Point(0, 0), Point(300, 0), Point(0, 400), Point(300, 400)]
        for (s, d) in zip(src, dst) {
            let r = h.apply(s)
            #expect(abs(r.x - d.x) < 1e-6 && abs(r.y - d.y) < 1e-6)
        }
    }

    @Test func identityQuadIsIdentity() throws {
        let h = try #require(Homography(width: 100, height: 50, dst: [Point(0, 0), Point(100, 0), Point(0, 50), Point(100, 50)]))
        let r = h.apply(Point(40, 20))
        #expect(abs(r.x - 40) < 1e-9 && abs(r.y - 20) < 1e-9)
    }

    @Test func degenerateQuadIsRejected() {
        #expect(Homography(width: 10, height: 10, dst: [Point(0, 0), Point(0, 0), Point(0, 0), Point(0, 0)]) == nil)
    }
}
