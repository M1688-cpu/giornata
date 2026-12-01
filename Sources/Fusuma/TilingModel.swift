import CoreGraphics

/// 窗口标识：CGWindowID（拿不到时由 AXWindow 分配的本地序号）。
typealias WindowID = UInt32

/// 一个格子 = 一叠窗口。叠在后面的窗口和最前面的占同一个 frame。
struct Tile: Equatable {
    /// 进入顺序；不代表前后层次。
    var windows: [WindowID]
    /// 当前显示在最前面的窗口。
    var front: WindowID

    init(_ window: WindowID) {
        windows = [window]
        front = window
    }
}

/// 一块屏幕的平铺状态（纯值类型，不碰 AX）。
///
/// 规则（来自对 Shoji 行为的观察）：
/// - 有空格时，新窗口占主格，其余依次后移一格。
/// - 格子满了，新窗口叠到当前聚焦的格子最上面（没有聚焦格时叠到主格）。
/// - 窗口关掉后格子补位；空出的格子从叠放最多的格子里拿一个窗口补上。
struct ScreenTiling: Equatable {
    var layout: LayoutKind
    private(set) var capacity: Int
    private(set) var tiles: [Tile] = []

    init(layout: LayoutKind, capacity: Int) {
        self.layout = layout
        self.capacity = max(1, capacity)
    }

    var allWindows: [WindowID] { tiles.flatMap(\.windows) }
    var fronts: [WindowID] { tiles.map(\.front) }
    var windowCount: Int { tiles.reduce(0) { $0 + $1.windows.count } }

    func tile(of window: WindowID) -> Int? {
        tiles.firstIndex { $0.windows.contains(window) }
    }

    func contains(_ window: WindowID) -> Bool { tile(of: window) != nil }

    // MARK: - 变更

    mutating func insert(_ window: WindowID, focusedTile: Int?) {
        guard !contains(window) else { return }
        if tiles.count < capacity {
            tiles.insert(Tile(window), at: 0)
            return
        }
        let target = focusedTile.flatMap { tiles.indices.contains($0) ? $0 : nil } ?? 0
        tiles[target].windows.append(window)
        tiles[target].front = window
    }

    /// 把窗口叠到指定格子上（拖放、缩不进自己格子时用）。窗口可以来自别的屏（不在本模型里）。
    /// 它原来独占一格时，从别的叠里找一个 `canTake` 允许的（不在最前的）窗口顶上，
    /// 格子数不变、布局不塌；找不到才删掉这一格。不走 `refill`，否则它又会被拆回小格子。
    mutating func moveOnto(_ window: WindowID, tile tileIndex: Int, makeFront: Bool,
                           canTake: (WindowID) -> Bool = { _ in false }) {
        guard tiles.indices.contains(tileIndex), tile(of: window) != tileIndex else { return }
        let targetFront = tiles[tileIndex].front
        if let own = tile(of: window) {
            let stacked = tiles.enumerated().filter { $0.offset != own && $0.element.windows.count > 1 }.map(\.element)
            if tiles[own].windows.count == 1,
               let replacement = stacked.flatMap({ t in t.windows.filter { $0 != t.front } }).first(where: canTake) {
                remove(replacement, refill: false)
                tiles[own] = Tile(replacement)
            } else {
                remove(window, refill: false)
            }
        }
        guard let target = tile(of: targetFront) else { return }
        tiles[target].windows.append(window)
        if makeFront { tiles[target].front = window }
    }

    mutating func remove(_ window: WindowID) { remove(window, refill: true) }

    private mutating func remove(_ window: WindowID, refill shouldRefill: Bool) {
        guard let t = tile(of: window) else { return }
        tiles[t].windows.removeAll { $0 == window }
        if tiles[t].windows.isEmpty {
            tiles.remove(at: t)
        } else if tiles[t].front == window {
            tiles[t].front = tiles[t].windows.last!
        }
        if shouldRefill { refill() }
    }

    mutating func swapTiles(_ a: Int, _ b: Int) {
        guard tiles.indices.contains(a), tiles.indices.contains(b), a != b else { return }
        tiles.swapAt(a, b)
    }

    mutating func swapWindows(_ a: WindowID, _ b: WindowID) {
        guard let ta = tile(of: a), let tb = tile(of: b) else { return }
        swapTiles(ta, tb)
    }

    /// 把窗口所在的格子换到主格，原主格依次后移。
    mutating func promote(_ window: WindowID) {
        guard let t = tile(of: window), t != 0 else { return }
        tiles.insert(tiles.remove(at: t), at: 0)
    }

    mutating func cycle(tile index: Int, by step: Int) {
        guard tiles.indices.contains(index) else { return }
        let stack = tiles[index].windows
        guard stack.count > 1, let current = stack.firstIndex(of: tiles[index].front) else { return }
        let next = ((current + step) % stack.count + stack.count) % stack.count
        tiles[index].front = stack[next]
    }

    mutating func bringToFront(_ window: WindowID) {
        guard let t = tile(of: window) else { return }
        tiles[t].front = window
    }

    mutating func setCapacity(_ newValue: Int) {
        capacity = max(1, newValue)
        if tiles.count > capacity {
            let last = capacity - 1
            let keepFront = tiles[last].front
            for extra in tiles[capacity...] {
                tiles[last].windows.append(contentsOf: extra.windows)
            }
            tiles.removeSubrange(capacity...)
            tiles[last].front = keepFront
        }
        refill()
    }

    /// 有空格时把叠放的窗口拆出来，放到末尾的新格子里。
    private mutating func refill() {
        while tiles.count < capacity,
              let donor = tiles.indices.filter({ tiles[$0].windows.count > 1 })
                .max(by: { tiles[$0].windows.count < tiles[$1].windows.count }) {
            // 拿走最早进来的、且不在最前面的那个。
            guard let moved = tiles[donor].windows.first(where: { $0 != tiles[donor].front }) else { break }
            tiles[donor].windows.removeAll { $0 == moved }
            tiles.append(Tile(moved))
        }
    }
}
