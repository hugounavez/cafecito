@testable import CafecitoData
import Foundation
import Testing

@Suite("JSONLineSplitter")
struct JSONLineSplitterTests {
    @Test func `handles many lines in one chunk`() {
        var splitter = JSONLineSplitter()
        let chunk = Data((0 ..< 10000).map { "line\($0)\n" }.joined().utf8)
        #expect(splitter.append(chunk).count == 10000)
    }

    @Test func `keeps partial line until it is complete`() {
        var splitter = JSONLineSplitter()
        #expect(splitter.append(Data("ab".utf8)).isEmpty)
        #expect(strings(splitter.append(Data("cd\nef".utf8))) == ["abcd"])
        #expect(strings(splitter.append(Data("\n".utf8))) == ["ef"])
    }

    @Test func `reset drops partial line`() {
        var splitter = JSONLineSplitter()
        _ = splitter.append(Data("abc".utf8))
        splitter.reset()
        #expect(strings(splitter.append(Data("d\n".utf8))) == ["d"])
    }

    @Test func `returns complete lines`() {
        var splitter = JSONLineSplitter()
        let lines = splitter.append(Data("a\nb\n".utf8))
        #expect(strings(lines) == ["a", "b"])
    }

    @Test func `skips empty lines`() {
        var splitter = JSONLineSplitter()
        #expect(strings(splitter.append(Data("a\n\n\nb\n".utf8))) == ["a", "b"])
    }

    private func strings(_ lines: [Data]) -> [String] {
        lines.map { String(decoding: $0, as: UTF8.self) }
    }
}
