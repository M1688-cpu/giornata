import CoreGraphics
import Foundation

/// 按 App 记住「最小能缩到多大」。
///
/// 有的窗口（系统设置、音乐等）缩不到格子那么小：写入格子尺寸后读回的实际尺寸更大。
/// 记下来以后，下次排列前就知道它放不进这个格子，直接让它浮动，不会压到邻居上。
/// 只记比请求值大的那一维；0 表示这一维没有限制。
struct MinimumSizeStore: Equatable {
    private(set) var sizes: [String: CGSize] = [:]
    static let tolerance: CGFloat = 2

    init(sizes: [String: CGSize] = [:]) { self.sizes = sizes }

    func fits(_ bundleID: String?, in tile: CGSize) -> Bool {
        guard let bundleID, let min = sizes[bundleID] else { return true }
        return min.width <= tile.width + Self.tolerance && min.height <= tile.height + Self.tolerance
    }

    /// 写入 `requested` 后读回 `actual`：任何一维超出就记下来并返回 false（放不下）。
    @discardableResult
    mutating func learn(_ bundleID: String?, requested: CGSize, actual: CGSize) -> Bool {
        let wider = actual.width > requested.width + Self.tolerance
        let taller = actual.height > requested.height + Self.tolerance
        guard wider || taller else { return true }
        guard let bundleID else { return false }
        let old = sizes[bundleID] ?? .zero
        sizes[bundleID] = CGSize(width: wider ? max(old.width, actual.width) : old.width,
                                 height: taller ? max(old.height, actual.height) : old.height)
        return false
    }

    // MARK: - 持久化

    private static let defaultsKey = "learnedMinimumSizes"

    static func load() -> MinimumSizeStore {
        let raw = UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: [Double]] ?? [:]
        var sizes: [String: CGSize] = [:]
        for (id, pair) in raw where pair.count == 2 { sizes[id] = CGSize(width: pair[0], height: pair[1]) }
        return MinimumSizeStore(sizes: sizes)
    }

    func save() {
        let raw = sizes.mapValues { [Double($0.width), Double($0.height)] }
        UserDefaults.standard.set(raw, forKey: Self.defaultsKey)
    }
}
