import Foundation
import Darwin

/// Wake-on-LAN para encender un televisor apagado del todo.
///
/// Los Samsung por Wi-Fi suelen ignorar un único "magic packet": despiertan la
/// red en espera de forma intermitente. Por eso enviamos el paquete de forma
/// **agresiva**: directo a la IP del TV (unicast), al broadcast de su subred y
/// al broadcast global, por los puertos 9 y 7, repetido en varias ráfagas.
enum WakeOnLAN {

    /// Despierta el televisor. `ip` es opcional pero muy recomendable: permite
    /// el envío unicast y calcular el broadcast de la subred (lo más fiable).
    static func wake(mac: String, ip: String? = nil) {
        guard let packet = magicPacket(mac: mac) else { return }

        // Orden: unicast → broadcast de subred → broadcast global.
        var targets: [String] = []
        if let ip, !ip.isEmpty {
            targets.append(ip)
            if let bcast = subnetBroadcast(for: ip) { targets.append(bcast) }
        }
        targets.append("255.255.255.255")
        let ports: [UInt16] = [9, 7]

        DispatchQueue.global(qos: .userInitiated).async {
            let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else { return }
            defer { close(fd) }

            var enable: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &enable,
                       socklen_t(MemoryLayout<Int32>.size))

            // ~12 ráfagas a lo largo de ~1,5 s.
            for _ in 0..<12 {
                for host in targets {
                    for port in ports {
                        sendPacket(packet, over: fd, to: host, port: port)
                    }
                }
                usleep(120_000) // 0,12 s entre ráfagas
            }
        }
    }

    /// Compatibilidad con llamadas antiguas (sin IP).
    static func send(mac: String) { wake(mac: mac) }

    // MARK: - Internos

    private static func magicPacket(mac: String) -> Data? {
        let parts = mac.split(whereSeparator: { ":-. ".contains($0) })
        let macBytes = parts.compactMap { UInt8($0, radix: 16) }
        guard macBytes.count == 6 else { return nil }

        var packet = [UInt8](repeating: 0xFF, count: 6)
        for _ in 0..<16 { packet.append(contentsOf: macBytes) }
        return Data(packet)
    }

    private static func subnetBroadcast(for ip: String) -> String? {
        let octets = ip.split(separator: ".")
        guard octets.count == 4 else { return nil }
        return "\(octets[0]).\(octets[1]).\(octets[2]).255"
    }

    private static func sendPacket(_ packet: Data, over fd: Int32,
                                   to host: String, port: UInt16) {
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &addr.sin_addr) == 1 else { return }

        let size = socklen_t(MemoryLayout<sockaddr_in>.size)
        packet.withUnsafeBytes { raw in
            _ = withUnsafePointer(to: &addr) { addrPtr in
                addrPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    sendto(fd, raw.baseAddress, raw.count, 0, sockPtr, size)
                }
            }
        }
    }
}
