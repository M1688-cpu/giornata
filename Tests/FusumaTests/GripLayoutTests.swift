import CoreGraphics
import Testing
@testable import Fusuma

@Suite("GripLayout")
struct GripLayoutTests {
    let tile = CGRect(x: 100, y: 40, width: 600, height: 400)

    private func fronts(_ count: Int, front: Int = 0) -> [Bool] { (0..<count).map { $0 == front } }

    @Test func frontBubbleIsLarger() {
        let front = GripLayout.bubbleSize(isFront: true)
        let back = GripLayout.bubbleSize(isFront: false)
        #expect(front.width > back.width)
        #expect(front.height > back.height)
        #expect(front.width > front.height)
        #expect(back.width > back.height)
    }

    @Test func frontIconIsLarger() {
        #expect(GripLayout.iconSize(isFront: true) > GripLayout.iconSize(isFront: false))
        #expect(GripLayout.iconSize(isFront: false) == 18)
    }

    @Test func collapsedSitsInGapCenter() {
        let rect = GripLayout.collapsedRect(tile: tile, count: 3, gap: 12)
        #expect(rect.midX == tile.midX)
        #expect(rect.midY == tile.minY - 6)
    }

    @Test func collapsedUsesMinimumGapWhenGapIsZero() {
        let rect = GripLayout.collapsedRect(tile: tile, count: 2, gap: 0)
        #expect(rect.midY == tile.minY - GripLayout.minimumGap / 2)
    }

    @Test func collapsedFitsAllBubbles() {
        let rect = GripLayout.collapsedRect(tile: tile, count: 4, gap: 8)
        let bubbles = GripLayout.bubbleSize(isFront: true).width
            + 3 * GripLayout.bubbleSize(isFront: false).width
            + 3 * GripLayout.bubbleSpacing
        #expect(rect.width >= bubbles + 2 * GripLayout.hoverMargin)
    }

    @Test func iconBarWidthCountsOneLargeIcon() {
        let width = GripLayout.iconBarWidth(count: 3)
        let icons = GripLayout.iconSize(isFront: true) + 2 * GripLayout.iconSize(isFront: false)
        #expect(width == icons + 2 * GripLayout.iconSpacing + 2 * GripLayout.barPadding)
    }

    @Test(arguments: [2, 3, 6], [0.0, 8.0, 24.0])
    func expandedGrowsDownFromCollapsed(count: Int, gap: Double) {
        let collapsed = GripLayout.collapsedRect(tile: tile, count: count, gap: CGFloat(gap))
        let expanded = GripLayout.expandedRect(tile: tile, count: count, gap: CGFloat(gap))
        #expect(expanded.contains(collapsed))
        #expect(expanded.midX == tile.midX)
        #expect(expanded.minY == collapsed.minY)
        #expect(expanded.maxY > collapsed.maxY)
        #expect(expanded.height == GripLayout.expandedHeight)
    }

    @Test(arguments: [2, 3, 6], [0.0, 8.0, 24.0])
    func geometryLeavesShadowRoom(count: Int, gap: Double) {
        let geo = GripLayout.Geometry(tile: tile, gap: CGFloat(gap), fronts: fronts(count))
        let bounds = CGRect(origin: .zero, size: geo.panel.size)
        let room = bounds.insetBy(dx: GripLayout.shadowMargin, dy: GripLayout.shadowMargin)
        #expect(room.contains(geo.bar))
        #expect(room.contains(geo.collapsedHover))
        #expect(geo.bar.contains(geo.collapsedHover))
    }

    @Test func geometryLocalRectsMatchGlobalLayout() {
        let geo = GripLayout.Geometry(tile: tile, gap: 12, fronts: fronts(3))
        let bar = geo.bar.offsetBy(dx: geo.panel.minX, dy: geo.panel.minY)
        let expanded = GripLayout.expandedRect(tile: tile, count: 3, gap: 12)
        #expect(abs(bar.minX - expanded.minX) < 0.001)
        #expect(abs(bar.minY - expanded.minY) < 0.001)
        #expect(bar.size == expanded.size)
    }

    @Test func bubblesAreCenteredRowWithLargeFront() {
        let geo = GripLayout.Geometry(tile: tile, gap: 12, fronts: fronts(3, front: 1))
        #expect(geo.bubbles.count == 3)
        #expect(geo.bubbles[1].size == GripLayout.bubbleSize(isFront: true))
        #expect(geo.bubbles[0].size == GripLayout.bubbleSize(isFront: false))
        #expect(geo.bubbles[0].maxX < geo.bubbles[1].minX)
        #expect(geo.bubbles[1].maxX < geo.bubbles[2].minX)
        let rowMid = (geo.bubbles[0].minX + geo.bubbles[2].maxX) / 2
        #expect(abs(rowMid - geo.collapsedHover.midX) < 0.001)
        for bubble in geo.bubbles {
            #expect(abs(bubble.midY - geo.collapsedHover.midY) < 0.001)
        }
    }

    @Test(arguments: [0, 1, 2])
    func iconCentersInsideBarInOrder(front: Int) {
        let geo = GripLayout.Geometry(tile: tile, gap: 8, fronts: fronts(3, front: front))
        #expect(geo.iconCenters.count == 3)
        for (i, center) in geo.iconCenters.enumerated() {
            let half = GripLayout.iconSize(isFront: i == front) / 2
            #expect(center.x - half >= geo.bar.minX + GripLayout.barPadding - 0.001)
            #expect(center.x + half <= geo.bar.maxX - GripLayout.barPadding + 0.001)
            #expect(center.y == geo.bar.midY)
        }
        #expect(geo.iconCenters[0].x < geo.iconCenters[1].x)
        #expect(geo.iconCenters[1].x < geo.iconCenters[2].x)
    }
}
