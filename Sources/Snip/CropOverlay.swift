import AVFoundation
import SnipCore
import SwiftUI

/// The crop rectangle drawn over the picture. The model keeps it in video pixels
/// (orientation applied), so it is mapped to the aspect-fit rectangle of the player here.
struct CropOverlay: View {
    @Bindable var model: AppModel
    let display: CGSize
    @State private var dragStart: CGRect?

    var body: some View {
        GeometryReader { geo in
            let fit = AVMakeRect(aspectRatio: display, insideRect: CGRect(origin: .zero, size: geo.size))
            let scale = fit.width / max(display.width, 1)
            let r = CGRect(x: fit.minX + model.crop.minX * scale, y: fit.minY + model.crop.minY * scale,
                           width: model.crop.width * scale, height: model.crop.height * scale)

            ZStack(alignment: .topLeading) {
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: geo.size))
                    p.addRect(r)
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                Path { p in
                    for i in 1...2 {
                        let x = r.minX + r.width * CGFloat(i) / 3
                        let y = r.minY + r.height * CGFloat(i) / 3
                        p.move(to: CGPoint(x: x, y: r.minY)); p.addLine(to: CGPoint(x: x, y: r.maxY))
                        p.move(to: CGPoint(x: r.minX, y: y)); p.addLine(to: CGPoint(x: r.maxX, y: y))
                    }
                }
                .stroke(Color.white.opacity(0.35), lineWidth: 0.5)
                .allowsHitTesting(false)

                Rectangle()
                    .strokeBorder(Color.white, lineWidth: 1.5)
                    .contentShape(Rectangle())
                    .frame(width: r.width, height: r.height)
                    .position(x: r.midX, y: r.midY)
                    .gesture(drag(.move, scale: scale))
                    .onHover { inside in inside ? NSCursor.openHand.push() : NSCursor.pop() }

                ForEach(CropHandle.resizers, id: \.self) { handle in
                    HandleShape(handle: handle)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                        .position(handlePoint(handle, in: r))
                        .gesture(drag(handle, scale: scale))
                }

                Text(verbatim: "\(Int(model.outputSize.width)) × \(Int(model.outputSize.height))")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.black.opacity(0.6), in: Capsule())
                    .position(x: r.midX, y: min(geo.size.height - 14, r.maxY + 16))
                    .allowsHitTesting(false)
            }
        }
    }

    /// Handles sit just inside the rectangle so they never fall off the player.
    private func handlePoint(_ handle: CropHandle, in r: CGRect) -> CGPoint {
        let inset: CGFloat = 11
        let a = handle.anchor
        let x = a.x == 0 ? r.minX + inset : a.x == 1 ? r.maxX - inset : r.midX
        let y = a.y == 0 ? r.minY + inset : a.y == 1 ? r.maxY - inset : r.midY
        return CGPoint(x: x, y: y)
    }

    private func drag(_ handle: CropHandle, scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if dragStart == nil { dragStart = model.crop }
                guard let start = dragStart, scale > 0 else { return }
                let delta = CGSize(width: value.translation.width / scale, height: value.translation.height / scale)
                model.crop = CropGeometry.drag(handle, from: start, by: delta, ratio: model.aspectRatio,
                                               bounds: display, minSide: max(32, display.width / 40))
            }
            .onEnded { _ in dragStart = nil }
    }
}

/// An L for corners, a short bar for edges, drawn inside a square frame.
private struct HandleShape: Shape {
    let handle: CropHandle

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let a = handle.anchor
        // Corner point of the crop rectangle, relative to this frame (handles are inset by 11 of 13).
        let cx = a.x == 0 ? rect.minX + 2 : a.x == 1 ? rect.maxX - 2 : rect.midX
        let cy = a.y == 0 ? rect.minY + 2 : a.y == 1 ? rect.maxY - 2 : rect.midY
        let len: CGFloat = 14
        if a.x != 0.5 && a.y != 0.5 {
            let dx: CGFloat = a.x == 0 ? 1 : -1, dy: CGFloat = a.y == 0 ? 1 : -1
            p.move(to: CGPoint(x: cx + dx * len, y: cy))
            p.addLine(to: CGPoint(x: cx, y: cy))
            p.addLine(to: CGPoint(x: cx, y: cy + dy * len))
        } else if a.x == 0.5 {
            p.move(to: CGPoint(x: cx - len / 2 - 2, y: cy)); p.addLine(to: CGPoint(x: cx + len / 2 + 2, y: cy))
        } else {
            p.move(to: CGPoint(x: cx, y: cy - len / 2 - 2)); p.addLine(to: CGPoint(x: cx, y: cy + len / 2 + 2))
        }
        return p
    }
}
