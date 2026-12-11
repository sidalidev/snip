import CoreGraphics
import XCTest
@testable import SnipCore

final class CropGeometryTests: XCTestCase {
    func testPortraitIPhoneOrientation() {
        // An iPhone portrait video: stored 1920x1080, rotated 90 degrees for display.
        let natural = CGSize(width: 1920, height: 1080)
        let rotate = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0)
        XCTAssertEqual(CropGeometry.displaySize(natural: natural, preferred: rotate), CGSize(width: 1080, height: 1920))
        let t = CropGeometry.orientedTransform(natural: natural, preferred: rotate)
        let box = CGRect(origin: .zero, size: natural).applying(t)
        XCTAssertEqual(box, CGRect(x: 0, y: 0, width: 1080, height: 1920))
        // Same rotation without translation still lands at 0,0.
        let bare = CGAffineTransform(rotationAngle: .pi / 2)
        let box2 = CGRect(origin: .zero, size: natural).applying(CropGeometry.orientedTransform(natural: natural, preferred: bare))
        XCTAssertEqual(box2.minX, 0, accuracy: 0.001)
        XCTAssertEqual(box2.minY, 0, accuracy: 0.001)
        // Crop: the crop origin moves to 0,0.
        let crop = CGRect(x: 100, y: 200, width: 600, height: 800)
        let moved = CGRect(origin: .zero, size: natural).applying(CropGeometry.cropTransform(natural: natural, preferred: rotate, crop: crop))
        XCTAssertEqual(moved.origin, CGPoint(x: -100, y: -200))
    }

    func testEvenRectStaysInside() {
        let r = CropGeometry.evenRect(CGRect(x: 1001, y: 3, width: 1001, height: 601), in: CGSize(width: 1920, height: 1080))
        XCTAssertEqual(r.width.truncatingRemainder(dividingBy: 2), 0)
        XCTAssertEqual(r.height.truncatingRemainder(dividingBy: 2), 0)
        XCTAssertLessThanOrEqual(r.maxX, 1920)
        let odd = CropGeometry.evenRect(CGRect(x: 0, y: 0, width: 1081, height: 1921), in: CGSize(width: 1081, height: 1921))
        XCTAssertEqual(odd.size, CGSize(width: 1080, height: 1920))
    }

    func testAspectLockedDragKeepsRatioAndBounds() {
        let bounds = CGSize(width: 1920, height: 1080)
        let start = CropGeometry.fitted(ratio: 1, in: bounds)
        XCTAssertEqual(start.size, CGSize(width: 1080, height: 1080))
        for handle in CropHandle.resizers {
            for delta in [CGSize(width: 300, height: 300), CGSize(width: -300, height: -200), CGSize(width: 5000, height: -5000)] {
                let r = CropGeometry.drag(handle, from: start, by: delta, ratio: 1, bounds: bounds)
                XCTAssertEqual(r.width, r.height, accuracy: 0.001, "\(handle) \(delta)")
                XCTAssertGreaterThanOrEqual(r.minX, -0.001); XCTAssertGreaterThanOrEqual(r.minY, -0.001)
                XCTAssertLessThanOrEqual(r.maxX, 1920.001); XCTAssertLessThanOrEqual(r.maxY, 1080.001)
            }
        }
    }

    func testFreeDragAndMove() {
        let bounds = CGSize(width: 1920, height: 1080)
        let start = CGRect(x: 100, y: 100, width: 800, height: 400)
        let r = CropGeometry.drag(.bottomRight, from: start, by: CGSize(width: 50, height: 20), ratio: nil, bounds: bounds)
        XCTAssertEqual(r, CGRect(x: 100, y: 100, width: 850, height: 420))
        let m = CropGeometry.drag(.move, from: start, by: CGSize(width: 5000, height: -5000), ratio: nil, bounds: bounds)
        XCTAssertEqual(m, CGRect(x: 1120, y: 0, width: 800, height: 400))
    }

    func testOutputNames() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("snip-names-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("Holiday.MOV")
        XCTAssertEqual(ExportJob.destination(for: source, cropping: false).lastPathComponent, "Holiday (snip).mov")
        XCTAssertEqual(ExportJob.destination(for: source, cropping: true).lastPathComponent, "Holiday (snip).mp4")
        FileManager.default.createFile(atPath: folder.appendingPathComponent("Holiday (snip).mov").path, contents: Data())
        XCTAssertEqual(ExportJob.destination(for: source, cropping: false).lastPathComponent, "Holiday (snip 2).mov")
    }
}
