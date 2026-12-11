// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 后台保活单选方式的纯逻辑测试（0.2.0 构建 1）：方式默认值与持久化、
// 不认识的值回落、每种方式跑哪几条腿、实时活动状态文案、定位腿的
// 起停判定。定位授权弹窗与 ActivityKit 的呈现/收掉走系统回调，
// 模拟器上不可控，不进单测。

import CoreLocation
import XCTest
@testable import CabinPlay

final class KeepAliveOptionsTests: XCTestCase {
    private var suite: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = UserDefaults(suiteName: "cabinplay.keepAlive.tests")!
        suite.removePersistentDomain(forName: "cabinplay.keepAlive.tests")
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: "cabinplay.keepAlive.tests")
        super.tearDown()
    }

    /// 默认值 = 现有用户什么都不变：静音音频本来就一直开着。
    func testDefaults() {
        let options = KeepAliveOptions(store: suite)
        XCTAssertEqual(options.method, .silentAudio)
    }

    func testPersistedValues() {
        for method in KeepAliveMethod.allCases {
            suite.set(method.rawValue, forKey: KeepAliveOptions.methodKey)
            XCTAssertEqual(KeepAliveOptions(store: suite).method, method)
        }
    }

    /// 不认识的旧值回落到静音音频，不让保活断掉。
    func testUnknownRawValueFallsBackToSilentAudio() {
        suite.set("notARealMethod", forKey: KeepAliveOptions.methodKey)
        XCTAssertEqual(KeepAliveOptions(store: suite).method, .silentAudio)
    }

    /// 每种方式跑哪几条腿：一次只用一种；选实时活动时静音音频
    /// 仍一起跑（照 StikDebug 的做法），不是纯替代。
    func testLegPlan() {
        XCTAssertTrue(KeepAliveMethod.silentAudio.runsAudio)
        XCTAssertFalse(KeepAliveMethod.silentAudio.runsLocation)
        XCTAssertFalse(KeepAliveMethod.silentAudio.runsLiveActivity)

        XCTAssertFalse(KeepAliveMethod.backgroundLocation.runsAudio)
        XCTAssertTrue(KeepAliveMethod.backgroundLocation.runsLocation)
        XCTAssertFalse(KeepAliveMethod.backgroundLocation.runsLiveActivity)

        XCTAssertTrue(KeepAliveMethod.liveActivities.runsAudio)
        XCTAssertFalse(KeepAliveMethod.liveActivities.runsLocation)
        XCTAssertTrue(KeepAliveMethod.liveActivities.runsLiveActivity)
    }

    func testLiveActivityStatusText() {
        XCTAssertEqual(
            KeepAliveActivityAttributes.ContentState(connected: true).statusText,
            "已连接")
        XCTAssertEqual(
            KeepAliveActivityAttributes.ContentState(connected: false).statusText,
            "正在连接…")
    }

    /// 定位腿只在「会话持有中＋选了后台定位＋系统给了始终」时跑。
    func testLocationLegGate() {
        XCTAssertTrue(BackgroundLocationKeepAlive.shouldRun(
            holders: 1, enabled: true, authorization: .authorizedAlways))
        XCTAssertFalse(BackgroundLocationKeepAlive.shouldRun(
            holders: 0, enabled: true, authorization: .authorizedAlways))
        XCTAssertFalse(BackgroundLocationKeepAlive.shouldRun(
            holders: 1, enabled: false, authorization: .authorizedAlways))
        XCTAssertFalse(BackgroundLocationKeepAlive.shouldRun(
            holders: 1, enabled: true, authorization: .authorizedWhenInUse))
        XCTAssertFalse(BackgroundLocationKeepAlive.shouldRun(
            holders: 1, enabled: true, authorization: .denied))
    }
}
