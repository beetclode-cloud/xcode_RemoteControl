import Foundation

/// Descubre televisores Samsung en la red local vía Bonjour/mDNS.
///
/// Los TV anuncian el servicio `_samsungmsf._tcp` (MultiScreen Framework), que
/// es justo el que expone el control remoto por WebSocket. Así la app encuentra
/// el televisor sin que tengas que buscar la IP a mano.
///
/// Requisitos en Info.plist: `NSBonjourServices` con `_samsungmsf._tcp` y
/// `NSLocalNetworkUsageDescription` (ambos ya incluidos).
@MainActor
final class TVDiscovery: NSObject, ObservableObject {

    struct Device: Identifiable, Equatable {
        var id: String { ip }
        let name: String
        let ip: String
    }

    @Published private(set) var devices: [Device] = []
    @Published private(set) var isScanning = false

    private let browser = NetServiceBrowser()
    private var pending: [NetService] = []   // se retienen mientras se resuelven

    override init() {
        super.init()
        browser.delegate = self
    }

    func start() {
        stop()
        devices = []
        pending = []
        isScanning = true
        browser.searchForServices(ofType: "_samsungmsf._tcp.", inDomain: "local.")

        // Detiene la búsqueda tras unos segundos para no dejarla abierta.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            self?.stop()
        }
    }

    func stop() {
        browser.stop()
        isScanning = false
    }

    /// Extrae la primera dirección IPv4 (texto "x.x.x.x") de un servicio resuelto.
    private static func firstIPv4(from service: NetService) -> String? {
        guard let addresses = service.addresses else { return nil }
        for data in addresses {
            let ip: String? = data.withUnsafeBytes { raw -> String? in
                guard let base = raw.baseAddress else { return nil }
                let family = base.assumingMemoryBound(to: sockaddr.self).pointee.sa_family
                guard family == sa_family_t(AF_INET) else { return nil }
                var addr = base.assumingMemoryBound(to: sockaddr_in.self).pointee
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                inet_ntop(AF_INET, &addr.sin_addr, &buffer, socklen_t(INET_ADDRSTRLEN))
                return String(cString: buffer)
            }
            if let ip { return ip }
        }
        return nil
    }
}

extension TVDiscovery: NetServiceBrowserDelegate, NetServiceDelegate {

    nonisolated func netServiceBrowser(_ browser: NetServiceBrowser,
                                       didFind service: NetService,
                                       moreComing: Bool) {
        Task { @MainActor in
            service.delegate = self
            self.pending.append(service)
            service.resolve(withTimeout: 5)
        }
    }

    nonisolated func netServiceDidResolveAddress(_ sender: NetService) {
        Task { @MainActor in
            defer { self.pending.removeAll { $0 === sender } }
            guard let ip = Self.firstIPv4(from: sender) else { return }
            let name = sender.name.isEmpty ? "Samsung TV" : sender.name
            if !self.devices.contains(where: { $0.ip == ip }) {
                self.devices.append(Device(name: name, ip: ip))
            }
        }
    }

    nonisolated func netService(_ sender: NetService,
                                didNotResolve errorDict: [String: NSNumber]) {
        Task { @MainActor in
            self.pending.removeAll { $0 === sender }
        }
    }

    nonisolated func netServiceBrowserDidStopSearch(_ browser: NetServiceBrowser) {
        Task { @MainActor in self.isScanning = false }
    }
}
