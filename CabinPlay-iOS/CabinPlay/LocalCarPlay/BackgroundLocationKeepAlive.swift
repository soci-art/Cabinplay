// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 后台定位腿（0.1.9 构建 3，从 StikDebug 的 BackgroundLocationManager
// 搬过来）：CLLocationManager 常驻后台，精度 3 公里、距离过滤拉到
// 最大——管理器跑着就行，几乎不真的取定位，只靠它撑住 `location`
// 后台模式，让会话在回桌面/锁屏后不被系统挂起。
//
// 与静音音频不同的是这条腿要「始终」定位授权：方式在设置页一切换
// 就当场申请（requestAuthorization），不等到会话开始。授权结果经
// 通知发回设置页：被拒绝 → 方式切回静音音频并提示去系统设置；只给了
// 「使用期间」→ 方式先留着，提示去系统设置改「始终」，改好后
// 这条腿自动起效（delegate 回调里 refresh）。
//
// 单例＋引用计数：CarLink 与 CarLife 各有自己的 LocalCarPlaySession，
// 但两条线互斥、同一时间最多一路在跑；holders 记有几路会话在持有，
// 最后一路停掉才真的停定位。shouldRun 是纯判定，单测直接测它。

import CoreLocation
import Foundation

final class BackgroundLocationKeepAlive: NSObject, CLLocationManagerDelegate {
    static let shared = BackgroundLocationKeepAlive()

    /// 授权被拒绝/受限制：设置页收到后把方式切回静音音频并弹提示。
    static let authorizationDeniedNotification =
        Notification.Name("cabinplay.locationKeepAlive.authorizationDenied")
    /// 只给了「使用期间」：方式留着，提示用户去系统设置改「始终」。
    static let authorizationWhenInUseNotification =
        Notification.Name("cabinplay.locationKeepAlive.authorizationWhenInUse")

    private let manager = CLLocationManager()
    private var holders = 0
    private(set) var isRunning = false
    var onLog: ((String) -> Void)?

    /// 当前定位授权（供会话算实际方式：选了后台定位但已被拒/受限时
    /// 回落到静音音频，见 LocalCarPlaySession.effectiveKeepAliveMethod）。
    var authorizationStatus: CLAuthorizationStatus {
        manager.authorizationStatus
    }

    override init() {
        super.init()
        manager.delegate = self
        // 3 公里精度＋最大距离过滤：StikDebug 同款，管理器跑着就行，
        // 几乎不取定位（定位只在后台保活时用，不记录位置、不上传）。
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.distanceFilter = .greatestFiniteMagnitude
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
    }

    /// 纯判定（单测覆盖）：会话持有中＋选了后台定位＋系统给了「始终」才跑。
    static func shouldRun(holders: Int, enabled: Bool,
                           authorization: CLAuthorizationStatus) -> Bool {
        holders > 0 && enabled && authorization == .authorizedAlways
    }

    /// 设置页切换到后台定位时调用：授权当场就要，不等会话开始。
    /// 已是「使用期间」时再调一次，系统会弹升「始终」的提示。
    func requestAuthorization() {
        switch manager.authorizationStatus {
        case .authorizedAlways:
            break
        case .notDetermined, .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        case .denied, .restricted:
            NotificationCenter.default.post(
                name: Self.authorizationDeniedNotification, object: nil)
        @unknown default:
            break
        }
    }

    /// 会话启动时持有一次；返回这条腿当下有没有真的跑起来（没授权
    /// 时返回 false，但持有计数照记，授权一到就自动起效）。
    @discardableResult
    func start() -> Bool {
        holders += 1
        refresh()
        return isRunning
    }

    /// 会话停止时释放一次；最后一路释放才真的停定位。
    func stop() {
        holders = max(holders - 1, 0)
        refresh()
    }

    private func refresh() {
        let should = Self.shouldRun(
            holders: holders,
            enabled: KeepAliveOptions.shared.method.runsLocation,
            authorization: manager.authorizationStatus)
        if should, !isRunning {
            manager.startUpdatingLocation()
            isRunning = true
            onLog?(CWL("后台定位保持已开启"))
        } else if !should, isRunning {
            manager.stopUpdatingLocation()
            isRunning = false
            onLog?(CWL("后台定位保持已停止"))
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .denied, .restricted:
            NotificationCenter.default.post(
                name: Self.authorizationDeniedNotification, object: nil)
        case .authorizedWhenInUse:
            // 方式还选着后台定位（或会话正持有）：提醒去系统设置改
            // 「始终」，方式留着，改好后 refresh 自动起效。
            if KeepAliveOptions.shared.method.runsLocation || holders > 0 {
                NotificationCenter.default.post(
                    name: Self.authorizationWhenInUseNotification, object: nil)
            }
        default:
            break
        }
        refresh()
    }
}
