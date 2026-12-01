import Testing
@testable import Fusuma

@Suite("ScreenTiling")
struct TilingModelTests {
    func model(capacity: Int = 3, _ windows: [WindowID] = []) -> ScreenTiling {
        var m = ScreenTiling(layout: .grid, capacity: capacity)
        // 依次打开：后开的占主格。
        for w in windows { m.insert(w, focusedTile: nil) }
        return m
    }

    @Test func newWindowTakesMainTileAndOthersShiftDown() {
        let m = model([1, 2, 3])
        #expect(m.fronts == [3, 2, 1])
        #expect(m.tiles.allSatisfy { $0.windows.count == 1 })
    }

    @Test func fullScreenStacksNewWindowOnFocusedTile() {
        var m = model([1, 2, 3])          // tiles: [3] [2] [1]
        m.insert(4, focusedTile: 1)
        #expect(m.tiles.count == 3)
        #expect(m.tiles[1].windows == [2, 4])
        #expect(m.tiles[1].front == 4)
        #expect(m.fronts == [3, 4, 1])
    }

    @Test func fullScreenWithoutFocusStacksOnMainTile() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: nil)
        #expect(m.tiles[0].windows == [3, 4])
    }

    @Test func insertingKnownWindowIsIgnored() {
        var m = model([1, 2])
        m.insert(1, focusedTile: nil)
        #expect(m.allWindows.sorted() == [1, 2])
    }

    @Test func removingFrontOfStackRevealsWindowBehind() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 0)       // tile0: [3,4] front 4
        m.remove(4)
        #expect(m.tiles[0].windows == [3])
        #expect(m.tiles[0].front == 3)
    }

    @Test func removingLastWindowOfTileClosesTheGap() {
        var m = model([1, 2, 3])          // [3] [2] [1]
        m.remove(2)
        #expect(m.fronts == [3, 1])
    }

    @Test func freedSlotIsRefilledFromAStack() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 2)       // [3] [2] [1,4]
        m.remove(3)
        #expect(m.tiles.count == 3)
        #expect(m.tiles.allSatisfy { $0.windows.count == 1 })
        #expect(Set(m.allWindows) == [1, 2, 4])
        #expect(m.tile(of: 4) != nil)
    }

    @Test func swapExchangesWholeTiles() {
        var m = model([1, 2, 3])          // [3] [2] [1]
        m.swapWindows(3, 1)
        #expect(m.fronts == [1, 2, 3])
    }

    @Test func dragFromStackLandsOnTopOfTargetAndLeavesTheRestBehind() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 0)
        m.insert(5, focusedTile: 0)       // [3,4,5 front 5] [2] [1]
        m.moveOnto(5, tile: 1, makeFront: true)
        #expect(m.tiles[0].windows == [3, 4])
        #expect(m.tiles[0].front == 4)
        #expect(m.tiles[1].windows == [2, 5])
        #expect(m.tiles[1].front == 5)
        #expect(m.tiles[2].windows == [1])
    }

    @Test func dragFromSingleTileIsReplacedFromAStack() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 0)       // [3,4 front 4] [2] [1]
        m.moveOnto(1, tile: 1, makeFront: true, canTake: { _ in true })
        #expect(m.tiles.count == 3)
        #expect(m.tiles[2].windows == [3])  // 空出的格子由叠里不在最前的窗口顶上
        #expect(m.tiles[0].windows == [4])
        #expect(m.tiles[1].windows == [2, 1])
        #expect(m.tiles[1].front == 1)
    }

    @Test func windowFromAnotherScreenStacksOnTarget() {
        var m = model([1, 2, 3])
        m.moveOnto(9, tile: 2, makeFront: true)
        #expect(m.tiles[2].windows == [1, 9])
        #expect(m.tiles[2].front == 9)
    }

    @Test func dropOnOwnTileDoesNothing() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 0)
        let before = m
        m.moveOnto(4, tile: 0, makeFront: true)
        #expect(m == before)
    }

    @Test func promoteMovesTileToMain() {
        var m = model([1, 2, 3])          // [3] [2] [1]
        m.promote(1)
        #expect(m.fronts == [1, 3, 2])
    }

    @Test func cycleWrapsWithinStack() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 0)
        m.insert(5, focusedTile: 0)       // tile0 [3,4,5] front 5
        m.cycle(tile: 0, by: 1)
        #expect(m.tiles[0].front == 3)
        m.cycle(tile: 0, by: -1)
        #expect(m.tiles[0].front == 5)
        m.cycle(tile: 0, by: -1)
        #expect(m.tiles[0].front == 4)
    }

    @Test func bringToFrontSelectsWindowInItsStack() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 0)
        m.bringToFront(3)
        #expect(m.tiles[0].front == 3)
    }

    @Test func loweringCapacityMergesExtrasIntoLastTile() {
        var m = model(capacity: 4, [1, 2, 3, 4])   // [4] [3] [2] [1]
        m.setCapacity(2)
        #expect(m.tiles.count == 2)
        #expect(m.tiles[0].windows == [4])
        #expect(Set(m.tiles[1].windows) == [1, 2, 3])
        #expect(m.tiles[1].front == 3)
    }

    @Test func raisingCapacityUnstacks() {
        var m = model(capacity: 4, [1, 2, 3, 4])
        m.setCapacity(1)
        #expect(m.tiles.count == 1)
        m.setCapacity(4)
        #expect(m.tiles.count == 4)
        #expect(Set(m.allWindows) == [1, 2, 3, 4])
    }

    @Test func misfitMovesWindowIntoTargetWithoutRefill() {
        var m = model([1, 2, 3])          // [3] [2] [1]
        m.moveOnto(1, tile: 0, makeFront: false)
        #expect(m.tiles.count == 2)
        #expect(m.tiles[0].windows == [3, 1])
        #expect(m.fronts == [3, 2])
    }

    @Test func misfitTargetIsFoundAfterEarlierTileDisappears() {
        var m = model([1, 2, 3])          // [3] [2] [1]
        m.moveOnto(3, tile: 2, makeFront: true)
        #expect(m.tiles.count == 2)
        #expect(m.tiles[1].windows == [1, 3])
        #expect(m.tiles[1].front == 3)
    }

    @Test func misfitKeepsFrontUnlessRequested() {
        var m = model([1, 2, 3])
        m.moveOnto(2, tile: 0, makeFront: false)
        #expect(m.tiles[0].front == 3)
        var n = model([1, 2, 3])
        n.moveOnto(2, tile: 0, makeFront: true)
        #expect(n.tiles[0].front == 2)
    }

    @Test func misfitFromStackKeepsTileCount() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 2)       // [3] [2] [1,4]
        m.moveOnto(1, tile: 0, makeFront: false)
        #expect(m.tiles.count == 3)
        #expect(m.tiles[2].windows == [4])
        #expect(m.tiles[0].windows == [3, 1])
    }

    @Test func misfitSwapsInAFittingWindowFromAStack() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 0)
        m.insert(5, focusedTile: 0)       // [3,4,5 front 5] [2] [1]
        m.moveOnto(1, tile: 0, makeFront: false, canTake: { $0 != 3 })
        #expect(m.tiles.count == 3)       // 格子数不变，布局不会塌成两格
        #expect(m.tiles[2].windows == [4])
        #expect(m.tiles[0].windows == [3, 5, 1])
        #expect(m.tiles[0].front == 5)
    }

    @Test func misfitDropsTileWhenNothingCanReplaceIt() {
        var m = model([1, 2, 3])
        m.insert(4, focusedTile: 0)       // [3,4] [2] [1]
        m.moveOnto(1, tile: 0, makeFront: false, canTake: { _ in false })
        #expect(m.tiles.count == 2)
        #expect(m.tiles[0].windows == [3, 4, 1])
    }

    @Test func capacityIsAtLeastOne() {
        var m = model([1])
        m.setCapacity(0)
        #expect(m.capacity == 1)
    }
}
