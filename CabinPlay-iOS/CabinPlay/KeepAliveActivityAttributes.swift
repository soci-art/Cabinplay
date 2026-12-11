// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 实时活动的属性（0.1.9 构建 3）：App 与 KeepAliveWidget 扩展共用，
// 所以这个文件不引用任何 App 自己的类型（只用 ActivityKit/Foundation），
// 两边目标都把它编进去（App 目标整目录包含；扩展目标在 project.yml
// 里单列这个文件）。

import ActivityKit
import Foundation

struct KeepAliveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// true = 已连上车机；false = 还在等回连。
        var connected: Bool

        var statusText: String {
            connected ? "已连接" : "正在连接…"
        }
    }

    var title: String = "CabinPlay"
}
