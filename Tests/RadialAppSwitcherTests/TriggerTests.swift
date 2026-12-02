import CoreGraphics
import XCTest
@testable import RadialAppSwitcher

final class TriggerTests: XCTestCase {
    func testGlobeAndFallbackEvents() {
        let key = TriggerKey.fn
        XCTAssertEqual(key.edge(.flagsChanged, code: 63, flags: .maskSecondaryFn, down: false), true)
        XCTAssertEqual(key.edge(.flagsChanged, code: 63, flags: [], down: true), false)
        XCTAssertEqual(key.edge(.keyDown, code: 63, flags: [], down: false), true)
        XCTAssertEqual(key.edge(.keyUp, code: 63, flags: [], down: true), false)
        XCTAssertNil(key.edge(.flagsChanged, code: 56, flags: [.maskSecondaryFn, .maskShift], down: true))
    }

    func testDoubleTapAndDuplicateEdges() {
        var gesture = TriggerGesture()
        func edge(_ down: Bool, _ time: Double) -> TriggerGesture.Action {
            gesture.edge(down, at: time, hold: 0.26, interval: 0.47, doubleTap: true)
        }
        XCTAssertEqual(edge(true, 1), .none)
        XCTAssertEqual(edge(true, 1.01), .none)
        XCTAssertEqual(edge(false, 1.09), .none)
        XCTAssertEqual(edge(false, 1.10), .none)
        XCTAssertEqual(edge(true, 1.38), .none)
        XCTAssertEqual(edge(false, 1.46), .latch)
        XCTAssertEqual(gesture.deadline(), .none)
    }

    func testHoldOnSecondPressTakesPriorityAndReleasesOnce() {
        var gesture = TriggerGesture()
        func edge(_ down: Bool, _ time: Double) -> TriggerGesture.Action {
            gesture.edge(down, at: time, hold: 0.26, interval: 0.47, doubleTap: true)
        }
        XCTAssertEqual(edge(true, 3), .none)
        XCTAssertEqual(edge(false, 3.06), .none)
        XCTAssertEqual(edge(true, 3.2), .none)
        XCTAssertEqual(gesture.deadline(), .open)
        XCTAssertEqual(gesture.deadline(), .none)
        XCTAssertEqual(edge(false, 3.7), .release)
        XCTAssertEqual(edge(false, 3.71), .none)
    }

    func testLongGapAndInterruptedHoldDoNotOpen() {
        var gesture = TriggerGesture()
        func edge(_ down: Bool, _ time: Double) -> TriggerGesture.Action {
            gesture.edge(down, at: time, hold: 0.26, interval: 0.47, doubleTap: true)
        }
        XCTAssertEqual(edge(true, 5), .none)
        XCTAssertEqual(edge(false, 5.08), .none)
        XCTAssertEqual(edge(true, 5.9), .none)
        XCTAssertEqual(edge(false, 5.97), .none)
        XCTAssertEqual(edge(true, 6.2), .none)
        gesture.cancel()
        XCTAssertEqual(gesture.deadline(), .none)
        XCTAssertEqual(edge(false, 6.9), .none)
    }
}
