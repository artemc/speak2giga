import AppKit

/// The app's mark for the menu bar: a setting sun cut by two waves, the same shape as in the app icon.
enum MenuBarIcon {
    /// Smaller than the 18 pt the menu bar allows, so the solid shape doesn't outweigh its neighbours.
    static let size: CGFloat = 16

    /// The shape is drawn on this grid, y pointing down.
    private static let grid: CGFloat = 18

    /// - Parameter color: `nil` makes a template image, which macOS colors to suit the menu bar.
    static func image(color: NSColor? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: rect.width / grid, y: rect.height / grid)

            // The waves are erased from the sun inside a layer, so nothing behind the icon is erased with them
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.setFillColor((color ?? .black).cgColor)
            context.fillEllipse(in: CGRect(x: 1.7, y: 1.7, width: 14.6, height: 14.6))
            context.setBlendMode(.clear)
            context.setLineWidth(1.3)
            context.addPath(wave(y: 10))
            context.addPath(wave(y: 13.4))
            context.strokePath()
            context.endTransparencyLayer()
            return true
        }
        image.isTemplate = color == nil
        return image
    }

    /// Crests and troughs in turn, each 3 units wide, across the whole grid.
    private static func wave(y: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: y))
        for index in 0..<6 {
            let x = CGFloat(index) * 3
            let bend: CGFloat = index.isMultiple(of: 2) ? -1.9 : 1.9
            path.addQuadCurve(to: CGPoint(x: x + 3, y: y), control: CGPoint(x: x + 1.5, y: y + bend))
        }
        return path
    }
}
