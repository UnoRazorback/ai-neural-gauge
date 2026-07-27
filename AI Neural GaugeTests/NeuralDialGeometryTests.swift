import CoreGraphics
import XCTest
@testable import AI_Neural_Gauge

final class NeuralDialGeometryTests: XCTestCase {
    func testGeometryProvidesFiveConnectedGaugeNodes() {
        let geometry = NeuralDialGeometry(in: CGRect(x: 0, y: 0, width: 48, height: 48))

        XCTAssertEqual(geometry.nodeCenters.count, 5)
        XCTAssertEqual(geometry.nodeCenters[0].x, 7.5, accuracy: 0.001)
        XCTAssertEqual(geometry.nodeCenters[4].x, 40.5, accuracy: 0.001)
        XCTAssertEqual(geometry.nodeCenters[0].y, geometry.nodeCenters[4].y)
        XCTAssertLessThan(geometry.nodeCenters[2].y, geometry.hubCenter.y)
    }

    func testNeedlePointsUpAndRightFromHub() {
        let geometry = NeuralDialGeometry(in: CGRect(x: 0, y: 0, width: 48, height: 48))

        XCTAssertGreaterThan(geometry.needleEnd.x, geometry.hubCenter.x)
        XCTAssertLessThan(geometry.needleEnd.y, geometry.hubCenter.y)
    }
}
