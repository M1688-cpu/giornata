import CoreGraphics
import Testing
@testable import Fusuma

@Suite("MinimumSizeStore")
struct MinimumSizeStoreTests {
    @Test func unknownAppAlwaysFits() {
        let store = MinimumSizeStore()
        #expect(store.fits("com.example", in: CGSize(width: 10, height: 10)))
        #expect(store.fits(nil, in: .zero))
    }

    @Test func windowThatShrankFullyIsNotRecorded() {
        var store = MinimumSizeStore()
        let fit = store.learn("a", requested: CGSize(width: 440, height: 1114),
                              actual: CGSize(width: 441, height: 1114))
        #expect(fit)
        #expect(store.sizes.isEmpty)
    }

    @Test func tooWideWindowIsLearnedPerDimension() {
        var store = MinimumSizeStore()
        let fit = store.learn("settings", requested: CGSize(width: 440, height: 1114),
                              actual: CGSize(width: 740, height: 1114))
        #expect(!fit)
        #expect(store.sizes["settings"] == CGSize(width: 740, height: 0))
        #expect(!store.fits("settings", in: CGSize(width: 440, height: 2000)))
        #expect(store.fits("settings", in: CGSize(width: 888, height: 300)))
    }

    @Test func learningKeepsTheLargestObservedMinimum() {
        var store = MinimumSizeStore()
        store.learn("m", requested: CGSize(width: 400, height: 400), actual: CGSize(width: 900, height: 400))
        store.learn("m", requested: CGSize(width: 400, height: 300), actual: CGSize(width: 800, height: 600))
        #expect(store.sizes["m"] == CGSize(width: 900, height: 600))
    }
}
