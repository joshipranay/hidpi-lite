import CoreGraphics

/// Where the external screen sits relative to the MacBook's built-in screen,
/// stored in a size-independent way so it survives switching presets
/// (a "looks like 1920×1080" screen is smaller than a native 2560×1440 one).
struct Arrangement: Codable, Equatable, CustomStringConvertible {
    enum Side: String, Codable { case above, below, left, right }
    var side: Side
    /// Centre-to-centre offset along the shared edge, in points.
    var offset: Double
    /// Whether the external screen has the menu bar (is the main display).
    var externalIsMain: Bool

    var description: String {
        "\(side.rawValue) of built-in, offset \(Int(offset)), menu bar on \(externalIsMain ? "external" : "built-in")"
    }

    /// Reads the relation of `ext` to the built-in screen `ref` (global coordinates, y grows down).
    static func capture(ext: CGRect, ref: CGRect, externalIsMain: Bool) -> Arrangement {
        let gaps: [(Side, CGFloat)] = [
            (.above, ref.minY - ext.maxY), (.below, ext.minY - ref.maxY),
            (.left, ref.minX - ext.maxX), (.right, ext.minX - ref.maxX),
        ]
        let side = gaps.max { $0.1 < $1.1 }!.0
        let offset = (side == .above || side == .below) ? ext.midX - ref.midX : ext.midY - ref.midY
        return Arrangement(side: side, offset: Double(offset), externalIsMain: externalIsMain)
    }

    /// Where an external screen of `size` should go next to `ref` (touching, never overlapping).
    func place(size: CGSize, ref: CGRect) -> CGPoint {
        let w = size.width, h = size.height, o = CGFloat(offset)
        func clampX(_ x: CGFloat) -> CGFloat { min(max(x, ref.minX - w + 1), ref.maxX - 1) }
        func clampY(_ y: CGFloat) -> CGFloat { min(max(y, ref.minY - h + 1), ref.maxY - 1) }
        switch side {
        case .above: return CGPoint(x: clampX(ref.midX + o - w / 2).rounded(), y: ref.minY - h)
        case .below: return CGPoint(x: clampX(ref.midX + o - w / 2).rounded(), y: ref.maxY)
        case .left:  return CGPoint(x: ref.minX - w, y: clampY(ref.midY + o - h / 2).rounded())
        case .right: return CGPoint(x: ref.maxX, y: clampY(ref.midY + o - h / 2).rounded())
        }
    }

    func approximatelyEquals(_ other: Arrangement) -> Bool {
        side == other.side && externalIsMain == other.externalIsMain && abs(offset - other.offset) < 2
    }
}
