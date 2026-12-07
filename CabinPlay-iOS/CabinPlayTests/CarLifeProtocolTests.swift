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

    func testAuthResponseMatchesMD5Vector() {
        // 期望值按代码自己的拼法离线算出，不是编的："2.0;" 支的输入是
        // "CARLIFE" + brand + model + sdk + challenge 去掉 "2.0;" 前缀的部分。
        // brand/model/sdk 用会话里写死的那组（CabinPlay/Relay/1），challenge
        // 取 "2.0;0123456789abcdef"，拼起来是
        // "CARLIFECabinPlayRelay10123456789abcdef"，其标准 MD5 为
        // 6b09b13dab2ed86a57d1f7b8057ab6ef（与 CryptoKit 的 Insecure.MD5
        // 同算法，已用独立工具核对）。
        let digest = CarLifeCrypto.authResponse(
            brand: "CabinPlay", model: "Relay", sdk: "1", challenge: "2.0;0123456789abcdef")
        XCTAssertEqual(digest, "6b09b13dab2ed86a57d1f7b8057ab6ef")
    }

    func testAuthResponseSignsVersionedChallenge() {
        // RSA 支：带 "_" 的挑战经 versionVerify 处理后，用百度 PrivateKeyManager
        // 的私钥做 PKCS#1 v1.5 私钥加密（确定性运算，无随机数）。期望值离线
        // 用同一把钥匙独立算出（纯整数运算核对过模数 1024 位、e=65537）。
        // "a1b2c3_2.1.0"：对方版本 2.1.0 低于本机声明的 4.0.0，原样签。
        XCTAssertEqual(
            CarLifeCrypto.authResponse(brand: "CabinPlay", model: "Relay", sdk: "1", challenge: "a1b2c3_2.1.0"),
            "ZMj0WRN+Zmhlfqr9bUJa9hKUlV2yhu7XYtYOWGFskVy1F8zNTaj3s55leYTT0QAg95GC3biCqr2X12cksnZDb2xMDzQnfq+ghyQYbWPFd6Xn60icfVVOcQykzib+9IFnvn2WHRxrYeBe5OJjC9OT3nvUxKvZl7ac5jN7XAbQWb8=")
        // "xyz_9.9.9"：对方版本更高，versionVerify 先降成 "xyz_00.00.00" 再签。
        XCTAssertEqual(
            CarLifeCrypto.authResponse(brand: "CabinPlay", model: "Relay", sdk: "1", challenge: "xyz_9.9.9"),
            "SdcNJZ2MLXjZTemyWpbaBgIVrGojZtENrm8UKkFNDjscqZrzv8t3HKPB+Kh2Wq0MyNHoAZkYl+cqAC4QeOYaoryWTi93qbDQQ//WK/wb1w3kYNr1hpOxHN0EliX9I5mvJC0C3/lGqaa0fMBvMeCFxFvA1nTOuYhGsWaISDCZS98=")
    }

    func testAuthResponseStaysSilentOnUnversionedChallenge() {
        // 既不是 "2.0;" 开头、又不带 "_" 的挑战（如 Mobis 的 "1"）：百度原版的
        // versionVerify 在缺 "_" 时直接出错、响应根本发不出来——照原版沉默，
        // 返回 nil 而不是抛错。会话层收到 nil 不作答、会话不关。
        XCTAssertNil(CarLifeCrypto.authResponse(
            brand: "CabinPlay", model: "Relay", sdk: "1", challenge: "1"))
        XCTAssertNil(CarLifeCrypto.authResponse(
            brand: "CabinPlay", model: "Relay", sdk: "1", challenge: "1.0;0123456789abcdef"))
    }

    func testVersionVerify() {
        // 对方版本更低或相等：原样；更高或位数对不上：后缀降成 "_00.00.00"；
        // 没有 "_"：原样返回（调用方在这种情况下根本不会走到签名支）。
        XCTAssertEqual(CarLifeCrypto.versionVerify("abc_2.1.0"), "abc_2.1.0")
        XCTAssertEqual(CarLifeCrypto.versionVerify("abc_4.0.0"), "abc_4.0.0")
        XCTAssertEqual(CarLifeCrypto.versionVerify("abc_9.9.9"), "abc_00.00.00")
        XCTAssertEqual(CarLifeCrypto.versionVerify("abc_1.2"), "abc_00.00.00")
        XCTAssertEqual(CarLifeCrypto.versionVerify("abc"), "abc")
    }

    func testProtoRoundTrip() throws {
        let writer = CarLifeProtoWriter().text(1, "Android").number(2, 4).text(4, "CabinPlay")
        let parsed = try CarLifeProto(parsing: writer.data)
        XCTAssertEqual(parsed.text(1), "Android")
        XCTAssertEqual(parsed.number(2), 4)
        XCTAssertEqual(parsed.text(4), "CabinPlay")
    }
}
