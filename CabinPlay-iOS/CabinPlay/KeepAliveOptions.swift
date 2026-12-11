// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 后台保持三条腿的开关（0.1.9 构建 3，StikDebug 三种方式全搬过来）：
// 静音音频、后台定位、实时活动。设置页「后台保持」卡里的三个开关
// 与这里是同一套键，拨动即时生效（会话在跑时当场起停对应的腿，
// 见 LocalCarPlaySession 的 applyKeepAliveOptions）。
//
// 默认值是「现有用户什么都不变」：静音音频本来就一直开着，保持开；
// 定位与实时活动是新腿，默认关，用户自己打开才生效。store 可注入
// 是为了单测（测试用独立的 UserDefaults 套件，不碰标准库）。

import Foundation

struct KeepAliveOptions {
    static let audioKey = "cabinplay.keepAlive.audio"
    static let locationKey = "cabinplay.keepAlive.location"
    static let liveActivityKey = "cabinplay.keepAlive.liveActivity"

    static let shared = KeepAliveOptions()

    let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
    }

    /// 静音音频腿：默认开（0.1.9 构建 2 及以前的行为就是一直开）。
    var audioEnabled: Bool {
        store.object(forKey: Self.audioKey) as? Bool ?? true
    }

    /// 后台定位腿：默认关。打开时设置页当场申请「始终」定位授权。
    var locationEnabled: Bool {
        store.object(forKey: Self.locationKey) as? Bool ?? false
    }

    /// 实时活动腿：默认关。打开时设置页先查系统级总开关。
    var liveActivityEnabled: Bool {
        store.object(forKey: Self.liveActivityKey) as? Bool ?? false
    }
}
