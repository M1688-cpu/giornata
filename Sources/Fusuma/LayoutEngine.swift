import CoreGraphics

/// 四种布局。顺序即菜单栏面板和设置里的顺序（快捷键 ⌃⌥1–4 另见 HotkeyAction）。
enum LayoutKind: String, CaseIterable, Codable, Identifiable {
    /// 左边一个大窗口，其余在右边排成一列。默认布局。
    case side
    /// 一个大窗口，其余在旁边：左列 ⌊n/2⌋ 个、右列其余（3 = 左大右二，4 = 2×2，5 = 左二大右三）。
    case grid
    /// 所有窗口并排。
    case columns
    /// 所有窗口占满宽度，上下排列。
    case rows

    var id: String { rawValue }
}

/// 纯几何：给定区域和窗口数，算出每个格子的矩形。
///
/// 坐标约定：矩形用 AX 坐标系（原点在主屏左上角，y 向下）。`minY` 是格子的上边。
/// 结果按「格子序号」排列：0 是主格（左上），然后左列自上而下，再右列自上而下。
/// 所有边都对齐到整数点，相邻格子之间正好隔 `gap`，四周也留 `gap`。
enum LayoutEngine {
    static func frames(kind: LayoutKind, count: Int, in rect: CGRect,
                       mainRatio: CGFloat, gap: CGFloat) -> [CGRect] {
        guard count > 0 else { return [] }
        let area = rect.insetBy(dx: gap, dy: gap).integral
        guard count > 1 else { return [area] }
        let ratio = min(max(mainRatio, 0.2), 0.8)
        // 竖屏时把网格和侧栏转置：主格在上，其余在下。
        let portrait = area.height > area.width

        switch kind {
        case .columns:
            return split(area, into: count, horizontal: true, gap: gap)
        case .rows:
            return split(area, into: count, horizontal: false, gap: gap)
        case .side:
            return twoGroups(area, first: 1, second: count - 1, ratio: ratio,
                             gap: gap, horizontal: !portrait)
        case .grid:
            let left = max(1, count / 2)
            return twoGroups(area, first: left, second: count - left, ratio: ratio,
                             gap: gap, horizontal: !portrait)
        }
    }

    /// 某种布局在这块区域里最多能放几个格子（每格不小于 `minTileSize`）。至少为 1。
    static func maxTiles(kind: LayoutKind, in rect: CGRect, minTileSize: CGSize) -> Int {
        let cols = Int(rect.width / max(minTileSize.width, 1))
        let rows = Int(rect.height / max(minTileSize.height, 1))
        let n: Int
        switch kind {
        case .columns: n = cols
        case .rows: n = rows
        case .side: n = cols >= 2 ? 1 + rows : 1
        case .grid: n = cols >= 2 ? 2 * rows : 1
        }
        return max(1, n)
    }

    /// 点落在哪个格子里（用于拖动松手时判断落点）。
    static func tileIndex(at point: CGPoint, in frames: [CGRect]) -> Int? {
        frames.firstIndex { $0.contains(point) }
    }

    enum Direction { case left, right, up, down }

    /// 某个格子在指定方向上最近的邻格（用于 ⌃⌥ 方向键交换）。
    /// 只看中心点严格位于该方向、且在垂直方向上有重叠的格子；没有就返回 nil。
    static func neighbor(of index: Int, _ direction: Direction, in frames: [CGRect]) -> Int? {
        guard frames.indices.contains(index) else { return nil }
        let from = frames[index]
        let candidates = frames.indices.filter { i in
            guard i != index else { return false }
            let to = frames[i]
            switch direction {
            case .left: return to.midX < from.midX && to.maxY > from.minY && to.minY < from.maxY
            case .right: return to.midX > from.midX && to.maxY > from.minY && to.minY < from.maxY
            case .up: return to.midY < from.midY && to.maxX > from.minX && to.minX < from.maxX
            case .down: return to.midY > from.midY && to.maxX > from.minX && to.minX < from.maxX
            }
        }
        func distance(_ i: Int) -> CGFloat {
            hypot(frames[i].midX - from.midX, frames[i].midY - from.midY)
        }
        return candidates.min { distance($0) < distance($1) }
    }

    // MARK: - 内部

    /// 两组：先沿主方向按比例切成两段，再各自沿另一方向等分。
    private static func twoGroups(_ area: CGRect, first: Int, second: Int, ratio: CGFloat,
                                  gap: CGFloat, horizontal: Bool) -> [CGRect] {
        let halves = splitByRatio(area, ratio: ratio, horizontal: horizontal, gap: gap)
        return split(halves.0, into: first, horizontal: !horizontal, gap: gap)
            + split(halves.1, into: second, horizontal: !horizontal, gap: gap)
    }

    private static func splitByRatio(_ area: CGRect, ratio: CGFloat, horizontal: Bool,
                                     gap: CGFloat) -> (CGRect, CGRect) {
        let length = horizontal ? area.width : area.height
        let first = ((length - gap) * ratio).rounded()
        let second = length - gap - first
        if horizontal {
            return (CGRect(x: area.minX, y: area.minY, width: first, height: area.height),
                    CGRect(x: area.minX + first + gap, y: area.minY, width: second, height: area.height))
        }
        return (CGRect(x: area.minX, y: area.minY, width: area.width, height: first),
                CGRect(x: area.minX, y: area.minY + first + gap, width: area.width, height: second))
    }

    /// 等分成 n 段；取整误差分摊到各段，总长不变。
    private static func split(_ area: CGRect, into n: Int, horizontal: Bool, gap: CGFloat) -> [CGRect] {
        guard n > 0 else { return [] }
        let length = horizontal ? area.width : area.height
        let usable = length - gap * CGFloat(n - 1)
        let edges = (0...n).map { (usable * CGFloat($0) / CGFloat(n)).rounded() }
        return (0..<n).map { i in
            let start = edges[i] + gap * CGFloat(i)
            let size = edges[i + 1] - edges[i]
            return horizontal
                ? CGRect(x: area.minX + start, y: area.minY, width: size, height: area.height)
                : CGRect(x: area.minX, y: area.minY + start, width: area.width, height: size)
        }
    }
}
