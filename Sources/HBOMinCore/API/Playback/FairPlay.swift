import Foundation

public enum FairPlay {
    /// The licence server answers with JSON holding a base64 `ckc`; a bare binary CKC is also accepted.
    public static func contentKey(from response: Data) -> Data? {
        if let json = try? JSONSerialization.jsonObject(with: response) as? [String: Any] {
            return (json["ckc"] as? String).flatMap { Data(base64Encoded: $0) }
        }
        return response.isEmpty ? nil : response
    }

    public static func contentIdentifier(for keyIdentifier: String) -> Data {
        Data((URL(string: keyIdentifier)?.host() ?? keyIdentifier).utf8)
    }

    /// The licence request: the challenge plus the asset named by the key's `skd://` address.
    public static func licenseBody(challenge: Data, keyIdentifier: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "assetId": String(decoding: contentIdentifier(for: keyIdentifier), as: UTF8.self),
            "spc": challenge.base64EncodedString(),
        ])
    }
}
