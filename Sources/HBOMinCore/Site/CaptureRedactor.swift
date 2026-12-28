import Foundation

/// One observed request, reduced to its structure. No header, query or body values survive.
public struct CaptureRecord: Codable, Equatable, Sendable {
    public var method: String
    public var host: String
    public var path: String
    public var queryKeys: [String]
    public var status: Int
    public var requestHeaders: [String]
    public var requestShape: Shape?
    public var responseShape: Shape?
}

public indirect enum Shape: Codable, Equatable, Sendable {
    case leaf(String)
    case array([Shape])
    case object([String: Shape])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { self = .leaf(s) }
        else if let a = try? c.decode([Shape].self) { self = .array(a) }
        else { self = .object(try c.decode([String: Shape].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .leaf(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    func merged(with other: Shape) -> Shape {
        switch (self, other) {
        case (.object(let a), .object(let b)):
            return .object(a.merging(b) { $0.merged(with: $1) })
        case (.array(let a), .array(let b)):
            guard let x = a.first else { return other }
            guard let y = b.first else { return self }
            return .array([x.merged(with: y)])
        default:
            return self
        }
    }
}

public enum CaptureRedactor {
    /// Builds a record from the message posted by the page hook.
    public static func record(from message: [String: Any]) -> CaptureRecord? {
        guard let method = message["method"] as? String,
              let urlString = message["url"] as? String,
              let url = URLComponents(string: urlString),
              let host = url.host, !host.isEmpty
        else { return nil }

        return CaptureRecord(
            method: method.uppercased(),
            host: host,
            path: url.path.split(separator: "/", omittingEmptySubsequences: false)
                .map { looksSecret(String($0)) ? "<id>" : String($0) }
                .joined(separator: "/"),
            queryKeys: Array(Set((url.queryItems ?? []).map { safeKey($0.name) })).sorted(),
            status: message["status"] as? Int ?? 0,
            requestHeaders: (message["requestHeaders"] as? [String] ?? []).map { $0.lowercased() }.sorted(),
            requestShape: bodyShape(message["requestBody"] as? String,
                                    contentType: message["requestType"] as? String),
            responseShape: bodyShape(message["responseBody"] as? String,
                                     contentType: message["responseType"] as? String)
        )
    }

    static func bodyShape(_ body: String?, contentType: String?) -> Shape? {
        guard let body, !body.isEmpty else { return nil }
        let type = (contentType ?? "").lowercased()

        if type.contains("x-www-form-urlencoded") {
            let keys = body.split(separator: "&").compactMap { $0.split(separator: "=").first }
            return .object(Dictionary(keys.map { (safeKey(String($0)), Shape.leaf("string")) },
                                      uniquingKeysWith: { a, _ in a }))
        }
        if let json = try? JSONSerialization.jsonObject(with: Data(body.utf8), options: [.fragmentsAllowed]),
           json is [Any] || json is [String: Any] {
            return shape(json, key: nil)
        }
        return .leaf("<\(body.utf8.count) bytes>")
    }

    private static func shape(_ value: Any, key: String?) -> Shape {
        switch value {
        case let object as [String: Any]:
            var result: [String: Shape] = [:]
            for (name, child) in object {
                let safe = safeKey(name)
                let childShape = shape(child, key: name)
                result[safe] = result[safe].map { $0.merged(with: childShape) } ?? childShape
            }
            return .object(result)
        case let array as [Any]:
            let shapes = array.prefix(50).map { shape($0, key: key) }
            guard let first = shapes.first else { return .array([]) }
            return .array([shapes.dropFirst().reduce(first) { $0.merged(with: $1) }])
        case let string as String:
            // Resource type names are needed to map the API and carry no personal data.
            if key == "type" || key == "kind",
               string.range(of: "^[A-Za-z_-]{1,32}$", options: .regularExpression) != nil {
                return .leaf("string=\(string)")
            }
            return .leaf("string")
        case let number as NSNumber:
            return .leaf(CFGetTypeID(number) == CFBooleanGetTypeID() ? "bool" : "number")
        default:
            return .leaf("null")
        }
    }

    private static func safeKey(_ key: String) -> String {
        looksSecret(key) ? "<id>" : key
    }

    /// Identifiers, e-mail addresses and token-like strings.
    static func looksSecret(_ text: String) -> Bool {
        text.count >= 24
            || text.contains("@")
            || text.filter(\.isNumber).count >= 5
    }
}
