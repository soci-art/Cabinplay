// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 后台保持三条腿的纯逻辑测试（0.1.9 构建 3）：开关默认值与持久化、
// 实时活动状态文案、定位腿的起停判定。定位授权弹窗与 ActivityKit
// 的呈现/收掉走系统回调，模拟器上不可控，不进单测。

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

    /// 默认值 = 现有用户什么都不变：静音音频本来就一直开着，保持开；
    /// 定位与实时活动是新腿，默认关。
    func testDefaults() {
        let options = KeepAliveOptions(store: suite)
        XCTAssertTrue(options.audioEnabled)
        XCTAssertFalse(options.locationEnabled)
        XCTAssertFalse(options.liveActivityEnabled)
    }

    func testPersistedValues() {
        suite.set(false, forKey: KeepAliveOptions.audioKey)
        suite.set(true, forKey: KeepAliveOptions.locationKey)
        suite.set(true, forKey: KeepAliveOptions.liveActivityKey)
        let options = KeepAliveOptions(store: suite)
        XCTAssertFalse(options.audioEnabled)
        XCTAssertTrue(options.locationEnabled)
        XCTAssertTrue(options.liveActivityEnabled)
    }

    func testLiveActivityStatusText() {
        XCTAssertEqual(
            KeepAliveActivityAttributes.ContentState(connected: true).statusText,
            "已连接")
        XCTAssertEqual(
            KeepAliveActivityAttributes.ContentState(connected: false).statusText,
            "正在连接…")
    }

    /// 定位腿只在「会话持有中＋开关开着＋系统给了始终」时跑。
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
