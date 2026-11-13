import Testing
@testable import RemoteKit

@Suite struct AppVersionTests {
    @Test func comparesNumberByNumber() throws {
        let a = try #require(AppVersion("0.9.9"))
        let b = try #require(AppVersion("0.10.0"))
        #expect(a < b)
        #expect(try #require(AppVersion("1.0")) == #require(AppVersion("1.0.0")))
        #expect(try #require(AppVersion("0.3.2")) > #require(AppVersion("0.3.1")))
    }

    @Test func readsGitTags() throws {
        #expect(try #require(AppVersion("v0.3.2")).description == "0.3.2")
        #expect(try #require(AppVersion(" 1.2.3\n")).parts == [1, 2, 3])
    }

    @Test func rejectsAnythingThatIsNotAPlainVersion() {
        for bad in ["", "v", "1..2", "1.2-beta", "latest", "1.2.3.4.5", "-1.0", "1.٢", "9999999.0"] {
            #expect(AppVersion(bad) == nil, "\(bad)")
        }
    }
}
