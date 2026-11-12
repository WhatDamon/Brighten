public struct DDCServiceIdentity: Equatable, Sendable {
    public let registryID: UInt64
    public let framebufferPath: String
    public let vendor: UInt32?
    public let product: UInt32?

    public init(registryID: UInt64, framebufferPath: String, vendor: UInt32?, product: UInt32?) {
        self.registryID = registryID
        self.framebufferPath = framebufferPath
        self.vendor = vendor
        self.product = product
    }
}

public enum DDCServiceMatcher {
    public static func match(
        path: String,
        vendor: UInt32,
        product: UInt32,
        services: [DDCServiceIdentity]
    ) -> DDCServiceIdentity? {
        guard !path.isEmpty else { return nil }
        let matches = services.filter {
            $0.framebufferPath == path
                && $0.vendor == vendor
                && $0.product == product
        }
        return matches.count == 1 ? matches[0] : nil
    }
}
