// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 实时活动小组件（0.1.9 构建 3）：只显示连接状态，不放操作入口。
// 锁屏上是「车标 + CabinPlay + 已连接/正在连接…」一行；灵动岛紧凑
// 态是车标 + 短状态，展开态再加一行完整状态。内容由 App 侧的
// KeepAliveLiveActivity 在切后台/回前台时呈现与收掉。

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct KeepAliveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KeepAliveActivityAttributes.self) { context in
            HStack(spacing: 10) {
                Image(systemName: "car.fill")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("CabinPlay")
                        .font(.headline)
                    Text(context.state.statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.6))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "car.fill")
                        .font(.title3)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.statusText)
                        .font(.subheadline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("CabinPlay · \(context.state.statusText)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "car.fill")
            } compactTrailing: {
                Text(context.state.connected ? "已连" : "连接中")
                    .font(.caption)
            } minimal: {
                Image(systemName: "car.fill")
            }
        }
    }
}
