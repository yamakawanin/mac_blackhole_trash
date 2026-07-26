import CoreGraphics

enum ActiveRenderBoundsModel {
    static func sideLength(
        holeRadius: Float,
        diskOuter: Float,
        maximumMassScale: CGFloat = 1.42,
        referenceSide: CGFloat = 600,
        maximumSide: CGFloat
    ) -> CGFloat {
        let radius = referenceSide * CGFloat(max(holeRadius, 0)) * maximumMassScale
        let supportFactor = max(7, CGFloat(max(diskOuter, 0)) * 1.15)
        return min(max(600, ceil(radius * supportFactor * 2 + 96)), maximumSide)
    }

    static func usesFullDisplay(
        activeSide: CGFloat,
        displaySize: CGSize
    ) -> Bool {
        activeSide >= displaySize.width && activeSide >= displaySize.height
    }
}

