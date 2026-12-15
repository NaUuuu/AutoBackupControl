import Foundation
import Darwin

final class LanDiscoveryService {
    static let defaultWebPort = 18923
    static let defaultDiscoveryPort = 18924

    struct LocalNetworkInfo {
        let ipAddress: String
        let subnetPrefix: String
        let broadcastAddress: String
        let lastOctet: Int
    }

    /// Automatic multi-layer LAN discovery:
    /// 1) Fast UDP broadcast probe (works when broadcast is permitted)
    /// 2) Concurrent /24 LAN HTTP probe on the device's active Wi-Fi subnet (zero special entitlements needed)
    func discoverHosts(webPort: Int = defaultWebPort, discoveryPort: Int = defaultDiscoveryPort, token: String = "") async -> [DiscoveredHost] {
        var results: [String: DiscoveredHost] = [:]

        // Layer 1: UDP broadcast probe (fast path, ~450ms)
        let udpHosts = await discoverViaUDP(discoveryPort: discoveryPort)
        for h in udpHosts {
            results[h.id] = h
        }
        if !results.isEmpty {
            return Array(results.values).sorted { $0.name < $1.name }
        }

        // Layer 2: Entitlement-free concurrent /24 subnet HTTP probe (~1.5s)
        let httpHosts = await discoverViaSubnetProbe(webPort: webPort, token: token)
        for h in httpHosts {
            results[h.id] = h
        }
        return Array(results.values).sorted { $0.name < $1.name }
    }

    private func discoverViaUDP(discoveryPort: Int) async -> [DiscoveredHost] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var found: [String: DiscoveredHost] = [:]
                let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
                guard sock >= 0 else {
                    continuation.resume(returning: [])
                    return
                }
                defer { close(sock) }

                var broadcastEnable: Int32 = 1
                setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &broadcastEnable, socklen_t(MemoryLayout<Int32>.size))

                var tv = timeval(tv_sec: 0, tv_usec: 350_000)
                setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

                let payload = Array("ADB_DISCOVER_V1".utf8)
                var targets = ["255.255.255.255"]
                if let localNet = Self.currentWiFiNetwork() {
                    targets.insert(localNet.broadcastAddress, at: 0)
                }

                for target in targets {
                    var addr = sockaddr_in()
                    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                    addr.sin_family = sa_family_t(AF_INET)
                    addr.sin_port = in_port_t(UInt16(discoveryPort).bigEndian)
                    inet_pton(AF_INET, target, &addr.sin_addr)

                    payload.withUnsafeBytes { rawBuf in
                        withUnsafePointer(to: &addr) { ptr in
                            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                                _ = sendto(sock, rawBuf.baseAddress, payload.count, 0, saPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                            }
                        }
                    }
                }

                let deadline = Date().addingTimeInterval(0.55)
                var buffer = [UInt8](repeating: 0, count: 2048)
                while Date() < deadline {
                    var sender = sockaddr_in()
                    var senderLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                    let received = withUnsafeMutablePointer(to: &sender) { ptr -> ssize_t in
                        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                            recvfrom(sock, &buffer, buffer.count, 0, saPtr, &senderLen)
                        }
                    }
                    if received <= 0 { break }
                    let data = Data(buffer[0..<received])
                    if let reply = try? JSONDecoder().decode(DiscoveryReply.self, from: data),
                       reply.service == "AutoDismountBackup" {
                        var ipBuf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        var sinAddr = sender.sin_addr
                        inet_ntop(AF_INET, &sinAddr, &ipBuf, socklen_t(INET_ADDRSTRLEN))
                        let senderIP = String(cString: ipBuf)
                        let ip = (reply.ip?.isEmpty == false) ? reply.ip! : senderIP
                        let host = DiscoveredHost(
                            name: reply.host,
                            address: ip,
                            port: reply.port,
                            bootId: reply.bootId,
                            authRequired: reply.authRequired ?? false
                        )
                        found[host.id] = host
                    }
                }

                continuation.resume(returning: Array(found.values))
            }
        }
    }

    private func discoverViaSubnetProbe(webPort: Int, token: String) async -> [DiscoveredHost] {
        guard let net = Self.currentWiFiNetwork() else { return [] }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 0.75
        cfg.timeoutIntervalForResource = 0.9
        cfg.httpMaximumConnectionsPerHost = 1
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: cfg)
        defer { session.invalidateAndCancel() }

        let octets = (1...254).filter { $0 != net.lastOctet }
        let batchSize = 48
        var found: [DiscoveredHost] = []

        var index = 0
        while index < octets.count {
            let end = min(index + batchSize, octets.count)
            let slice = Array(octets[index..<end])
            index = end

            let batchHits = await withTaskGroup(of: DiscoveredHost?.self, returning: [DiscoveredHost].self) { group in
                for octet in slice {
                    let ip = "\(net.subnetPrefix).\(octet)"
                    group.addTask {
                        await Self.probeHost(session: session, ip: ip, port: webPort, token: token)
                    }
                }
                var hits: [DiscoveredHost] = []
                for await item in group {
                    if let h = item { hits.append(h) }
                }
                return hits
            }
            found.append(contentsOf: batchHits)
            if !found.isEmpty { break }
        }
        return found
    }

    private static func probeHost(session: URLSession, ip: String, port: Int, token: String) async -> DiscoveredHost? {
        guard let url = URL(string: "http://\(ip):\(port)/api/status") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        if !token.isEmpty {
            req.setValue(token, forHTTPHeaderField: "X-Token")
        }
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return nil }
            if http.statusCode == 401 {
                if let act = try? JSONDecoder().decode(ActionResponse.self, from: data), act.authRequired == true {
                    return DiscoveredHost(name: ip, address: ip, port: port, bootId: nil, authRequired: true)
                }
                return nil
            }
            guard (200...299).contains(http.statusCode) else { return nil }
            if let status = try? JSONDecoder().decode(StatusResponse.self, from: data) {
                return DiscoveredHost(
                    name: status.host,
                    address: ip,
                    port: port,
                    bootId: status.bootId,
                    authRequired: false
                )
            }
            return nil
        } catch {
            return nil
        }
    }

    static func currentWiFiNetwork() -> LocalNetworkInfo? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var fallback: LocalNetworkInfo?
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            defer { ptr = current.pointee.ifa_next }
            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & (IFF_UP | IFF_RUNNING)) == (IFF_UP | IFF_RUNNING),
                  (flags & IFF_LOOPBACK) == 0,
                  let sa = current.pointee.ifa_addr,
                  sa.pointee.sa_family == UInt8(AF_INET) else { continue }

            let name = String(cString: current.pointee.ifa_name)
            var addrIn = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            var ipBuf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &addrIn, &ipBuf, socklen_t(INET_ADDRSTRLEN))
            let ipStr = String(cString: ipBuf)
            let parts = ipStr.split(separator: ".")
            guard parts.count == 4, let last = Int(parts[3]) else { continue }
            if ipStr.hasPrefix("169.254.") || ipStr.hasPrefix("127.") { continue }

            let prefix = "\(parts[0]).\(parts[1]).\(parts[2])"
            var bcastStr = "\(prefix).255"
            if let maskPtr = current.pointee.ifa_netmask {
                let maskVal = maskPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
                let bcastVal = (addrIn.s_addr & maskVal) | ~maskVal
                var bcastAddr = in_addr(s_addr: bcastVal)
                var bBuf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                inet_ntop(AF_INET, &bcastAddr, &bBuf, socklen_t(INET_ADDRSTRLEN))
                bcastStr = String(cString: bBuf)
            }

            let info = LocalNetworkInfo(ipAddress: ipStr, subnetPrefix: prefix, broadcastAddress: bcastStr, lastOctet: last)
            if name == "en0" { return info }
            if fallback == nil { fallback = info }
        }
        return fallback
    }
}
