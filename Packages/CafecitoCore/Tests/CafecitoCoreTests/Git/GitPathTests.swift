import CafecitoCore
import Testing

struct GitPathTests {
    @Test(arguments: [
        (#""a b""#, "a b"),
        (#""a\"b""#, "a\"b"),
        (#""a\\b""#, "a\\b"),
        (#""a\tb""#, "a\tb"),
        (#""a\nb""#, "a\nb"),
        (#""a\ab""#, "a\u{7}b"),
        (#""a\bb""#, "a\u{8}b"),
        (#""a\fb""#, "a\u{C}b"),
        (#""a\rb""#, "a\u{D}b"),
        (#""a\vb""#, "a\u{B}b"),
        (#""caf\303\251.txt""#, "café.txt"),
        (#""\346\227\245\346\234\254.txt""#, "日本.txt"),
        (#""""#, ""),
    ])
    func `decodes valid C-style quoted paths`(quoted: String, expected: String) {
        #expect(GitPath(quoted: quoted)?.display == expected)
    }

    @Test(arguments: [
        #""abc"#, // no closing quote
        #""a\qb""#, // unknown escape
        #""a\400b""#, // octal value above 255
        #""a\1b""#, // git always emits three octal digits
        #""a\12b""#, // short octal
        #""a\000b""#, // NUL cannot be in a path
        #""a\"#, // trailing lone backslash
        "abc", // unquoted text
        #"ab"cd"#, // raw quote in the middle
        "", // empty string
    ])
    func `rejects invalid quoted input`(quoted: String) {
        #expect(GitPath(quoted: quoted) == nil)
    }

    @Test func `preserves raw bytes that are not valid UTF-8`() {
        let path = GitPath(quoted: #""bad\377.txt""#)
        #expect(path?.bytes == Array("bad".utf8) + [0xFF] + Array(".txt".utf8))
        #expect(path?.isValidUTF8 == false)
        #expect(path?.display.contains("\u{FFFD}") == true)
    }

    @Test func `string initializer keeps UTF-8 bytes`() {
        let path = GitPath("café")
        #expect(path.bytes == Array("café".utf8))
        #expect(path.isValidUTF8)
    }

    @Test func `paths with equal bytes are equal and hash equally`() throws {
        let decoded = try #require(GitPath(quoted: #""a b""#))
        let plain = GitPath("a b")
        #expect(decoded == plain)
        #expect(decoded.hashValue == plain.hashValue)
    }
}
