import AppKit
import XCTest
@testable import RadialAppSwitcher

final class LayoutTests: XCTestCase {
    func testFourAppsHaveFourSlicesAndNoSecondBand() {
        let layout = RadialLayout(side: 360, total: 4)
        XCTAssertEqual(layout.bands.count, 1)
        XCTAssertEqual(layout.bands[0].indices, 0..<4)
        XCTAssertEqual(layout.bands[0].sweep, .pi / 2, accuracy: 0.0001)
        XCTAssertEqual(layout.pageCount, 1)
        XCTAssertNil(layout.hit(at: layout.center))
    }

    func testLargeListUsesMoreThanEightTargetsOnOnePage() {
        let layout = RadialLayout(side: 360, total: 20)
        XCTAssertEqual(layout.pageCount, 1)
        XCTAssertEqual(layout.bands.count, 2)
        XCTAssertGreaterThan(layout.bands[0].indices.count, 1)
        XCTAssertGreaterThan(layout.range.count, 8)
        XCTAssertEqual(layout.bands.flatMap { Array($0.indices) }.count, 20)
    }

    func testEverySliceHasAStaggeredRevealAndSettles() {
        for total in [4, 12, 20, 32] {
            let layout = RadialLayout(side: 360, total: total)
            for band in layout.bands {
                for index in band.indices {
                    XCTAssertEqual(band.reveal(index, progress: 0), 0)
                    XCTAssertEqual(band.reveal(index, progress: 1), 1)
                    XCTAssertLessThan(band.reveal(index, progress: 0.25), band.reveal(index, progress: 0.75))
                }
                if band.indices.count > 1 {
                    XCTAssertGreaterThan(band.reveal(band.indices.lowerBound, progress: 0.5),
                                         band.reveal(band.indices.upperBound - 1, progress: 0.5))
                }
            }
        }
    }

    func testSampledRimStretchesAndSpringsBack() {
        var rim = ElasticRim()
        rim.aim(at: CGPoint(x: 1.38, y: 0))
        for _ in 0..<180 { _ = rim.advance(1 / 240) }
        let pulled = ElasticRim.displacement(.pi / 2, radii: rim.radii)
        let opposite = ElasticRim.displacement(-.pi / 2, radii: rim.radii)
        XCTAssertGreaterThan(pulled, 0.19)
        XCTAssertLessThan(abs(opposite), 0.01)
        rim.impulse(at: CGPoint(x: 1.38, y: 0), amount: 1.9)
        rim.aim(at: .zero)
        for _ in 0..<180 { _ = rim.advance(1 / 240) }
        XCTAssertLessThan(rim.radii.map(abs).max() ?? 1, 0.001)
    }

    func testEveryAppIsReachableExactlyOnceAcrossSizesAndPageCounts() throws {
        for side in [220.0, 260, 360, 540] {
            for count in [0, 1, 2, 4, 8, 9, 12, 20, 32, 43, 790] {
                for labels in [true, false] {
                    let first = RadialLayout(side: side, total: count, showsLabels: labels)
                    var seen = [Int]()
                    for page in 0..<first.pageCount {
                        let layout = RadialLayout(side: side, total: count, page: page, showsLabels: labels)
                        XCTAssertEqual(layout.bands.flatMap { Array($0.indices) }, Array(layout.range))
                        for index in layout.range {
                            let point = try XCTUnwrap(layout.iconPoint(index))
                            XCTAssertEqual(layout.hit(at: point), index)
                        }
                        seen += Array(layout.range)
                    }
                    XCTAssertEqual(seen, Array(0..<count))
                }
            }
        }
    }

    func testDisplayEdgesAndDeformedRimAreRespected() {
        let display = CGRect(x: -1200, y: 35, width: 1200, height: 480)
        let frame = RadialLayout.panelFrame(at: CGPoint(x: -1201, y: 36), visible: display, size: 520)
        XCTAssertTrue(display.contains(frame))
        let layout = RadialLayout(side: 360, total: 8)
        let point = layout.point(0, radius: 1.05)
        XCTAssertNil(layout.hit(at: point))
        XCTAssertEqual(layout.hit(at: point, outerRadius: { _ in 1.12 }), 0)
        XCTAssertNil(layout.hit(at: layout.center, outerRadius: { _ in 1.12 }))
    }

    @MainActor func testReleaseSelectsOnlyAfterAimingAndPagingClearsIt() throws {
        let model = AppList(AppInventory.examples(35), settings: Settings(), side: 360, simulated: true)
        let layout = model.layout
        let firstApp = try XCTUnwrap(layout.iconPoint(0))
        model.pointer(firstApp)
        XCTAssertNil(model.appAt(firstApp, release: true))
        let nextIcon = try XCTUnwrap(layout.iconPoint(2))
        model.pointer(nextIcon)
        XCTAssertEqual(model.appAt(nextIcon, release: true)?.id, "preview-2")
        XCTAssertNil(model.appAt(layout.center, release: true))
        model.turn(1)
        XCTAssertNil(model.selectedApp)
        model.step(1)
        XCTAssertEqual(model.appAt(layout.center, release: true)?.id, "preview-\(model.layout.range.lowerBound)")
    }

    @MainActor func testSearchUpdatesSliceCountAndReachesLaterApps() {
        let model = AppList(AppInventory.examples(28), settings: Settings(), side: 360, simulated: true)
        model.turn(1)
        model.search("books")
        XCTAssertEqual(model.page, 0)
        XCTAssertEqual(model.layout.bands.first?.indices.count, 1)
        XCTAssertEqual(model.items.first?.name, "Books")
        model.search("no matches")
        XCTAssertTrue(model.layout.bands.isEmpty)
        XCTAssertNil(model.selectedApp)
    }
}
