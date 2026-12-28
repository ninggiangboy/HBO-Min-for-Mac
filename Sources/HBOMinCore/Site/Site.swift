public enum Site {
    public static let origin = "https://www.hbomax.com"
    public static let start = origin + "/"
    public static let domains = ["hbomax.com", "max.com"]

    public static func isStreamingHost(_ host: String) -> Bool {
        domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
