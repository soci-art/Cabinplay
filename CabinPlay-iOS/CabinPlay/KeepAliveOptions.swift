// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 后台保活方式（0.2.0 构建 1：单选切换，照 StikDebug 的
// KeepAliveMethod 枚举，一次只用一种。0.1.9 构建 3 是三个开关并列、
// 可以同时开，Grace 2026-12-11 纠正为单选）。
//
// 只存一个键 cabinplay.keepAlive.method，默认静音音频（＝0.1.9
// 构建 2 及以前的行为：一直开着）。不认识的旧值也回落到静音音频，
// 不让保活断掉。0.1.9 构建 3 的三个开关旧键不再读、不迁移——
// 构建 3 只发了几分钟，没人动过开关即等价静音音频。
// store 可注入是为了单测（测试用独立的 UserDefaults 套件，不碰标准库）。

import Foundation

enum KeepAliveMethod: String, CaseIterable {
    case silentAudio = "silentAudio"
    case backgroundLocation = "backgroundLocation"
    case liveActivities = "liveActivities"

    /// 静音音频腿：静音音频方式一直跑；选实时活动时也一起跑
    ///（StikDebug 选实时活动时静音音频仍一起跑，不是纯替代）。
    var runsAudio: Bool { self == .silentAudio || self == .liveActivities }

    /// 后台定位腿：只在选了后台定位时跑，还要系统给「始终」授权
    ///（见 BackgroundLocationKeepAlive.shouldRun）。
    var runsLocation: Bool { self == .backgroundLocation }

    /// 实时活动腿：只在选了实时活动时呈现，还要系统级总开关开着。
    var runsLiveActivity: Bool { self == .liveActivities }
}

struct KeepAliveOptions {
    static let methodKey = "cabinplay.keepAlive.method"

    static let shared = KeepAliveOptions()

    let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
    }

    var method: KeepAliveMethod {
        get {
            guard let raw = store.string(forKey: Self.methodKey) else {
                return .silentAudio
            }
            return KeepAliveMethod(rawValue: raw) ?? .silentAudio
        }
        set { store.set(newValue.rawValue, forKey: Self.methodKey) }
    }
}
