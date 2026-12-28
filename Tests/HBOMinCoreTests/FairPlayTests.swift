import Foundation
import Testing
@testable import HBOMinCore

@Test func buildsTheLicenceRequestFromTheKeyAddress() throws {
    let body = try FairPlay.licenseBody(challenge: Data("hello".utf8), keyIdentifier: "skd://asset-1/2")
    let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: String])
    #expect(json == ["assetId": "asset-1", "spc": "aGVsbG8="])
}

@Test func readsTheContentKeyFromJSONOrBinary() {
    #expect(FairPlay.contentKey(from: Data(#"{"assetId":"a","ckc":"aGVsbG8="}"#.utf8)) == Data("hello".utf8))
    #expect(FairPlay.contentKey(from: Data(#"{"errors":null}"#.utf8)) == nil)
    #expect(FairPlay.contentKey(from: Data([1, 2, 3])) == Data([1, 2, 3]))
    #expect(FairPlay.contentKey(from: Data()) == nil)
}
