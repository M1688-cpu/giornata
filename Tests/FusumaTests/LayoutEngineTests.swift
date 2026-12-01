import CoreGraphics
import Testing
@testable import Fusuma

@Suite("LayoutEngine")
struct LayoutEngineTests {
    // 横屏 1000x600，无间距，便于手算。
    let wide = CGRect(x: 0, y: 0, width: 1000, height: 600)
    let tall = CGRect(x: 0, y: 0, width: 600, height: 1000)

    func frames(_ kind: LayoutKind, _ n: Int, in rect: CGRect? = nil,
                ratio: CGFloat = 0.5, gap: CGFloat = 0) -> [CGRect] {
        LayoutEngine.frames(kind: kind, count: n, in: rect ?? wide, mainRatio: ratio, gap: gap)
    }

    @Test func zeroWindowsGivesNoFrames() {
        for kind in LayoutKind.allCases { #expect(frames(kind, 0).isEmpty) }
    }

    @Test func singleWindowFillsScreenInEveryLayout() {
        for kind in LayoutKind.allCases { #expect(frames(kind, 1) == [wide]) }
    }

    @Test func columnsSplitWidthEqually() {
        #expect(frames(.columns, 4) == [
            CGRect(x: 0, y: 0, width: 250, height: 600),
            CGRect(x: 250, y: 0, width: 250, height: 600),
            CGRect(x: 500, y: 0, width: 250, height: 600),
            CGRect(x: 750, y: 0, width: 250, height: 600),
        ])
    }

    @Test func rowsSplitHeightEqually() {
        #expect(frames(.rows, 3) == [
            CGRect(x: 0, y: 0, width: 1000, height: 200),
            CGRect(x: 0, y: 200, width: 1000, height: 200),
            CGRect(x: 0, y: 400, width: 1000, height: 200),
        ])
    }

    @Test func sideKeepsMainLeftAndStacksTheRestInOneColumn() {
        #expect(frames(.side, 4, ratio: 0.6) == [
            CGRect(x: 0, y: 0, width: 600, height: 600),
            CGRect(x: 600, y: 0, width: 400, height: 200),
            CGRect(x: 600, y: 200, width: 400, height: 200),
            CGRect(x: 600, y: 400, width: 400, height: 200),
        ])
    }

    @Test func gridThreeIsOneBigTwoBeside() {
        #expect(frames(.grid, 3) == [
            CGRect(x: 0, y: 0, width: 500, height: 600),
            CGRect(x: 500, y: 0, width: 500, height: 300),
            CGRect(x: 500, y: 300, width: 500, height: 300),
        ])
    }

    @Test func gridFourIsTwoByTwo() {
        #expect(frames(.grid, 4) == [
            CGRect(x: 0, y: 0, width: 500, height: 300),
            CGRect(x: 0, y: 300, width: 500, height: 300),
            CGRect(x: 500, y: 0, width: 500, height: 300),
            CGRect(x: 500, y: 300, width: 500, height: 300),
        ])
    }

    @Test func gridFiveIsTwoBigThreeBeside() {
        let f = frames(.grid, 5)
        #expect(f.count == 5)
        #expect(f[0] == CGRect(x: 0, y: 0, width: 500, height: 300))
        #expect(f[1] == CGRect(x: 0, y: 300, width: 500, height: 300))
        #expect(f[2] == CGRect(x: 500, y: 0, width: 500, height: 200))
        #expect(f[4] == CGRect(x: 500, y: 400, width: 500, height: 200))
    }

    @Test func portraitScreenTransposesGridToBigTopTwoBelow() {
        #expect(frames(.grid, 3, in: tall) == [
            CGRect(x: 0, y: 0, width: 600, height: 500),
            CGRect(x: 0, y: 500, width: 300, height: 500),
            CGRect(x: 300, y: 500, width: 300, height: 500),
        ])
    }

    @Test func gapsSurroundAndSeparateTiles() {
        let f = frames(.columns, 2, gap: 10)
        #expect(f == [
            CGRect(x: 10, y: 10, width: 485, height: 580),
            CGRect(x: 505, y: 10, width: 485, height: 580),
        ])
    }

    @Test func roundingNeverLeavesSlackOrOverlap() {
        let rect = CGRect(x: 3, y: 25, width: 1001, height: 707)
        for kind in LayoutKind.allCases {
            for n in 1...7 {
                let f = LayoutEngine.frames(kind: kind, count: n, in: rect, mainRatio: 0.6, gap: 7)
                #expect(f.count == n)
                for r in f {
                    #expect(r.minX.rounded() == r.minX && r.width.rounded() == r.width)
                    #expect(rect.insetBy(dx: 7, dy: 7).contains(r))
                }
                for i in f.indices { for j in f.indices where i < j {
                    #expect(!f[i].intersects(f[j]), "\(kind) n=\(n) tiles \(i),\(j) overlap")
                } }
            }
        }
    }

    @Test func capacityRespectsMinimumTileSize() {
        let min = CGSize(width: 300, height: 200)
        #expect(LayoutEngine.maxTiles(kind: .columns, in: wide, minTileSize: min) == 3)
        #expect(LayoutEngine.maxTiles(kind: .rows, in: wide, minTileSize: min) == 3)
        #expect(LayoutEngine.maxTiles(kind: .side, in: wide, minTileSize: min) == 4)
        #expect(LayoutEngine.maxTiles(kind: .grid, in: wide, minTileSize: min) == 6)
        #expect(LayoutEngine.maxTiles(kind: .columns, in: CGRect(x: 0, y: 0, width: 100, height: 100),
                                      minTileSize: min) == 1)
    }

    @Test func neighborsInGrid() {
        let f = frames(.grid, 3)          // 0 左大；1 右上；2 右下
        #expect(LayoutEngine.neighbor(of: 0, .right, in: f) == 1)
        #expect(LayoutEngine.neighbor(of: 2, .left, in: f) == 0)
        #expect(LayoutEngine.neighbor(of: 1, .down, in: f) == 2)
        #expect(LayoutEngine.neighbor(of: 2, .up, in: f) == 1)
        #expect(LayoutEngine.neighbor(of: 0, .left, in: f) == nil)
        #expect(LayoutEngine.neighbor(of: 0, .up, in: f) == nil)
    }

    @Test func tileIndexAtPoint() {
        let f = frames(.columns, 3)
        #expect(LayoutEngine.tileIndex(at: CGPoint(x: 10, y: 10), in: f) == 0)
        #expect(LayoutEngine.tileIndex(at: CGPoint(x: 990, y: 590), in: f) == 2)
        #expect(LayoutEngine.tileIndex(at: CGPoint(x: 2000, y: 10), in: f) == nil)
    }
}
