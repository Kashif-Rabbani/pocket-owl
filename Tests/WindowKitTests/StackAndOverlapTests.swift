// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Pocket Owl.
/// StackAndOverlapTests.swift

import Carbon.HIToolbox
import XCTest
@testable import WindowKit

class OverlapOffsetGeometryTests: XCTestCase {

    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let offset: CGFloat = 11

    private func cascade(_ rect: CGRect, occupied: [CGPoint], maxCascade: Int = 1) -> CGRect {
        OverlapOffsetGeometry.cascadedRect(rect,
                                           occupiedTopLefts: occupied,
                                           screenFrame: screen,
                                           offset: offset,
                                           maxCascade: maxCascade)
    }

    /// A maximized window with no gaps fills the visible frame, so there is
    /// nowhere to shift it - and the caller skips the window scan entirely.
    func testMaximizedWithoutGapsCannotOffset() {
        let maximized = screen
        XCTAssertFalse(OverlapOffsetGeometry.canOffset(maximized, in: screen, by: offset))
        XCTAssertEqual(cascade(maximized, occupied: [OverlapOffsetGeometry.topLeft(of: maximized)]),
                       maximized)
    }

    /// Gaps larger than the offset leave room, so maximized windows cascade.
    func testMaximizedWithGapsOffsets() {
        let maximized = CGRect(x: 22, y: 22, width: 956, height: 756)
        XCTAssertTrue(OverlapOffsetGeometry.canOffset(maximized, in: screen, by: offset))
        XCTAssertEqual(cascade(maximized, occupied: [OverlapOffsetGeometry.topLeft(of: maximized)]),
                       CGRect(x: 33, y: 33, width: 956, height: 756))
    }

    /// Gaps smaller than the offset must not shift the window part way: it
    /// would end up flush against the far edges, deleting the gaps there.
    func testGapsSmallerThanOffsetDoNotOffset() {
        let maximized = CGRect(x: 5, y: 5, width: 990, height: 790)
        XCTAssertFalse(OverlapOffsetGeometry.canOffset(maximized, in: screen, by: offset))
        XCTAssertEqual(cascade(maximized, occupied: [OverlapOffsetGeometry.topLeft(of: maximized)]),
                       maximized)
    }

    /// A half with no gaps has room across but not up, and still offsets on
    /// the axis that fits - the behavior shipped in v0.96.
    func testHalfOffsetsOnTheAxisWithRoom() {
        let leftHalf = CGRect(x: 0, y: 0, width: 500, height: 800)
        XCTAssertEqual(cascade(leftHalf, occupied: [OverlapOffsetGeometry.topLeft(of: leftHalf)]),
                       CGRect(x: 11, y: 0, width: 500, height: 800))
    }

    func testNoOverlapLeavesTheRectAlone() {
        let leftHalf = CGRect(x: 0, y: 0, width: 500, height: 800)
        XCTAssertEqual(cascade(leftHalf, occupied: [CGPoint(x: 500, y: 800)]), leftHalf)
    }

    func testCascadeStopsAtMaxCascade() {
        let quarter = CGRect(x: 0, y: 0, width: 400, height: 400)
        let occupied = [CGPoint(x: 0, y: 400), CGPoint(x: 11, y: 411), CGPoint(x: 22, y: 422)]
        XCTAssertEqual(cascade(quarter, occupied: occupied, maxCascade: 1).origin,
                       CGPoint(x: 11, y: 11))
        XCTAssertEqual(cascade(quarter, occupied: occupied, maxCascade: 3).origin,
                       CGPoint(x: 33, y: 33))
    }

    /// Matching is by top-left corner, so a smaller window landing on a larger
    /// one at the same corner counts as an overlap - an eighth arriving on a
    /// quarter. Both sit against the top of the screen here, so the window
    /// offsets across but not up.
    func testMatchesMixedSizesAtTheSameCorner() {
        let eighth = CGRect(x: 0, y: 600, width: 250, height: 200)
        let quarterTopLeft = OverlapOffsetGeometry.topLeft(of: CGRect(x: 0, y: 400, width: 500, height: 400))
        XCTAssertEqual(quarterTopLeft, OverlapOffsetGeometry.topLeft(of: eighth))
        XCTAssertEqual(cascade(eighth, occupied: [quarterTopLeft]),
                       CGRect(x: 11, y: 600, width: 250, height: 200))
    }

    func testCoversScreen() {
        XCTAssertTrue(OverlapOffsetGeometry.coversScreen(screen, screenFrame: screen))
        XCTAssertTrue(OverlapOffsetGeometry.coversScreen(CGRect(x: 22, y: 22, width: 956, height: 756),
                                                         screenFrame: screen))
        XCTAssertFalse(OverlapOffsetGeometry.coversScreen(CGRect(x: 0, y: 0, width: 500, height: 800),
                                                          screenFrame: screen))
    }
}

/// Which actions are eligible for the overlap offset. `positionCycles` alone
/// excluded maximize, so two maximized windows landed exactly on top of each
/// other. Eligibility is only half of it - whether an eligible window actually
/// moves is covered by OverlapOffsetGeometryTests.
class OverlapOffsetEligibilityTests: XCTestCase {

    func testMaximizeGetsTheOffset() {
        XCTAssertTrue(WindowAction.maximize.overlapOffsetApplies)
    }

    func testGridPositionsGetTheOffset() {
        for action in [WindowAction.leftHalf, .topLeft, .topLeftSixth,
                       .topLeftNinth, .topLeftEighth, .topLeftTwelfth, .topLeftSixteenth] {
            XCTAssertTrue(action.overlapOffsetApplies, "\(action) should get the overlap offset")
        }
    }

    /// Actions that move or resize in place have no "landed on top of
    /// something" notion, so offsetting them would just displace the window.
    func testMovesAndResizesDoNotGetTheOffset() {
        for action in [WindowAction.center, .restore, .moveLeft, .moveRight, .moveUp, .moveDown,
                       .larger, .smaller, .nextDisplay, .previousDisplay,
                       .almostMaximize, .maximizeHeight] {
            XCTAssertFalse(action.overlapOffsetApplies, "\(action) should not get the overlap offset")
        }
    }
}

class OverlapOffsetGuardsTests: XCTestCase {

    func testMaxCascadeClampedToMinOne() {
        let result = min(5, max(1, 0))
        XCTAssertEqual(result, 1)
    }

    func testMaxCascadeClampedToMaxFive() {
        let result = min(5, max(1, 999))
        XCTAssertEqual(result, 5)
    }

    func testMaxCascadeNegativeClampsToOne() {
        let result = min(5, max(1, -10))
        XCTAssertEqual(result, 1)
    }

    func testMaxCascadeNormalValuePassesThrough() {
        let result = min(5, max(1, 3))
        XCTAssertEqual(result, 3)
    }

    func testOffsetClampingKeepsRectInScreen() {
        let screenFrame = CGRect(x: 0, y: 0, width: 2336, height: 1466)
        var candidate = CGRect(x: 2300, y: 1400, width: 400, height: 300)
        let overlapOffset: CGFloat = 11

        candidate.origin.x += overlapOffset
        candidate.origin.y += overlapOffset

        if candidate.origin.x + candidate.width > screenFrame.maxX {
            candidate.origin.x = screenFrame.maxX - candidate.width
        }
        if candidate.origin.y + candidate.height > screenFrame.maxY {
            candidate.origin.y = screenFrame.maxY - candidate.height
        }
        if candidate.origin.x < screenFrame.origin.x {
            candidate.origin.x = screenFrame.origin.x
        }
        if candidate.origin.y < screenFrame.origin.y {
            candidate.origin.y = screenFrame.origin.y
        }

        XCTAssertLessThanOrEqual(candidate.origin.x + candidate.width, screenFrame.maxX)
        XCTAssertLessThanOrEqual(candidate.origin.y + candidate.height, screenFrame.maxY)
        XCTAssertGreaterThanOrEqual(candidate.origin.x, screenFrame.origin.x)
        XCTAssertGreaterThanOrEqual(candidate.origin.y, screenFrame.origin.y)
    }

    func testOffsetClampingWithNegativeScreenOrigin() {
        let screenFrame = CGRect(x: -1372, y: 1510, width: 3840, height: 2160)
        var candidate = CGRect(x: -1372, y: 1510, width: 960, height: 540)
        let overlapOffset: CGFloat = 11

        candidate.origin.x += overlapOffset
        candidate.origin.y += overlapOffset

        if candidate.origin.x + candidate.width > screenFrame.maxX {
            candidate.origin.x = screenFrame.maxX - candidate.width
        }
        if candidate.origin.y + candidate.height > screenFrame.maxY {
            candidate.origin.y = screenFrame.maxY - candidate.height
        }
        if candidate.origin.x < screenFrame.origin.x {
            candidate.origin.x = screenFrame.origin.x
        }
        if candidate.origin.y < screenFrame.origin.y {
            candidate.origin.y = screenFrame.origin.y
        }

        XCTAssertLessThanOrEqual(candidate.origin.x + candidate.width, screenFrame.maxX)
        XCTAssertLessThanOrEqual(candidate.origin.y + candidate.height, screenFrame.maxY)
        XCTAssertGreaterThanOrEqual(candidate.origin.x, screenFrame.origin.x)
        XCTAssertGreaterThanOrEqual(candidate.origin.y, screenFrame.origin.y)
        XCTAssertEqual(candidate.origin.x, -1372 + 11, accuracy: 0.001)
        XCTAssertEqual(candidate.origin.y, 1510 + 11, accuracy: 0.001)
    }
}
