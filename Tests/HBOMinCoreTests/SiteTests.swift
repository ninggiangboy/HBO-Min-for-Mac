import Testing
@testable import HBOMinCore

@Test func matchesOnlyStreamingHosts() {
    #expect(Site.isStreamingHost("play.hbomax.com"))
    #expect(Site.isStreamingHost("max.com"))
    #expect(!Site.isStreamingHost("evilhbomax.com"))
    #expect(!Site.isStreamingHost("hbomax.com.example.org"))
}
