// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// CarLife 协议层的离线自检：没有车机时，至少把帧头拼装/拆包与 protobuf
// 读写这两件最容易「看起来很对、实际一字节错」的事测住。

import XCTest
@testable import CabinPlay

final class CarLifeProtocolTests: XCTestCase {

    func testCommandChannelRoundTrip() throws {
        let message = CarLifeMessage(channel: 1, id: 65_540, payload: Data([0x0A, 0x03, 0x41, 0x42, 0x43]))
        var buffer = try CarLifeFraming.encode(message)
        let parsed = try CarLifeFraming.take(from: &buffer, channel: 1)
        XCTAssertEqual(parsed?.id, 65_540)
        XCTAssertEqual(parsed?.channel, 1)
        XCTAssertEqual(parsed?.payload, message.payload)
        XCTAssertTrue(buffer.isEmpty, "整帧应全部消费")
    }

    func testVideoChannelRoundTripKeepsLongPayload() throws {
        let payload = Data((0..<3000).map { UInt8($0 % 251) })
        let message = CarLifeMessage(channel: 2, id: 131_073, payload: payload)
        var buffer = try CarLifeFraming.encode(message)
        let parsed = try CarLifeFraming.take(from: &buffer, channel: 2)
        XCTAssertEqual(parsed?.id, 131_073)
        XCTAssertEqual(parsed?.payload.count, payload.count)
        XCTAssertTrue(buffer.isEmpty)
    }

    func testIncompleteFrameIsLeftInBuffer() throws {
        let message = CarLifeMessage(channel: 1, id: 65_611, payload: Data(repeating: 7, count: 64))
        let full = try CarLifeFraming.encode(message)
        var buffer = full.prefix(full.count - 10)
        XCTAssertNil(try CarLifeFraming.take(from: &buffer, channel: 1), "缺字节时不应产出半帧")
        XCTAssertEqual(buffer.count, full.count - 10, "缺字节时必须原样留在缓冲里等下一批")
    }

    func testFramingRejectsOverLimitLength() throws {
        // 12 字节头的通道（视频通道 2）：长度字段声称 4 MB + 1。接收
        // 侧上限是 4 MB（CarLifeFraming.take 的 payload_too_large），
        // 超限必须当场抛错，而不是先把缓冲攒到声称的长度再说——否
        // 则车机发一个假头就能让接收缓冲无界涨。
        var buffer = Data([0x00, 0x40, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertThrowsError(try CarLifeFraming.take(from: &buffer, channel: 2)) { error in
            XCTAssertEqual((error as? CarLifeError)?.errorDescription, "payload_too_large")
        }
    }

    func testFramingAcceptsExactlyAtLimitHeader() throws {
        // 恰好 4 MB 的头是合法的，只是还没收齐：不抛错、不产出半帧，
        // 原样留在缓冲里等下一批（与超限拒绝是一对边界）。
        var buffer = Data([0x00, 0x40, 0x00, 0x00, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertNil(try CarLifeFraming.take(from: &buffer, channel: 2))
        XCTAssertEqual(buffer.count, 12)
    }

    func testAuthenticateMatchesKnownVector() throws {
        // 期望值按代码自己的拼法离线算出，不是编的：authenticate 的
        // 输入是 "CARLIFE" + brand + model + sdk + challenge 去掉
        // "2.0;" 前缀的部分。brand/model/sdk 用会话里写死的那组
        // （CabinPlay/Relay/1），challenge 取 "2.0;0123456789abcdef"，
        // 拼起来是 "CARLIFECabinPlayRelay10123456789abcdef"，其标准
        // MD5 为 6b09b13dab2ed86a57d1f7b8057ab6ef（与 CryptoKit 的
        // Insecure.MD5 同算法，已用独立工具核对）。
        let digest = try CarLifeCrypto.authenticate(
            brand: "CabinPlay", model: "Relay", sdk: "1", challenge: "2.0;0123456789abcdef")
        XCTAssertEqual(digest, "6b09b13dab2ed86a57d1f7b8057ab6ef")
    }

    func testAuthenticateRejectsForeignChallenge() throws {
        // 不是 "2.0;" 开头的挑战串不受支持，必须抛错而不是照拼。
        XCTAssertThrowsError(try CarLifeCrypto.authenticate(
            brand: "CabinPlay", model: "Relay", sdk: "1", challenge: "1.0;0123456789abcdef")) { error in
            XCTAssertEqual((error as? CarLifeError)?.errorDescription, "unsupported_auth_challenge")
        }
    }

    func testProtoRoundTrip() throws {
        let writer = CarLifeProtoWriter().text(1, "Android").number(2, 4).text(4, "CabinPlay")
        let parsed = try CarLifeProto(parsing: writer.data)
        XCTAssertEqual(parsed.text(1), "Android")
        XCTAssertEqual(parsed.number(2), 4)
        XCTAssertEqual(parsed.text(4), "CabinPlay")
    }
}
