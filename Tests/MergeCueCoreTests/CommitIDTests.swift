import MergeCueCore
import Testing

@Suite("Commit ids")
struct CommitIDTests {
    @Test("an abbreviated id matches its full id; different, too short and missing ids don't")
    func same() {
        let full = "2323146402b5c0ffee00c0ffee00c0ffee00c0ff"
        #expect(CommitID.same(full, "2323146402b5"))
        #expect(CommitID.same("2323146402B5", full))
        #expect(CommitID.same("abc", "abc"))
        #expect(!CommitID.same(full, "2323146402b6"))
        #expect(!CommitID.same(full, "232314"))
        #expect(!CommitID.same(full, ""))
        #expect(!CommitID.same("", ""))
        #expect(!CommitID.same(nil, full))
    }
}
