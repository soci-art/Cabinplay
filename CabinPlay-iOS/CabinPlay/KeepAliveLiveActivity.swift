// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 实时活动腿（0.1.9 构建 3）：会话在跑时切后台，锁屏和灵动岛上
// 显示一个连接状态卡（CabinPlay · 已连接 / 正在连接…），回前台
// 自动收掉。
//
// 呈现时机：willResignActive 时才现（App 还在前台时不占地方），
// willEnterForeground 时收掉；didBecomeActive 时也要收——来电话、
// 拉控制中心这种短暂切走不会进后台，回来只发 didBecomeActive，
// 不补这一个卡片会赖在灵动岛和锁屏上（0.2.0 构建 3 修）。
// 静音音频那条腿照常一起跑（选实时活动时两条腿并行）。状态由会话
// 在控制连接连上时调 update(connected:) 刷新。
//
// 主线程专用（通知都走 .main 队列；ActivityKit 的 request/update/end
// 也都在主线程调）。每路会话各持一个实例，CarLink 与 CarLife 互斥、
// 同一时间最多一路在跑，不会同时出现两个活动。

import ActivityKit
import UIKit

final class KeepAliveLiveActivity {
    private var activity: Activity<KeepAliveActivityAttributes>?
    private var sessionActive = false
    private var connected = false
    private var observers: [NSObjectProtocol] = []
    var onLog: ((String) -> Void)?

    init() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.willResignActiveNotification,
                               object: nil, queue: .main) { [weak self] _ in
                self?.present()
            },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification,
                               object: nil, queue: .main) { [weak self] _ in
                self?.end()
            },
            center.addObserver(forName: UIApplication.didBecomeActiveNotification,
                               object: nil, queue: .main) { [weak self] _ in
                self?.end()
            },
        ]
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// 会话启动/停止时调用：停掉就立刻收掉活动。
    func setSessionActive(_ active: Bool) {
        sessionActive = active
        if !active { end() }
    }

    /// 控制连接连上/断开时刷新卡片状态（没在显示时只记下来）。
    func update(connected: Bool) {
        self.connected = connected
        guard let activity else { return }
        Task {
            await activity.update(
                ActivityContent(state: .init(connected: connected), staleDate: nil))
        }
    }

    private func present() {
        guard sessionActive, activity == nil,
              KeepAliveOptions.shared.method.runsLiveActivity else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            onLog?(CWL("实时活动未开启：系统里没开实时活动，去设置里打开"))
            return
        }
        do {
            activity = try Activity.request(
                attributes: KeepAliveActivityAttributes(),
                content: ActivityContent(state: .init(connected: connected),
                                         staleDate: nil),
                pushType: nil)
            onLog?(CWL("实时活动已显示"))
        } catch {
            onLog?(CWL("实时活动显示失败：\(error.localizedDescription)"))
        }
    }

    private func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
