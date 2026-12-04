// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 软件更新检查的纯逻辑测试：发行说明隐藏标记的解析、版本＋构建号
// 比较。这两处坏了不报错，只会静默地「查不到更新」，必须测住。

import XCTest
@testable import CabinPlay

/// UpdateChecker 是 @MainActor 类，它的静态方法跟着被主演员隔离，
/// 测试类不同样标 @MainActor 就调不到（构建 #36 实证）。
@MainActor
final class UpdateCheckerTests: XCTestCase {

    /// 标记在正文末尾（正常发版的样子）→ 读出版本与构建号。
    func testMarkerAtEndParses() {
        let body = "CabinPlay 0.1.4\n\n本版重点：……\n\n<!-- cabinplay-update: 0.1.4 2 -->"
        let info = UpdateChecker.parseBodyMarker(from: ["body": body])
        XCTAssertEqual(info?.version, "0.1.4")
        XCTAssertEqual(info?.build, 2)
    }

    /// 正文中间残留旧标记、末尾是本版标记 → 以末尾的为准。拼说明时
    /// 旧标记没删干净就是这个形态；读成旧的，新版会被报成「已是
    /// 最新」，所有人都收不到更新提示。
    func testStaleMarkerMidBodyLosesToEndMarker() {
        let body = "CabinPlay 0.1.4\n\n<!-- cabinplay-update: 0.1.3 1 -->\n\n正文……\n\n<!-- cabinplay-update: 0.1.4 1 -->"
        let info = UpdateChecker.parseBodyMarker(from: ["body": body])
        XCTAssertEqual(info?.version, "0.1.4")
        XCTAssertEqual(info?.build, 1)
    }

    /// 没有标记 → nil（检查会退回读 app-update.json，再没有就只比
    /// 版本号）。
    func testMissingMarkerReturnsNil() {
        XCTAssertNil(UpdateChecker.parseBodyMarker(from: ["body": "只有正文，没有标记"]))
        XCTAssertNil(UpdateChecker.parseBodyMarker(from: [:]))
    }

    /// 点分版本号逐段按数字比：0.1.10 比 0.1.9 新（不是字符串比，
    /// 字符串比会把 "10" 排在 "9" 前面得出反的结果）。
    func testVersionCompareNumericSegments() {
        XCTAssertTrue(UpdateChecker.isNewer(remoteVersion: "0.1.10", remoteBuild: nil,
                                            localVersion: "0.1.9", localBuild: 9))
        XCTAssertFalse(UpdateChecker.isNewer(remoteVersion: "0.1.9", remoteBuild: nil,
                                             localVersion: "0.1.10", localBuild: 1))
    }

    /// 版本相同、构建号更高 → 也算新版（同版替换靠这个才检得出）；
    /// 构建号相同则不算。
    func testSameVersionHigherBuildIsNewer() {
        XCTAssertTrue(UpdateChecker.isNewer(remoteVersion: "0.1.3", remoteBuild: 2,
                                            localVersion: "0.1.3", localBuild: 1))
        XCTAssertFalse(UpdateChecker.isNewer(remoteVersion: "0.1.3", remoteBuild: 1,
                                             localVersion: "0.1.3", localBuild: 1))
    }
}
