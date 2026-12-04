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
                    Toggle("開いたらこの画面を隠す", isOn: $store.hideAfterOpen)
                }
                Spacer()
                Button {
                    for p in [store.left, store.right] where !folderExists(p) {
                        showAlert("フォルダが見つかりません", p)
                        return
                    }
                    if openSideBySide(left: store.left, right: store.right, on: store.targetScreen()), store.hideAfterOpen {
                        NSApp.hide(nil)
                    }
                } label: {
                    Text("左右に並べて開く")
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
        .frame(minWidth: 640, minHeight: 460)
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
}

@main
struct FinderPairApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store()

    var body: some Scene {
        Window("Finder2画面プラス", id: "main") {
            ContentView().environmentObject(store)
        }
        .defaultSize(width: 680, height: 500)
    }
}
