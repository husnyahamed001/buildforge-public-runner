import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

struct NetworkEndpoint: Identifiable, Hashable, Codable {
    let id: String
    let label: String
    let url: String
    let interfaceName: String
    let kind: String // "wifi", "hotspot", "usb"
}

enum NetworkUtils {
    /// Returns all active local endpoints across Wi-Fi (en0), Personal Hotspot/USB (bridge100),
    /// and direct USB cable forwarding (localhost via iproxy).
    static func activeEndpoints(port: UInt16) -> [NetworkEndpoint] {
        var endpoints: [NetworkEndpoint] = []

        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr {
            defer { freeifaddrs(ifaddr) }

            var wifiIP: String?
            var hotspotIP: String?

            var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
            while let current = ptr {
                let interface = current.pointee
                if let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                    let name = String(cString: interface.ifa_name)
                    if name == "en0" || name == "bridge100" {
                        var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        let result = getnameinfo(
                            addr,
                            socklen_t(addr.pointee.sa_len),
                            &hostname,
                            socklen_t(hostname.count),
                            nil,
                            0,
                            NI_NUMERICHOST
                        )
                        if result == 0 {
                            let ip = String(cString: hostname)
                            if name == "en0" {
                                wifiIP = ip
                            } else if name == "bridge100" {
                                hotspotIP = ip
                            }
                        }
                    }
                }
                ptr = interface.ifa_next
            }

            if let wifiIP {
                endpoints.append(NetworkEndpoint(
                    id: "wifi",
                    label: "Wi-Fi",
                    url: "http://\(wifiIP):\(port)",
                    interfaceName: "en0",
                    kind: "wifi"
                ))
            }

            if let hotspotIP {
                endpoints.append(NetworkEndpoint(
                    id: "hotspot",
                    label: "USB / Hotspot",
                    url: "http://\(hotspotIP):\(port)",
                    interfaceName: "bridge100",
                    kind: "hotspot"
                ))
            }
        }

        // Always expose USB Direct (iproxy) endpoint for Lightning cable forwarding
        endpoints.append(NetworkEndpoint(
            id: "usb",
            label: "USB Cable (iproxy)",
            url: "http://localhost:\(port)",
            interfaceName: "lo0",
            kind: "usb"
        ))

        return endpoints
    }

    /// Returns the preferred local IPv4 address (Wi-Fi first, then Hotspot/USB).
    static func localIPAddress() -> String? {
        let all = activeEndpoints(port: 8080)
        if let primary = all.first(where: { $0.kind == "wifi" || $0.kind == "hotspot" }),
           let host = URL(string: primary.url)?.host {
            return host
        }
        return nil
    }

    static func freeDiskSpaceBytes() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let important = values?.volumeAvailableCapacityForImportantUsage {
            return important
        }
        if let available = values?.volumeAvailableCapacity {
            return Int64(available)
        }
        return 0
    }

    static func generateQRCode(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    static func generatePIN() -> String {
        String(format: "%04d", Int.random(in: 1000...9999))
    }
}
