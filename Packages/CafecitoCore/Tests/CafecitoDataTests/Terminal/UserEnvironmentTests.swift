@testable import CafecitoData
import Foundation
import Testing

@Suite("User environment")
struct UserEnvironmentTests {
    @Test func `valid names`() {
        let rows = [
            EnvironmentRow(name: "A", value: ""),
            EnvironmentRow(name: "_", value: "a=b"),
            EnvironmentRow(name: "abc_123", value: " line\n "),
            EnvironmentRow(name: "ABC_123", value: "other"),
        ]
        #expect(UserEnvironment.problems(in: rows).isEmpty)
        #expect(UserEnvironment.entries(from: rows) == ["A=", "_=a=b", "abc_123= line\n ", "ABC_123=other"])
    }

    @Test(arguments: ["1NAME", "A=B", "A\0B", "A B", "A-B", "é", "A\u{0301}"])
    func `invalid name`(name: String) {
        let row = EnvironmentRow(name: name, value: "test")
        let problem = UserEnvironment.problems(in: [row])[row.id]
        #expect(problem?.contains("letters, digits and underscores") == true)
        #expect(problem?.contains("must not start with a digit") == true)
        #expect(problem?.contains("'=' and NUL are not allowed") == true)
        #expect(UserEnvironment.entries(from: [row]).isEmpty)
    }

    @Test func `empty and trimmed names`() {
        let empty = EnvironmentRow(name: " \n\t", value: "test")
        let trimmed = EnvironmentRow(name: " \nNAME\t ", value: " value ")
        let rows = [empty, trimmed]
        #expect(UserEnvironment.problems(in: rows) == [empty.id: "Enter a name"])
        #expect(UserEnvironment.entries(from: rows) == ["NAME= value "])
    }

    @Test func `reserved names`() {
        for name in UserEnvironment.reservedNames.union(["CAFECITO_FOO"]) {
            let row = EnvironmentRow(name: " \(name) ", value: "test")
            #expect(UserEnvironment.isReserved(name))
            #expect(UserEnvironment.problems(in: [row])[row.id] == "\(name) is set by Cafecito and cannot be changed")
            #expect(UserEnvironment.entries(from: [row]).isEmpty)
        }
        #expect(!UserEnvironment.isReserved("cafecito_foo"))
    }

    @Test func duplicates() {
        let rejected = EnvironmentRow(name: "NAME", value: "invalid\0")
        let first = EnvironmentRow(name: " NAME ", value: "first")
        let later = EnvironmentRow(name: "NAME", value: "later")
        let invalid = EnvironmentRow(name: "NAME", value: "invalid\0")
        let lowercase = EnvironmentRow(name: "name", value: "lowercase")
        let rows = [rejected, first, later, invalid, lowercase]
        #expect(UserEnvironment.problems(in: rows) == [
            rejected.id: "The value must not contain a NUL character",
            later.id: "NAME is already defined above",
            invalid.id: "The value must not contain a NUL character",
        ])
        #expect(UserEnvironment.entries(from: rows) == ["NAME=first", "name=lowercase"])
    }

    @Test func `messages omit values`() {
        let secret = "sk-test-sensitive-value"
        let rows = [
            EnvironmentRow(name: "", value: secret),
            EnvironmentRow(name: "1NAME", value: secret),
            EnvironmentRow(name: "TERM", value: secret + "\0"),
            EnvironmentRow(name: "VALID", value: secret + "\0"),
            EnvironmentRow(name: "DUPLICATE", value: "first"),
            EnvironmentRow(name: "DUPLICATE", value: secret),
        ]
        let problems = UserEnvironment.problems(in: rows)
        #expect(problems.count == 5)
        #expect(problems.values.allSatisfy { !$0.contains(secret) })
    }

    @Test func `merge replaces all existing matches`() {
        let environment = ["PATH=old", "HOME=/home", "PATH=older", "OTHER=a=b", "NAME=\u{0301}"]
        let entries = ["PATH=new", "NAME=new", "NEW=1"]
        #expect(UserEnvironment.merge(entries, into: environment) == ["HOME=/home", "OTHER=a=b"] + entries)
        #expect(UserEnvironment.merge([], into: environment) == environment)
    }

    @Test func `storage round trip`() throws {
        let suite = "cafecito-environment-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let missing = UserEnvironment.load(from: defaults)
        #expect(missing.rows.isEmpty)
        #expect(missing.notice == nil)

        let rows = [
            EnvironmentRow(name: " NAME ", value: " value=\n"),
            EnvironmentRow(name: "", value: "rejected"),
        ]
        #expect(UserEnvironment.save(rows, to: defaults) == nil)
        let loaded = UserEnvironment.load(from: defaults)
        #expect(loaded.rows == rows)
        #expect(loaded.notice == nil)
        #expect(UserEnvironment.entries(in: defaults) == ["NAME= value=\n"])
        #expect(UserEnvironment.save([], to: defaults) == nil)
        #expect(defaults.object(forKey: UserEnvironment.key) == nil)
    }

    @Test func `corrupt storage`() throws {
        let suite = "cafecito-environment-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("invalid json".utf8), forKey: UserEnvironment.key)
        let loaded = UserEnvironment.load(from: defaults)
        #expect(loaded.rows.isEmpty)
        #expect(loaded.notice == "The saved environment variables could not be read and were ignored.")
        #expect(UserEnvironment.entries(in: defaults).isEmpty)

        defaults.set("wrong type", forKey: UserEnvironment.key)
        #expect(UserEnvironment.load(from: defaults).notice == loaded.notice)

        let id = UUID()
        let twins = [EnvironmentRow(id: id, name: "A", value: "1"), EnvironmentRow(id: id, name: "B", value: "2")]
        try defaults.set(JSONEncoder().encode(twins), forKey: UserEnvironment.key)
        #expect(UserEnvironment.load(from: defaults).notice == loaded.notice)
    }
}
