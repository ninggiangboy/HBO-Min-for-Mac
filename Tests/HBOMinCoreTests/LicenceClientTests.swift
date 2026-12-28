import Foundation
import Testing
@testable import HBOMinCore

/// A client whose certificate and licence servers give these answers.
private func client(certificate: (Int, String) = (200, "cert"), licence: (Int, String) = (200, "")) throws -> LicenceClient {
    let offer = try #require(PlaybackOffer(data: Data("""
    {"manifest":{"url":"https://c.example/a.m3u8"},
     "drm":{"schemes":{"fairplay":{"certificateUrl":"https://cert.example/c","licenseUrl":"https://key.example/k"}}}}
    """.utf8)))
    return LicenceClient(offer: offer) { request in
        let url = try #require(request.url)
        let isLicence = url.host() == "key.example"
        #expect(request.httpMethod == (isLicence ? "POST" : "GET"))
        #expect(request.value(forHTTPHeaderField: "Origin") == (isLicence ? "https://www.hbomax.com" : nil))
        let (status, body) = isLicence ? licence : certificate
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)
        return (Data(body.utf8), try #require(response))
    }
}

@Test func fetchesTheCertificateAndTheKey() async throws {
    let client = try client(licence: (200, #"{"ckc":"aGVsbG8="}"#))
    #expect(try await client.certificate() == Data("cert".utf8))
    #expect(try await client.key(challenge: Data(), keyIdentifier: "skd://a") == Data("hello".utf8))
}

@Test func namesTheStepThatFailed() async throws {
    func failure(_ call: () async throws -> Data) async -> String? {
        do { _ = try await call(); return nil } catch { return "\((error as NSError).domain) \((error as NSError).code)" }
    }
    let refused = try client(certificate: (404, ""), licence: (403, ""))
    #expect(await failure { try await refused.certificate() } == "certificate-http 404")
    #expect(await failure { try await refused.key(challenge: Data(), keyIdentifier: "skd://a") } == "licence-http 403")
    let unreadable = try client(licence: (200, "{}"))
    #expect(await failure { try await unreadable.key(challenge: Data(), keyIdentifier: "skd://a") } == "licence-format 0")
}
