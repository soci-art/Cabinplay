// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 0x5703 配件 Wi-Fi 配置补发（iOS 18 回连对照实验）与信道换算的
// 纯逻辑测试：这两处坏了不报错，只会静默地发错字节，必须测住。

import XCTest
@testable import CabinPlay

final class WiFiConfigurationTests: XCTestCase {

    // MARK: freq（MHz）→ 信道换算

    /// 实测两台车都在 5180 → 信道 36（以前写死 36 蒙对的那个值）。
    func testChannelFrom5180Is36() {
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 5180), 36)
    }

    func testChannelFromOther5GHzFreqs() {
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 5200), 40)
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 5745), 149)
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 5805), 161)
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 5825), 165)
    }

    func testChannelFrom24GHzFreqs() {
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 2412), 1)
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 2437), 6)
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 2472), 13)
        XCTAssertEqual(LocalCarPlaySession.channel(forFreqMHz: 2484), 14)
    }

    /// 换算不出的频率一律 nil，调用方退回默认信道，绝不乱报一个。
    func testChannelFromUnknownFreqIsNil() {
        XCTAssertNil(LocalCarPlaySession.channel(forFreqMHz: 0))
        XCTAssertNil(LocalCarPlaySession.channel(forFreqMHz: 900))
        XCTAssertNil(LocalCarPlaySession.channel(forFreqMHz: 5955))
        XCTAssertNil(LocalCarPlaySession.channel(forFreqMHz: -5180))
    }

    // MARK: 0x5703 消息形状

    private func parameter(_ message: IAP2Message, _ id: UInt16) -> IAP2Parameter? {
        message.parameters.first { $0.id == id }
    }

    /// 参数号与 DiPlay 的 accessoryWiFiConfiguration 对齐：1 名字、
    /// 2 密码、3 安全类型、4 信道；本轮不带 0 号 AP 地址。
    func testWiFiConfigurationShape() throws {
        let message = try AccessoryMessages.wifiConfiguration(
            ssid: "DIRECT-ICCOA-131", password: "12345678", channel: 149)
        XCTAssertEqual(message.id, 0x5703)
        XCTAssertEqual(message.parameters.map { $0.id }, [1, 2, 3, 4])
        XCTAssertEqual(parameter(message, 1)?.value, Data("DIRECT-ICCOA-131".utf8) + Data([0]))
        XCTAssertEqual(parameter(message, 2)?.value, Data("12345678".utf8) + Data([0]))
        XCTAssertEqual(parameter(message, 4)?.value, Data([149]))
    }

    /// 有密码 → 安全类型 2（WPA/WPA2）；与 0x4301 里发的是同一个值。
    func testWiFiConfigurationSecurityWithPasswordIsWPA() throws {
        let message = try AccessoryMessages.wifiConfiguration(
            ssid: "DIRECT-ICCOA-131", password: "12345678", channel: 36)
        XCTAssertEqual(parameter(message, 3)?.value, Data([2]))
    }

    /// 无密码（明确标过的开放网络）→ 安全类型 0。
    func testWiFiConfigurationSecurityOpenIsNone() throws {
        let message = try AccessoryMessages.wifiConfiguration(
            ssid: "OpenNet", password: "", channel: 6)
        XCTAssertEqual(parameter(message, 3)?.value, Data([0]))
        XCTAssertEqual(parameter(message, 4)?.value, Data([6]))
    }

    /// 0x4301 与 0x5703 的安全类型必须同源同值，两边分家就会出现
    /// 一条说 WPA、一条说开放的自相矛盾。
    func testStartSessionSecurityMatchesWiFiConfiguration() throws {
        let wifi = try AccessoryMessages.WiFi(ssid: "DIRECT-ICCOA-131", password: "12345678", channel: 36)
        let session = try AccessoryMessages.startSession(
            address: "192.168.43.20", port: 7001, deviceID: "50:C3:A2:10:37:C3", wifi: wifi)
        let group = session.parameters.first { $0.id == 1 }
        let nested = try IAP2Parameter.parse(group?.value ?? Data())
        XCTAssertEqual(nested.first { $0.id == 4 }?.value, Data([2]))
        XCTAssertEqual(nested.first { $0.id == 2 }?.value, Data([36]))
    }
}
