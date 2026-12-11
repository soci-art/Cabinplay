// SPDX-FileCopyrightText: 2026 CabinPlay.org
// SPDX-License-Identifier: AGPL-3.0-only
//
// 设置：只剩「关于」。Wi-Fi 手填、画面、声音三区原本在这里，
// 2026-11-27 按车主要求整段搬到 Carlink 页（那些都是适配 CarLink
// 的，排在连接流程的最前面当教程步骤）；这里不再留第二份。触控固
// 定走居中模型（车主实测最准），校准功能整套已撤、设置里不再留触
// 控区；MFi 身份是 App 自带的（包内文件，启动本机 CarPlay 时自验配
// 对）、连接必需，设置里也不再留状态显示。不需要再导入任何文件。
//
// 页面骨架与主页（DashboardView）完全同款：ScrollView＋卡片列。
// 不要改回 Form——表单页的导航栏默认是不透明白底（标题区发白、与
// 页面底色有接缝），内容还会滑到悬浮标签栏底下；主页的滚动页两样
// 都没有。2026-11-27 为这个来回试过三轮（强制铺色标题消失、藏导航
// 栏留空白加标签栏变悬浮、UIKit 改栏透明没生效），最终定案照主页
// 原样搭。

import SwiftUI
import UIKit
import ActivityKit

struct SettingsView: View {
    /// 更新检查由根层（ContentView）持有：打开 App 时就查、查到新版
    /// 全局弹窗提醒；设置页这里共用同一个检查器显示状态与下载入口。
    @ObservedObject var updateChecker: UpdateChecker
    /// 任一本机 CarPlay 会话（CarLink / CarLife）在跑时为真：身份只能
    /// 在会话完全停止后换（配置在会话启动时现取，运行中换会让同一
    /// 会话前后身份不一致），重置按钮据此先拦一道。
    let sessionRunning: Bool
    /// 本轮是用户刚点下载下完的 → 自动弹一次分享菜单（以前下好的不弹）。
    @State private var downloadTapped = false
    @State private var sharePresented = false
    @State private var cacheBytes: Int64 = 0
    /// 重置身份的弹窗三态：会话在跑先拦（busy）、先提醒去系统设置
    /// 忽略这辆车（reminder）、换完报新名字（done）。
    @State private var identityAlert: IdentityAlert?
    @State private var currentIdentityName = ReceiverConfiguration.accessoryName()
    @State private var newIdentityName = ""
    /// 后台保活方式（0.2.0 构建 1：单选切换，一次只用一种；键与
    /// KeepAliveOptions 是同一个。0.1.9 构建 3 是三个开关并列）。
    @AppStorage("cabinplay.keepAlive.method") private var keepAliveMethod = KeepAliveMethod.silentAudio.rawValue
    /// 权限提示弹窗：定位被拒 / 只给了使用期间 / 系统没开实时活动。
    @State private var keepAliveAlert: KeepAliveAlert?

    private enum KeepAliveAlert: Identifiable {
        case locationDenied, locationNeedsAlways, liveActivitiesDisabled
        var id: Int {
            switch self {
            case .locationDenied: return 0
            case .locationNeedsAlways: return 1
            case .liveActivitiesDisabled: return 2
            }
        }
    }

    private enum IdentityAlert: Identifiable {
        case busy, reminder, done
        var id: Int {
            switch self {
            case .busy: return 0
            case .reminder: return 1
            case .done: return 2
            }
        }
    }

    private var versionText: String {
        // 版本号后面带上构建号（如 0.1.6(1)），不写「构建」二字
        // （Grace 2026-12-05 定）。以前只显版本号，同版换了构建
        // 在设置页看不出来。
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.2.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version)(\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                section(title: "关于") { aboutCard }
                section(title: "连接") { identityCard }
                section(title: "后台保活") { keepAliveCard }
            }
            .padding()
        }
        .background(Color.pageBackground)
        .navigationTitle("设置")
        .alert(item: $identityAlert) { kind in
            switch kind {
            case .busy:
                return Alert(
                    title: Text("先断开连接"),
                    message: Text("正在连接或已连接时不能重置身份。先断开 CarLink / CarLife，再回来重置。"),
                    dismissButton: .default(Text("好")))
            case .reminder:
                return Alert(
                    title: Text("先去忽略这辆车"),
                    message: Text("先去系统设置 → 通用 → CarPlay，点「\(currentIdentityName)」选「忽略这辆车」。忽略完回来点「已忽略，继续重置」。继续后 App 会换一套全新身份，下次连接时手机会弹出允许提示，点允许。"),
                    primaryButton: .default(Text("已忽略，继续重置")) { doResetIdentity() },
                    secondaryButton: .cancel(Text("取消")))
            case .done:
                return Alert(
                    title: Text("已换新身份"),
                    message: Text("新身份是「\(newIdentityName)」。回 Carlink 页重新连接试试，手机弹出允许提示时点允许。"),
                    dismissButton: .default(Text("好")))
            }
        }
        .alert(item: $keepAliveAlert) { kind in
            switch kind {
            case .locationDenied:
                return Alert(
                    title: Text("定位被拒绝了"),
                    message: Text("后台定位保活需要「始终」定位权限。现在是拒绝状态：去系统设置 → CabinPlay → 位置，选「始终」，再回来选后台定位。"),
                    primaryButton: .default(Text("去设置")) { openSystemSettings() },
                    secondaryButton: .cancel(Text("取消")))
            case .locationNeedsAlways:
                return Alert(
                    title: Text("还要再选「始终」"),
                    message: Text("现在只允许「使用期间」定位，后台保活要「始终」才行：去系统设置 → CabinPlay → 位置，选「始终」。方式先留着，选好就自动生效。"),
                    primaryButton: .default(Text("去设置")) { openSystemSettings() },
                    secondaryButton: .cancel(Text("好")))
            case .liveActivitiesDisabled:
                return Alert(
                    title: Text("系统没开实时活动"),
                    message: Text("去系统设置 → CabinPlay → 实时活动，打开后切后台时锁屏和灵动岛才会显示连接状态。方式先留着，打开就自动生效。"),
                    primaryButton: .default(Text("去设置")) { openSystemSettings() },
                    secondaryButton: .cancel(Text("好")))
            }
        }
        .task {
            await updateChecker.check()
            refreshCacheSize()
        }
        .sheet(isPresented: $sharePresented) {
            if let file = updateChecker.downloadedFileURL {
                ActivityShareSheet(items: [file])
            }
        }
        .onChange(of: updateChecker.downloadState) { _, state in
            refreshCacheSize()
            if state == .downloaded && downloadTapped {
                downloadTapped = false
                sharePresented = true
            }
        }
    }

    // MARK: 关于

    private var aboutCard: some View {
        card {
            row {
                HStack {
                    Text("作者")
                    Spacer()
                    Link("soci-art", destination: URL(string: "https://github.com/soci-art")!)
                        .foregroundStyle(Color.sunsetAccent)
                }
            }
            Divider()
            row {
                HStack {
                    Text("版本")
                    Spacer()
                    Text(versionText).foregroundStyle(.secondary)
                }
            }
            Divider()
            row {
                HStack {
                    Text("软件更新")
                    Spacer()
                    switch updateChecker.status {
                    case .idle, .failed:
                        Button("检查更新") { Task { await updateChecker.check() } }
                            .foregroundStyle(Color.sunsetAccent)
                    case .checking:
                        Text("正在检查…").foregroundStyle(.secondary)
                    case .upToDate:
                        // 「已是最新」旁边保留检查按钮：查到的可能是
                        // 缓存里的旧结果，常驻按钮才能手动再查一次
                        // （2026-12-05 实证：刚换完构建时查到旧标记，
                        // 没按钮就没法重试）。
                        HStack(spacing: 10) {
                            Text("已是最新").foregroundStyle(.secondary)
                            Button("检查更新") { Task { await updateChecker.check() } }
                                .foregroundStyle(Color.sunsetAccent)
                        }
                    case .available(let version, let build, _, _):
                        Text(build.map { "有新版 \(version)(\($0))" } ?? "有新版本 \(version)")
                            .foregroundStyle(Color.sunsetAccent)
                    }
                }
            }
            if case .available(_, _, _, let asset) = updateChecker.status {
                Divider()
                row { updateActionRow(asset: asset) }
            }
            Divider()
            row {
                HStack {
                    Text("清除缓存")
                    Spacer()
                    Text(cacheSizeText)
                        .foregroundStyle(.secondary)
                    Button("清除") { clearCache() }
                        .foregroundStyle(Color.sunsetAccent)
                }
            }
            Divider()
            row {
                HStack {
                    Text("协议")
                    Spacer()
                    Text("CabinPlay · AGPL-3.0").foregroundStyle(.secondary)
                }
            }
        }
    }

    /// 软件更新的第二行（有新版时才出现）：在 App 里直接下载新包，
    /// 带进度、能取消；下完自动弹分享菜单，包留在 App 里、之后点
    /// 「分享」还能再发。装更新仍要去签名工具签了再装（系统不让
    /// App 自己装）。不设去发行页的入口（2026-12-06 Grace 定）：
    /// 左边是「新版安装包」标签，下载按钮在右边，与其他行同款排版。
    @ViewBuilder
    private func updateActionRow(asset: UpdateChecker.Asset?) -> some View {
        switch updateChecker.downloadState {
        case .none:
            HStack {
                Text("新版安装包")
                Spacer()
                if asset != nil {
                    Button("下载") {
                        downloadTapped = true
                        updateChecker.startDownload()
                    }
                    .foregroundStyle(Color.sunsetAccent)
                } else {
                    Text("暂无").foregroundStyle(.secondary)
                }
            }
        case .downloading(let fraction):
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("正在下载…")
                    Spacer()
                    if let fraction {
                        Text("\(Int(fraction * 100))%")
                            .foregroundStyle(.secondary)
                    }
                    Button("取消") { updateChecker.cancelDownload() }
                        .foregroundStyle(Color.sunsetAccent)
                }
                if let fraction {
                    ProgressView(value: fraction)
                        .tint(Color.sunsetAccent)
                } else {
                    ProgressView()
                        .tint(Color.sunsetAccent)
                }
            }
        case .downloaded:
            HStack {
                Text("已下载")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("分享") { sharePresented = true }
                    .foregroundStyle(Color.sunsetAccent)
            }
        case .downloadFailed:
            HStack {
                Text("下载失败")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("重试") {
                    downloadTapped = true
                    updateChecker.startDownload()
                }
                .foregroundStyle(Color.sunsetAccent)
            }
        }
    }

    // MARK: 重置 CarPlay 身份（2026-12-06 Grace 定：设置页手动按钮，
    // 能正常使用的用户不点就不受影响）
    //
    // 给「怎么都连不上」留的最后一招：系统收下 StartSession 不回连、
    // 重启与忽略都试过还不行时，把配件身份整套换新（代数 +1：
    // deviceID、名字、序列号全换，见 ReceiverConfiguration 的身份
    // 代数），逼系统按新车走首次连接。点之前先弹窗提醒去系统设置
    // 里忽略这辆车——旧名字记的那条记录也一并清掉，两头对齐。

    private var identityCard: some View {
        card {
            row {
                HStack {
                    Text("重置 CarPlay 身份")
                    Spacer()
                    Button("重置") {
                        identityAlert = sessionRunning ? .busy : .reminder
                    }
                    .foregroundStyle(Color.sunsetAccent)
                }
            }
            Divider()
            row {
                Text("当前身份是「\(currentIdentityName)」。怎么都连不上时才用：重置后手机会把这台车当成新车重新连接。能正常连接的不要点。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func doResetIdentity() {
        newIdentityName = ReceiverConfiguration.resetAccessoryIdentity()
        currentIdentityName = newIdentityName
        identityAlert = .done
    }

    // MARK: 后台保活（0.2.0 构建 1：单选切换方式，一次只用一种，
    // 照 StikDebug 的 KeepAliveMethod 枚举；0.1.9 构建 3 是三个
    // 开关并列、可以同时开，Grace 2026-12-11 纠正为单选）
    //
    // 权限在切换方式的当下就申请，不拖到连车的时候：切到后台定位
    // 就调「始终」定位授权（被拒 → 方式切回静音音频并弹提示；只给了
    // 「使用期间」→ 方式留着，提示去系统设置改「始终」）；切到实时
    // 活动先查系统级总开关，没开就提示去系统设置里开。静音音频不
    // 需要权限。切换即时生效：会话在跑时腿当场起停，见
    // LocalCarPlaySession 的 applyKeepAliveOptions。卡里不写下面
    // 那段小字说明（Grace 2026-12-11 16:27），只留三行选项。

    private var keepAliveCard: some View {
        card {
            keepAliveRow(method: .silentAudio, title: "静音音频",
                         subtitle: "循环放无声音频，保住后台连接")
            Divider()
            keepAliveRow(method: .backgroundLocation, title: "后台定位",
                         subtitle: "开着定位撑住后台，要「始终」定位权限")
            Divider()
            keepAliveRow(method: .liveActivities, title: "实时活动",
                         subtitle: "锁屏和灵动岛上显示连接状态")
        }
        .onReceive(NotificationCenter.default.publisher(
            for: BackgroundLocationKeepAlive.authorizationDeniedNotification)) { _ in
                keepAliveMethod = KeepAliveMethod.silentAudio.rawValue
                keepAliveAlert = .locationDenied
        }
        .onReceive(NotificationCenter.default.publisher(
            for: BackgroundLocationKeepAlive.authorizationWhenInUseNotification)) { _ in
                keepAliveAlert = .locationNeedsAlways
        }
    }

    /// 单选行：整行可点（点按区是整框，不只文字），选中的一行右边
    /// 打落日橙对勾。点一行就切到那一种方式，立即生效。
    /// 整行可点要两件一起做，缺一不可（2026-12-11 实锤：只加
    /// contentShape、没撑满宽，照样只有点字才行）：Button 本体
    /// `.frame(maxWidth: .infinity)` 把框撑满行宽，
    /// `.contentShape(Rectangle())` 把整框划成可点区；上下 11 磅
    /// 留白包在 label 里，不然留白条也点不到。别用 row{} 包这行——
    /// 它的留白在 Button 外面。
    private func keepAliveRow(method: KeepAliveMethod,
                              title: String, subtitle: String) -> some View {
        Button {
            selectKeepAliveMethod(method)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if keepAliveMethod == method.rawValue {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.sunsetAccent)
                }
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func selectKeepAliveMethod(_ method: KeepAliveMethod) {
        guard keepAliveMethod != method.rawValue else { return }
        keepAliveMethod = method.rawValue
        switch method {
        case .backgroundLocation:
            BackgroundLocationKeepAlive.shared.requestAuthorization()
        case .liveActivities:
            if !ActivityAuthorizationInfo().areActivitiesEnabled {
                keepAliveAlert = .liveActivitiesDisabled
            }
        case .silentAudio:
            break
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: 清除缓存（网络缓存＋临时文件＋缓存目录＋已下载的更新包，
    // 车主定：已下载的包也归在缓存里一起清；配对记录在 Application
    // Support、不在这里面，不会误伤）

    private var cacheSizeText: String {
        cacheBytes > 0
            ? ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file)
            : "0 KB"
    }

    private static func directoryBytes(_ url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return total
    }

    private func refreshCacheSize() {
        let downloaded = updateChecker.downloadedFileURL
        Task.detached {
            var total = Int64(URLCache.shared.currentDiskUsage)
            total += Self.directoryBytes(FileManager.default.temporaryDirectory)
            if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
                total += Self.directoryBytes(caches)
            }
            if let downloaded,
               let size = try? downloaded.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
            await MainActor.run { cacheBytes = total }
        }
    }

    private func clearCache() {
        URLCache.shared.removeAllCachedResponses()
        var dirs = [FileManager.default.temporaryDirectory]
        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            dirs.append(caches)
        }
        for dir in dirs {
            if let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                for item in items { try? FileManager.default.removeItem(at: item) }
            }
        }
        updateChecker.clearDownloadedUpdate()
        refreshCacheSize()
    }
}

// MARK: 分区（灰色小标题＋白色卡片）：设置页与主页（DashboardView）
// 共用这一份，放文件作用域两边直接调。两页骨架必须同款，以前各存
// 一份、改一处漏一处正是两页走样的来源，只留这一处。

func section<Content: View>(title: String,
                            @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Text(title)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.leading, 16)
        content()
    }
}

func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0, content: content)
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20))
}

func row<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    content()
        .padding(.vertical, 11)
}

/// 系统分享菜单（把下好的包送去签名工具、或存到文件；日志页的
/// 分享也共用这一个包装，别再另写一份）。
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
