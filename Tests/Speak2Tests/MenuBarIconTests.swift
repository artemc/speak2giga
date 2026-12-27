import AppKit
import XCTest
@testable import Speak2

final class MenuBarIconTests: XCTestCase {

    func testOnlyTheIdleIconIsATemplate() {
        XCTAssertTrue(MenuBarIcon.image().isTemplate)
        XCTAssertFalse(MenuBarIcon.image(color: .red).isTemplate)
    }

    /// The sun is cut by two waves, right side up.
    func testSunIsCutByTwoWaves() throws {
        let side = 72  // 4 pixels per grid unit
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        MenuBarIcon.image().draw(in: NSRect(x: 0, y: 0, width: side, height: side))

        // Rows are counted from the top
        func isFilled(_ x: Int, _ y: Int) -> Bool { (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 }
        XCTAssertTrue(isFilled(36, 20), "sun")
        XCTAssertFalse(isFilled(36, 40), "first wave")
        XCTAssertTrue(isFilled(36, 47), "between the waves")
        XCTAssertFalse(isFilled(36, 54), "second wave")
        XCTAssertTrue(isFilled(36, 62), "bottom of the sun")
        XCTAssertFalse(isFilled(30, 36), "crest")
        XCTAssertTrue(isFilled(42, 36), "above a trough")
        XCTAssertFalse(isFilled(42, 44), "trough")
        XCTAssertFalse(isFilled(2, 2), "corner")
    }
}
