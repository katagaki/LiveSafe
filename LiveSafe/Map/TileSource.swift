import Foundation

/// Where a layer's tiles come from. Remote today; an offline pack can conform later.
protocol TileSource: Sendable {
    /// PNG data for the tile, or `nil` when the source has no tile there.
    func tile(z: Int, x: Int, y: Int) async throws -> Data?
}

/// Reads XYZ tiles live from a URL template, relying on HTTP caching only.
struct RemoteTileSource: TileSource {
    let template: String

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 32 << 20, diskCapacity: 256 << 20)
        configuration.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: configuration)
    }()

    /// Throws when the network should be treated as unreachable, for work that must not fall back on the cache.
    /// Debug builds launched with `-SimulateOffline YES` always throw, to test offline use.
    static func checkConnection() throws {
        if DebugOptions.simulatesOffline { throw URLError(.notConnectedToInternet) }
    }

    func url(z: Int, x: Int, y: Int) -> URL? {
        URL(string: template
            .replacingOccurrences(of: "{z}", with: String(z))
            .replacingOccurrences(of: "{x}", with: String(x))
            .replacingOccurrences(of: "{y}", with: String(y)))
    }

    func tile(z: Int, x: Int, y: Int) async throws -> Data? {
        guard let url = url(z: z, x: x, y: y) else { return nil }
        var request = URLRequest(url: url)
        if DebugOptions.simulatesOffline { request.cachePolicy = .returnCacheDataDontLoad }
        let (data, response) = try await Self.session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return data
        // The portal answers 404 wherever a layer has no data.
        case 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }
}
