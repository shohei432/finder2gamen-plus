// Finder2画面プラス
// よく使うフォルダを左右それぞれ選んで、本物の Finder を画面の左右に並べて開くアプリ

import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - 保存しておく内容（よく使うフォルダ・前回の選択）

final class Store: ObservableObject {
    private let d = UserDefaults.standard

    @Published var favs: [String] { didSet { d.set(favs, forKey: "favs") } }
    @Published var left: String { didSet { d.set(left, forKey: "left") } }
    @Published var right: String { didSet { d.set(right, forKey: "right") } }
    @Published var hideAfterOpen: Bool { didSet { d.set(hideAfterOpen, forKey: "hideAfterOpen") } }
    // 開く画面："main" = Mac本体, "here" = このアプリがある画面, それ以外 = モニター名
    @Published var screenChoice: String { didSet { d.set(screenChoice, forKey: "screenChoice") } }
    // 全画面で分割表示（macOS のフルスクリーンのタイル表示）にするか
    @Published var fullScreenSplit: Bool { didSet { d.set(fullScreenSplit, forKey: "fullScreenSplit") } }

    init() {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var initial = [home + "/Desktop", home + "/Downloads", home + "/Documents"]
        // Google ドライブ（マイドライブ）があれば最初から入れておく
        let cloud = home + "/Library/CloudStorage"
        if let items = try? fm.contentsOfDirectory(atPath: cloud) {
            for item in items where item.hasPrefix("GoogleDrive-") {
                for name in ["マイドライブ", "My Drive"] {
                    let my = cloud + "/" + item + "/" + name
                    if fm.fileExists(atPath: my) { initial.append(my) }
                }
            }
        }
        initial.append(home)

        favs = d.stringArray(forKey: "favs") ?? initial
        left = d.string(forKey: "left") ?? initial[0]
        right = d.string(forKey: "right") ?? initial[1]
        hideAfterOpen = d.object(forKey: "hideAfterOpen") as? Bool ?? true
        screenChoice = d.string(forKey: "screenChoice") ?? "main"
        fullScreenSplit = d.object(forKey: "fullScreenSplit") as? Bool ?? false
    }

    func targetScreen() -> NSScreen {
        let primary = NSScreen.screens[0]
        switch screenChoice {
        case "main": return primary
        case "here": return NSApp.keyWindow?.screen ?? NSScreen.main ?? primary
        default: return NSScreen.screens.first { $0.localizedName == screenChoice } ?? primary
        }
    }

    func add(_ path: String) {
        if !favs.contains(path) { favs.append(path) }
    }
    func remove(_ path: String) { favs.removeAll { $0 == path } }
    func move(_ path: String, by offset: Int) {
        guard let i = favs.firstIndex(of: path) else { return }
        let j = i + offset
        guard j >= 0, j < favs.count else { return }
        favs.swapAt(i, j)
    }
}

// MARK: - 便利な小道具

func displayName(_ path: String) -> String {
    FileManager.default.displayName(atPath: path)
}

func folderExists(_ path: String) -> Bool {
    var isDir: ObjCBool = false
    return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
}

func pickFolders(multiple: Bool) -> [String] {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = multiple
    panel.prompt = "選ぶ"
    panel.message = multiple ? "よく使うフォルダを選んでください（複数選べます）" : "フォルダを選んでください"
    return panel.runModal() == .OK ? panel.urls.map { $0.path } : []
}

func showAlert(_ title: String, _ message: String) {
    let a = NSAlert()
    a.messageText = title
    a.informativeText = message
    a.runModal()
}

// MARK: - Finder を左右に並べて開く

func openSideBySide(left: String, right: String, on screen: NSScreen) -> Bool {
    let primaryH = NSScreen.screens[0].frame.height
    let v = screen.visibleFrame // メニューバーと Dock を除いた範囲

    let x0 = Int(v.minX)
    let x1 = Int(v.maxX)
    let xm = x0 + Int(v.width) / 2
    let y0 = Int(primaryH - v.maxY)
    let y1 = y0 + Int(v.height)

    func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    let source = """
    tell application "Finder"
        activate
        set winR to make new Finder window to (POSIX file "\(esc(right))")
        set winL to make new Finder window to (POSIX file "\(esc(left))")
        set bounds of winL to {\(x0), \(y0), \(xm), \(y1)}
        set bounds of winR to {\(xm), \(y0), \(x1), \(y1)}
    end tell
    """

    var err: NSDictionary?
    NSAppleScript(source: source)?.executeAndReturnError(&err)
    if let err = err {
        let num = err[NSAppleScript.errorNumber] as? Int ?? 0
        if num == -1743 {
            showAlert("Finder を動かす許可がありません",
                      "「システム設定」→「プライバシーとセキュリティ」→「オートメーション」で、「Finder2画面プラス」の中の「Finder」をオンにしてください。")
        } else {
            showAlert("Finder を開けませんでした", (err[NSAppleScript.errorMessage] as? String) ?? "原因不明のエラー（\(num)）")
        }
        return false
    }
    return true
}

// MARK: - 全画面で分割表示（Finder の「ウインドウ」メニューを押す）

func axChildren(_ e: AXUIElement) -> [AXUIElement] {
    var v: CFTypeRef?
    AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v)
    return v as? [AXUIElement] ?? []
}

func axTitle(_ e: AXUIElement) -> String {
    var v: CFTypeRef?
    AXUIElementCopyAttributeValue(e, kAXTitleAttribute as CFString, &v)
    return v as? String ?? ""
}

func axFind(_ e: AXUIElement, depth: Int, _ match: (String) -> Bool) -> AXUIElement? {
    for c in axChildren(e) {
        if match(axTitle(c)) { return c }
        if depth > 0, let f = axFind(c, depth: depth - 1, match) { return f }
    }
    return nil
}

/// アクセシビリティの許可があるか。なければ macOS の許可画面を出す
func ensureAccessibility() -> Bool {
    log("ボタン押下: アクセシビリティ許可 = \(AXIsProcessTrusted())")
    if AXIsProcessTrusted() { return true }
    let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    let a = NSAlert()
    a.messageText = "Finder を操作する許可が必要です"
    a.informativeText = """
    全画面で分割表示にするには、Finder のメニューをこのアプリが押す許可が必要です。

    「システム設定」→「プライバシーとセキュリティ」→
    「デバイスの制御とデータへのアクセス」（古い macOS では「アクセシビリティ」）
    で「Finder2画面プラス」をオンにしてから、もう一度お試しください。

    すでにオンになっているのに動かないときは、一覧で選んで「−」で外し、もう一度このボタンを押してオンにし直してください。

    （今回は通常の左右並べで開きます）
    """
    a.addButton(withTitle: "設定を開く")
    a.addButton(withTitle: "閉じる")
    if a.runModal() == .alertFirstButtonReturn {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    return false
}

// 動作の記録（うまく動かないときの原因調べ用）: ~/Library/Logs/Finder2gamen-plus.log
let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/Finder2gamen-plus.log")

func log(_ s: String) {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    let line = "\(f.string(from: Date())) \(s)\n"
    if let h = try? FileHandle(forWritingTo: logURL) {
        h.seekToEndOfFile()
        h.write(line.data(using: .utf8)!)
        try? h.close()
    } else {
        try? line.write(to: logURL, atomically: true, encoding: .utf8)
    }
}

func axBool(_ e: AXUIElement, _ attr: String) -> Bool? {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, attr as CFString, &v) == .success else { return nil }
    return v as? Bool
}

func msleep(_ ms: UInt32) { usleep(ms * 1000) }

func axRole(_ e: AXUIElement) -> String {
    var v: CFTypeRef?
    AXUIElementCopyAttributeValue(e, kAXRoleAttribute as CFString, &v)
    return v as? String ?? ""
}

/// いちばん手前の Finder の窓を「フルスクリーンのタイル表示 → 画面左側」にする。
/// 成功したら nil、失敗したら理由の文章を返す（裏の処理で呼ぶこと）
func tileFrontFinderWindowLeft(leftName: String) -> String? {
    log("---- 全画面分割を開始 (v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "?"))")
    log("アクセシビリティ許可: \(AXIsProcessTrusted())")
    guard AXIsProcessTrusted() else { return "アクセシビリティの許可が有効になっていません。" }
    guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
    else { return "Finder が見つかりません。" }

    finder.activate()
    msleep(500)
    let app = AXUIElementCreateApplication(finder.processIdentifier)

    // 左に入れる窓（左のフォルダの Finder）をいちばん手前にして、確実にその窓を対象にする
    var wv: CFTypeRef?
    AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &wv)
    let leftWin = ((wv as? [AXUIElement]) ?? []).first {
        axTitle($0) == leftName && axBool($0, "AXFullScreen") != true
    }
    func bringLeftToFront() {
        guard let w = leftWin else { return }
        AXUIElementPerformAction(w, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(w, kAXMainAttribute as CFString, kCFBooleanTrue)
        msleep(250)
    }
    log("左の窓「\(leftName)」: \(leftWin != nil ? "見つかった" : "見つからない")")
    bringLeftToFront()

    var mb: CFTypeRef?
    let mbErr = AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &mb)
    guard mbErr == .success, let menuBarRef = mb else {
        log("メニューバー取得失敗: \(mbErr.rawValue)")
        return "Finder のメニューを読み取れませんでした（\(mbErr.rawValue)）。"
    }
    let menuBar = menuBarRef as! AXUIElement
    let tops = axChildren(menuBar)
    log("メニューバー: \(tops.map(axTitle))")

    // macOS の版によって項目名が違うので、いくつかの書き方に対応する
    let isTileLeft: (String) -> Bool = {
        $0 == "画面左側" || $0.contains("画面左側にタイル") || $0 == "Left of Screen" || $0 == "Tile Window to Left of Screen"
    }
    let isTileMenu: (String) -> Bool = { $0.contains("フルスクリーンのタイル") || $0 == "Full Screen Tile" }

    guard let windowItem = tops.first(where: { ["ウインドウ", "Window"].contains(axTitle($0)) }) else {
        return "Finder の「ウインドウ」メニューが見つかりませんでした。"
    }

    // 「フルスクリーンのタイル表示」の中だけを探す（「移動とサイズ変更」の左側と取り違えないため）
    func findLeft() -> AXUIElement? {
        if let tileMenu = axFind(windowItem, depth: 2, isTileMenu) {
            return axFind(tileMenu, depth: 2, isTileLeft)
        }
        return axFind(windowItem, depth: 4) { $0.contains("画面左側にタイル") || $0 == "Tile Window to Left of Screen" }
    }

    // 1回目：メニューを開かずに探す
    var target = findLeft()
    log("開かずに探した結果: \(target != nil)")
    var openedMenu: AXUIElement?

    // 2回目：「ウインドウ」メニューを開いて、さらに「フルスクリーンのタイル表示」も開いて探す
    if target == nil {
        AXUIElementPerformAction(windowItem, kAXPressAction as CFString)
        msleep(350)
        openedMenu = axChildren(windowItem).first
        if let menu = openedMenu {
            log("ウインドウメニューの中身: \(axChildren(menu).map(axTitle))")
        }
        if let tileMenu = axFind(windowItem, depth: 2, isTileMenu) {
            AXUIElementPerformAction(tileMenu, kAXPressAction as CFString)
            msleep(350)
            log("タイル表示メニューの中身: \(axChildren(axChildren(tileMenu).first ?? tileMenu).map(axTitle))")
        } else {
            log("「フルスクリーンのタイル表示」が見つからない")
        }
        target = findLeft()
        log("開いて探した結果: \(target != nil)")
    }

    guard let item = target else {
        if let menu = openedMenu { AXUIElementPerformAction(menu, kAXCancelAction as CFString) }
        return "Finder の「ウインドウ」→「フルスクリーンのタイル表示」→「ウインドウを画面左側にタイル表示」が見つかりませんでした。"
    }
    let enabled = axBool(item, kAXEnabledAttribute) ?? true
    log("押す項目: \(axTitle(item)) 有効=\(enabled)")
    let err = AXUIElementPerformAction(item, kAXPressAction as CFString)
    log("押した結果: \(err.rawValue)")
    if err != .success {
        if let menu = openedMenu { AXUIElementPerformAction(menu, kAXCancelAction as CFString) }
        return "メニューを押せませんでした（\(err.rawValue)）。"
    }

    // 本当に全画面になったか確かめる。なっていなければ、もう1回だけ押す
    func isTiled() -> Bool {
        if let w = leftWin { return axBool(w, "AXFullScreen") == true }
        var fw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &fw) == .success,
              let w = fw else { return false }
        return axBool(w as! AXUIElement, "AXFullScreen") == true
    }
    msleep(1500)
    log("全画面になったか: \(isTiled())")
    if !isTiled() {
        bringLeftToFront()
        if let again = findLeft() {
            let e2 = AXUIElementPerformAction(again, kAXPressAction as CFString)
            log("もう1回押した結果: \(e2.rawValue)")
            msleep(1500)
            log("2回目で全画面になったか: \(isTiled())")
        }
        if !isTiled() {
            return "Finder を全画面の左半分に入れられませんでした。もう一度ボタンを押すか、窓の左上の緑のボタンにマウスを乗せて「フルスクリーン」→「画面左側」を選んでください。"
        }
    }
    return nil
}

// MARK: - 画面

struct FolderRow: View {
    let path: String
    let selected: Bool
    let isFavorite: Bool

    var body: some View {
        let exists = folderExists(path)
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .frame(width: 22, height: 22)
                .opacity(exists ? 1 : 0.4)
            VStack(alignment: .leading, spacing: 1) {
                Text(displayName(path))
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                if let r = path.range(of: "/CloudStorage/GoogleDrive-") {
                    let account = path[r.upperBound...].split(separator: "/").first.map(String.init) ?? ""
                    Text("Googleドライブ（\(account)）").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                if !exists {
                    Text("見つかりません").font(.caption2).foregroundStyle(.red)
                } else if !isFavorite {
                    Text("今回だけ選んだフォルダ").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(selected ? Color.accentColor.opacity(0.18) : Color.clear)
        )
        .contentShape(Rectangle())
        .help(path)
    }
}

struct FolderColumn: View {
    @EnvironmentObject var store: Store
    let title: String
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)

            ScrollView {
                VStack(spacing: 2) {
                    if !store.favs.contains(selection) {
                        FolderRow(path: selection, selected: true, isFavorite: false)
                            .contextMenu {
                                Button("★ よく使うフォルダに追加") { store.add(selection) }
                            }
                    }
                    ForEach(store.favs, id: \.self) { path in
                        FolderRow(path: path, selected: path == selection, isFavorite: true)
                            .onTapGesture { selection = path }
                            .contextMenu {
                                Button("このフォルダだけ Finder で開く") {
                                    NSWorkspace.shared.open(URL(fileURLWithPath: path))
                                }
                                Divider()
                                Button("上へ移動") { store.move(path, by: -1) }
                                Button("下へ移動") { store.move(path, by: 1) }
                                Divider()
                                Button("よく使うフォルダから外す") { store.remove(path) }
                            }
                    }
                }
                .padding(4)
            }
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.secondary.opacity(0.25)))

            Button("その他のフォルダを選ぶ…") {
                if let p = pickFolders(multiple: false).first { selection = p }
            }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var dropHighlight = false

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                FolderColumn(title: "◀︎ 左に開くフォルダ", selection: $store.left)
                Button {
                    let l = store.left
                    store.left = store.right
                    store.right = l
                } label: {
                    Image(systemName: "arrow.left.arrow.right").font(.title3)
                }
                .buttonStyle(.borderless)
                .help("左右を入れ替える")
                .padding(.top, 140)
                FolderColumn(title: "右に開くフォルダ ▶︎", selection: $store.right)
            }

            HStack {
                Button("＋ よく使うフォルダを追加…") {
                    for p in pickFolders(multiple: true) { store.add(p) }
                }
                Text("Finder からフォルダをこの画面にドラッグしても追加できます。外すときは右クリック。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Picker("開く画面：", selection: $store.screenChoice) {
                        Text("Mac本体の画面").tag("main")
                        ForEach(NSScreen.screens.dropFirst(), id: \.localizedName) { s in
                            Text("外部モニター（\(s.localizedName)）").tag(s.localizedName)
                        }
                        Text("このアプリがある画面").tag("here")
                    }
                    .fixedSize()
                    Toggle("全画面で分割表示にする", isOn: $store.fullScreenSplit)
                        .help("macOS のフルスクリーンのタイル表示を使います。右側に出る候補から、もう1つの Finder をクリックしてください。")
                    if store.fullScreenSplit {
                        Text("左の Finder が全画面の左半分に入ります。右半分に並ぶ候補から、\n右のフォルダの Finder をご自身でクリックすると完成です。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("開いたらこの画面を隠す", isOn: $store.hideAfterOpen)
                }
                Spacer()
                Button {
                    for p in [store.left, store.right] where !folderExists(p) {
                        showAlert("フォルダが見つかりません", p)
                        return
                    }
                    let split = store.fullScreenSplit && ensureAccessibility()
                    guard openSideBySide(left: store.left, right: store.right, on: store.targetScreen()) else { return }
                    // 全画面分割のときは隠さない（隠すと右側の候補が出なくなることがあるため）
                    if store.hideAfterOpen && !split { NSApp.hide(nil) }
                    if split {
                        // Finder の窓が出そろうのを少し待ってからメニューを押す
                        DispatchQueue.global().asyncAfter(deadline: .now() + 0.8) {
                            if let reason = tileFrontFinderWindowLeft(leftName: displayName(store.left)) {
                                log("失敗: \(reason)")
                                DispatchQueue.main.async {
                                    NSApp.activate(ignoringOtherApps: true)
                                    showAlert("全画面の分割表示にできませんでした",
                                              reason + "\n\n左右に並べた状態のままにしています。")
                                }
                            }
                        }
                    }
                } label: {
                    Text(store.fullScreenSplit ? "全画面で分割して開く" : "左右に並べて開く")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 4)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(minWidth: 640, minHeight: 540)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.accentColor, lineWidth: 3)
                .opacity(dropHighlight ? 1 : 0)
                .allowsHitTesting(false)
        )
        .onDrop(of: [UTType.fileURL], isTargeted: $dropHighlight) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url = url, folderExists(url.path) else { return }
                    DispatchQueue.main.async { store.add(url.path) }
                }
            }
            return true
        }
    }
}

// MARK: - アプリ本体

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        log("起動: \(Bundle.main.bundlePath) 許可=\(AXIsProcessTrusted())")
        // 起動して少ししてから、新しい版がないか確かめる（1日1回まで）
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { Updater.check(manual: false) }
        // 動作確認用：--test-split を付けて起動すると、ボタンを押したのと同じ動きをする
        if CommandLine.arguments.contains("--test-split") {
            exitFullScreenFinderWindows()
            let s = Store()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                guard openSideBySide(left: s.left, right: s.right, on: s.targetScreen()) else { return }
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.8) {
                    if let r = tileFrontFinderWindowLeft(leftName: displayName(s.left)) { log("失敗: \(r)") }
                }
            }
        }
    }

    /// 全画面になっている Finder の窓を元に戻す（動作確認の前準備）
    func exitFullScreenFinderWindows() {
        guard AXIsProcessTrusted(),
              let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
        else { return }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v)
        for w in (v as? [AXUIElement]) ?? [] where axBool(w, "AXFullScreen") == true {
            log("前準備: 全画面を解除 \(axTitle(w))")
            AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, kCFBooleanFalse)
        }
    }
}

@main
struct FinderPairApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store()

    var body: some Scene {
        Window("Finder2画面プラス", id: "main") {
            ContentView().environmentObject(store)
        }
        .defaultSize(width: 680, height: 580)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("アップデートを確認…") { Updater.check(manual: true) }
            }
        }
    }
}

// MARK: - 新しい版のお知らせ

/// GitHub の最新リリースの番号を調べて、新しい版があれば知らせる。
/// 送るのは「最新版は何番？」という問い合わせだけで、個人の情報は送らない。
enum Updater {
    static let api = URL(string: "https://api.github.com/repos/shohei432/finder2gamen-plus/releases/latest")!
    static let page = URL(string: "https://github.com/shohei432/finder2gamen-plus/releases/latest")!

    static var current: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedDescending
    }

    /// manual = true はメニューから確認したとき（最新でも結果を表示する）
    static func check(manual: Bool) {
        let d = UserDefaults.standard
        if !manual, Date().timeIntervalSince1970 - d.double(forKey: "lastUpdateCheck") < 86_400 { return }

        var req = URLRequest(url: api, timeoutInterval: 10)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String else {
                log("アップデート確認: 取得できず")
                if manual {
                    DispatchQueue.main.async {
                        showAlert("アップデートを確認できませんでした", "インターネットにつながっているか確かめて、もう一度お試しください。")
                    }
                }
                return
            }
            d.set(Date().timeIntervalSince1970, forKey: "lastUpdateCheck")
            let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            log("アップデート確認: 最新=\(latest) 今=\(current)")
            DispatchQueue.main.async {
                if isNewer(latest, than: current) {
                    let a = NSAlert()
                    a.messageText = "新しい版 v\(latest) があります"
                    a.informativeText = """
                    いまお使いの版は v\(current) です。

                    ダウンロードページから新しい ZIP をダウンロードし、「アプリケーション」フォルダの「Finder2画面プラス」と入れ替えてください。よく使うフォルダなどの設定はそのまま残ります。

                    全画面分割を使っている場合は、入れ替えたあとに許可をオンにし直してください（説明書を参照）。
                    """
                    a.addButton(withTitle: "ダウンロードページを開く")
                    a.addButton(withTitle: "あとで")
                    NSApp.activate(ignoringOtherApps: true)
                    if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(page) }
                } else if manual {
                    showAlert("最新版です", "いまお使いの v\(current) が最新です。")
                }
            }
        }.resume()
    }
}
