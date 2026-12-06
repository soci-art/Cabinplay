import Foundation

/// iAP2 accessory identification and wireless session request fields.
public enum AccessoryMessages {
    public struct WiFi {
        public let ssid: String
        public let password: String
        public let channel: UInt8
        public init(ssid: String, password: String, channel: UInt8 = 36) throws {
            guard (1...32).contains(ssid.utf8.count), !ssid.contains("\0"),
                  password.isEmpty || ((8...63).contains(password.utf8.count) && !password.contains("\0")),
                  (1...196).contains(channel) else {
                throw ProtocolError.malformed("Wi-Fi name, password or channel")
            }
            self.ssid = ssid; self.password = password; self.channel = channel
        }
    }
    private static func string(_ id: UInt16, _ value: String) -> IAP2Parameter {
        IAP2Parameter(id: id, value: Data(value.utf8) + Data([0]))
    }
    private static func group(_ id: UInt16, _ values: [IAP2Parameter]) throws -> IAP2Parameter {
        IAP2Parameter(id: id, value: try values.reduce(into: Data()) { $0.append(try $1.encoded()) })
    }
    public static func identification(name: String, deviceID: String, serial: String = "SN000001") throws -> IAP2Message {
        let mac = deviceID.split(separator: ":").compactMap { UInt8($0, radix: 16) }
        guard mac.count == 6 else { throw ProtocolError.malformed("accessory device ID") }
        var fields = [string(0, name), string(1, "CP-Receiver-1"), string(2, "OEM"), string(3, serial),
            string(4, "1.0.0"), string(5, "1.0.0"),
            IAP2Parameter(id: 6, value: Data([0x43, 1])), IAP2Parameter(id: 7, value: Data([0x43, 0])),
            IAP2Parameter(id: 8, value: Data([0])), IAP2Parameter(id: 9, value: Data([0, 0])),
            string(12, "en"), string(13, "en")]
        fields.append(try group(16, [IAP2Parameter(id: 0, value: Data([0, 1])), string(1, "USBHost"),
            IAP2Parameter(id: 2, value: Data()), IAP2Parameter(id: 3, value: Data([1])), IAP2Parameter(id: 4, value: Data())]))
        fields.append(try group(17, [IAP2Parameter(id: 0, value: Data([0, 2])), string(1, "Bluetooth"),
            IAP2Parameter(id: 2, value: Data()), IAP2Parameter(id: 3, value: Data(mac))]))
        fields.append(try group(24, [IAP2Parameter(id: 0, value: Data([0, 3])), string(1, "WiFiCarPlay"),
            IAP2Parameter(id: 2, value: Data()), IAP2Parameter(id: 4, value: Data())]))
        return IAP2Message(id: 0x1d01, parameters: fields)
    }
    /// iAP2 无线安全类型（0x5703 与 0x4301 共用一张表）：0 无、
    /// 2 WPA/WPA2。由密码有无推导，与 DiPlay 的 Iap2WirelessSecurity
    /// 枚举逐值对过（NONE 0、WEP 1、WPA_WPA2 2、WPA3_TRANSITION 3、
    /// WPA3_ONLY 4）。
    static func securityValue(forPassword password: String) -> UInt8 {
        password.isEmpty ? 0 : 2
    }

    /// 0x5703 配件 Wi-Fi 配置：把网络名/密码/安全类型/信道单独交代
    /// 给系统。参考实现（DiPlay）里凭据走这条、0x4301 只报端点；
    /// 本栈以往只把 Wi-Fi 组塞在 0x4301 里，iOS 17/27 不挑，但
    /// iOS 18 两位用户（18.2.1/18.5）在认证通过后永不回连——
    /// 2026-12-05 起补发这条做对照实验（Grace 令）。参数号与
    /// DiPlay 的 accessoryWiFiConfiguration 逐个对齐：1 名字、
    /// 2 密码、3 安全类型、4 信道（0 号 AP 地址提示是可选项，
    /// 本轮不带）。
    public static func wifiConfiguration(ssid: String, password: String, channel: UInt8) throws -> IAP2Message {
        _ = try WiFi(ssid: ssid, password: password, channel: channel)
        return IAP2Message(id: 0x5703, parameters: [
            string(1, ssid), string(2, password),
            IAP2Parameter(id: 3, value: Data([securityValue(forPassword: password)])),
            IAP2Parameter(id: 4, value: Data([channel]))])
    }

    public static func startSession(address: String, port: UInt16, deviceID: String, wifi: WiFi? = nil) throws -> IAP2Message {
        // sendCarPlayStartSessionManual calls appendU32TLV for parameter 2.
        let portBytes = Data([0, 0, UInt8(truncatingIfNeeded: port >> 8), UInt8(truncatingIfNeeded: port)])
        var fields = [try group(0, [string(0, address)])]
        if let wifi {
            // Wireless group with single-byte channel and security fields.
            fields.append(try group(1, [string(0, wifi.ssid), string(1, wifi.password),
                IAP2Parameter(id: 2, value: Data([wifi.channel])), string(3, address),
                IAP2Parameter(id: 4, value: Data([securityValue(forPassword: wifi.password)]))]))
        }
        fields += [IAP2Parameter(id: 2, value: portBytes), string(3, deviceID), string(4, ""), string(5, "509.11")]
        return IAP2Message(id: 0x4301, parameters: fields)
    }
}
