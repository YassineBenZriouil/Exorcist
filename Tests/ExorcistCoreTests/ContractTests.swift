import Testing
@testable import ExorcistCore

@Test func commandDisplayQuotes() {
    #expect(Command(["pod", "deintegrate"], cwd: "/a b").display == "cd '/a b' && pod deintegrate")
}
