import Darwin
import Foundation
import SystemConfiguration

public protocol NetworkReading: AnyObject {
    func sample(at time: TimeInterval) -> (sample: NetworkSample, deltaBytes: UInt64)?
}

/// Throughput of the primary network interface only, so VPN tunnels are not counted twice.
/// The first call (and the first call after the primary interface changes) returns nil.
public final class NetworkReader: NetworkReading {
    private let store = SCDynamicStoreCreate(nil, "MiniTray" as CFString, nil, nil)
    private var down = CounterDelta()
    private var up = CounterDelta()
    private var lastTotal: UInt64?
    private var interface: String?
    private var displayNames: [String: String] = [:]

    public init() {}

    public func sample(at time: TimeInterval) -> (sample: NetworkSample, deltaBytes: UInt64)? {
        guard let name = primaryInterface() else {
            switchInterface(to: nil)
            let idle = NetworkSample(interfaceName: nil, displayName: nil, downBytesPerSecond: 0, upBytesPerSecond: 0, todayBytes: 0)
            return (idle, 0)
        }
        if name != interface { switchInterface(to: name) }
        guard let counters = Self.counters(for: name) else { return nil }

        let total = counters.received &+ counters.sent
        let delta = lastTotal.map { total >= $0 ? total - $0 : 0 } ?? 0
        lastTotal = total
        // Both counters must record their baseline on every call, so evaluate both before checking.
        let downRate = down.rate(current: counters.received, at: time)
        let upRate = up.rate(current: counters.sent, at: time)
        guard let downRate, let upRate else { return nil }
        let sample = NetworkSample(interfaceName: name, displayName: displayName(for: name),
                                   downBytesPerSecond: downRate, upBytesPerSecond: upRate, todayBytes: 0)
        return (sample, delta)
    }

    private func switchInterface(to name: String?) {
        interface = name
        down.reset()
        up.reset()
        lastTotal = nil
    }

    private func primaryInterface() -> String? {
        for key in ["State:/Network/Global/IPv4", "State:/Network/Global/IPv6"] {
            if let value = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
               let name = value["PrimaryInterface"] as? String {
                return name
            }
        }
        return nil
    }

    private func displayName(for bsdName: String) -> String? {
        if let cached = displayNames[bsdName] { return cached }
        let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        let match = interfaces.first { SCNetworkInterfaceGetBSDName($0) as String? == bsdName }
        let name = match.flatMap { SCNetworkInterfaceGetLocalizedDisplayName($0) as String? }
        displayNames[bsdName] = name ?? bsdName
        return displayNames[bsdName]
    }

    /// 64-bit byte counters from the routing socket (`if_data64`), which do not wrap at 4 GB.
    private static func counters(for name: String) -> (received: UInt64, sent: UInt64)? {
        let index = if_nametoindex(name)
        guard index != 0 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, Int32(index)]
        var length = 0
        guard sysctl(&mib, u_int(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, u_int(mib.count), &buffer, &length, nil, 0) == 0 else { return nil }

        return buffer.withUnsafeBytes { raw -> (UInt64, UInt64)? in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let info = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if info.ifm_index == UInt16(index) {
                        return (info.ifm_data.ifi_ibytes, info.ifm_data.ifi_obytes)
                    }
                }
                guard header.ifm_msglen > 0 else { break }
                offset += Int(header.ifm_msglen)
            }
            return nil
        }
    }
}
