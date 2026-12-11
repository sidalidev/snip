import CoreGraphics
import Foundation

/// Aspect ratios offered for the crop rectangle.
public enum AspectPreset: String, CaseIterable, Identifiable, Sendable {
    case free, original, wide, tall, square, classic

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .free: "Free"
        case .original: "Original"
        case .wide: "16:9"
        case .tall: "9:16"
        case .square: "1:1"
        case .classic: "4:3"
        }
    }

    /// Width over height, or nil for a free rectangle.
    public func ratio(for display: CGSize) -> CGFloat? {
        switch self {
        case .free: nil
        case .original: display.height > 0 ? display.width / display.height : nil
        case .wide: 16.0 / 9.0
        case .tall: 9.0 / 16.0
        case .square: 1
        case .classic: 4.0 / 3.0
        }
    }
}

/// The parts of the crop rectangle that can be dragged.
public enum CropHandle: CaseIterable, Sendable {
    case move, topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    public static let resizers: [CropHandle] = [.topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left]

    var movesLeft: Bool { self == .topLeft || self == .left || self == .bottomLeft }
    var movesRight: Bool { self == .topRight || self == .right || self == .bottomRight }
    var movesTop: Bool { self == .topLeft || self == .top || self == .topRight }
    var movesBottom: Bool { self == .bottomLeft || self == .bottom || self == .bottomRight }
    var isCorner: Bool { (movesLeft || movesRight) && (movesTop || movesBottom) }

    /// Position of the handle on the rectangle, as a fraction of its size (0,0 is top left).
    public var anchor: CGPoint {
        CGPoint(x: movesLeft ? 0 : movesRight ? 1 : 0.5, y: movesTop ? 0 : movesBottom ? 1 : 0.5)
    }
}

/// Crop math, in the pixels of the video as it is displayed (orientation applied, origin top left).
public enum CropGeometry {
    /// The transform that draws the stored (natural) frame upright, with its top left corner at 0,0.
    public static func orientedTransform(natural: CGSize, preferred: CGAffineTransform) -> CGAffineTransform {
        let box = CGRect(origin: .zero, size: natural).applying(preferred)
        return preferred.concatenating(CGAffineTransform(translationX: -box.minX, y: -box.minY))
    }

    /// Size of the video once its preferred transform is applied.
    public static func displaySize(natural: CGSize, preferred: CGAffineTransform) -> CGSize {
        let box = CGRect(origin: .zero, size: natural).applying(preferred)
        return CGSize(width: abs(box.width).rounded(), height: abs(box.height).rounded())
    }

    /// The transform for a layer instruction: orientation first, then the crop origin moved to 0,0.
    public static func cropTransform(natural: CGSize, preferred: CGAffineTransform, crop: CGRect) -> CGAffineTransform {
        orientedTransform(natural: natural, preferred: preferred)
            .concatenating(CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
    }

    /// Whole pixels, even origin and size (encoders want even dimensions), inside the frame.
    public static func evenRect(_ rect: CGRect, in bounds: CGSize) -> CGRect {
        func even(_ v: CGFloat) -> CGFloat { (v / 2).rounded(.down) * 2 }
        let maxW = even(bounds.width), maxH = even(bounds.height)
        var w = min(max(2, even(rect.width.rounded())), maxW)
        var h = min(max(2, even(rect.height.rounded())), maxH)
        var x = max(0, even(rect.minX.rounded()))
        var y = max(0, even(rect.minY.rounded()))
        if x + w > maxW { x = max(0, maxW - w) }
        if y + h > maxH { y = max(0, maxH - h) }
        w = min(w, maxW - x)
        h = min(h, maxH - y)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// The largest rectangle of this ratio inside the frame, centred.
    public static func fitted(ratio: CGFloat?, in bounds: CGSize) -> CGRect {
        guard let ratio, ratio > 0 else { return CGRect(origin: .zero, size: bounds) }
        var w = bounds.width, h = w / ratio
        if h > bounds.height { h = bounds.height; w = h * ratio }
        return CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
    }

    /// The rectangle after dragging `handle` by `delta` (in video pixels) from `start`.
    public static func drag(_ handle: CropHandle, from start: CGRect, by delta: CGSize,
                            ratio: CGFloat?, bounds: CGSize, minSide: CGFloat = 32) -> CGRect {
        let W = bounds.width, H = bounds.height
        let dx = delta.width, dy = delta.height

        if handle == .move {
            return CGRect(x: min(max(0, start.minX + dx), W - start.width),
                          y: min(max(0, start.minY + dy), H - start.height),
                          width: start.width, height: start.height)
        }

        guard let a = ratio, a > 0 else {
            var minX = start.minX, maxX = start.maxX, minY = start.minY, maxY = start.maxY
            if handle.movesLeft { minX = min(max(0, minX + dx), maxX - minSide) }
            if handle.movesRight { maxX = max(min(W, maxX + dx), minX + minSide) }
            if handle.movesTop { minY = min(max(0, minY + dy), maxY - minSide) }
            if handle.movesBottom { maxY = max(min(H, maxY + dy), minY + minSide) }
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }

        let minW = max(minSide, minSide * a)
        func clampW(_ w: CGFloat, maxW: CGFloat) -> CGFloat { min(max(w, min(minW, maxW)), maxW) }

        if handle.isCorner {
            let ax = handle.movesLeft ? start.maxX : start.minX
            let ay = handle.movesTop ? start.maxY : start.minY
            let wFromX = handle.movesLeft ? start.width - dx : start.width + dx
            let wFromY = (handle.movesTop ? start.height - dy : start.height + dy) * a
            var w = abs(wFromX - start.width) >= abs(wFromY - start.width) ? wFromX : wFromY
            let availW = handle.movesLeft ? ax : W - ax
            let availH = handle.movesTop ? ay : H - ay
            w = clampW(w, maxW: min(availW, availH * a))
            let h = w / a
            return CGRect(x: handle.movesLeft ? ax - w : ax, y: handle.movesTop ? ay - h : ay, width: w, height: h)
        }

        if handle == .left || handle == .right {
            let ax = handle == .left ? start.maxX : start.minX
            let cy = start.midY
            let availW = handle == .left ? ax : W - ax
            let availH = 2 * min(cy, H - cy)
            let w = clampW(handle == .left ? start.width - dx : start.width + dx, maxW: min(availW, availH * a))
            let h = w / a
            return CGRect(x: handle == .left ? ax - w : ax, y: cy - h / 2, width: w, height: h)
        }

        // top or bottom
        let ay = handle == .top ? start.maxY : start.minY
        let cx = start.midX
        let availH = handle == .top ? ay : H - ay
        let availW = 2 * min(cx, W - cx)
        let proposedH = handle == .top ? start.height - dy : start.height + dy
        let w = clampW(proposedH * a, maxW: min(availW, availH * a))
        let h = w / a
        return CGRect(x: cx - w / 2, y: handle == .top ? ay - h : ay, width: w, height: h)
    }
}
