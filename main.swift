// ===============================================================
//  カナ変換（KanaHenkan）― SwiftUI 版
//  入力した日本語（漢字・ひらがな・数字など）を
//  半角カタカナ / 全角カタカナ / ひらがな に変換する Mac アプリ。
//
//  ・漢字の「読み」は macOS に最初から入っている日本語解析機能
//    （CFStringTokenizer）を使って取り出しています。
//    → 追加インストール不要・ネット接続不要で動きます。
//  ・画面は SwiftUI（Apple の新しい画面の作り方）で作っています。
//    「こういう見た目にしたい」と書くだけで、部品の配置や
//    値が変わったときの再描画を SwiftUI が自動でやってくれます。
//  ・旧 AppKit 版は old/main_appkit.swift に残してあります。
// ===============================================================

import SwiftUI
import AppKit   // クリップボード（NSPasteboard）と文字変換（CFStringTransform）用

// ---------------------------------------------------------------
// 変換モード（画面上部の切り替えボタンの選択肢）
// ---------------------------------------------------------------
enum Mode: String, CaseIterable {
    case halfKana = "半角カタカナ"
    case fullKana = "全角カタカナ"
    case hiragana = "ひらがな"
}

// 英数字・記号（123 ABC ! など）をどうするか
enum AlnumMode: String, CaseIterable {
    case keep = "そのまま"
    case half = "半角に（123）"
    case full = "全角に（１２３）"
}

// ---------------------------------------------------------------
// 変換の中身（画面とは切り離した「計算だけ」をする部分）
// ---------------------------------------------------------------
enum Converter {

    /// ICU の文字変換（例: ひらがな→カタカナ）を文字列全体にかける小さな道具
    static func transform(_ s: String, _ kind: CFString, reverse: Bool = false) -> String {
        let m = NSMutableString(string: s)
        CFStringTransform(m, nil, kind, reverse)
        return m as String
    }

    /// 正規表現に一致した部分だけに、ある変換をかける道具
    static func transformMatches(_ s: String, pattern: String, _ f: (String) -> String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let ns = s as NSString
        var out = ""
        var pos = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: pos, length: m.range.location - pos))
            out += f(ns.substring(with: m.range))
            pos = m.range.location + m.range.length
        }
        out += ns.substring(from: pos)
        return out
    }

    /// 漢字の部分だけを「ひらがなの読み」に置き換える。
    /// 例: 「東京都に行く」→「とうきょうとにいく」
    /// しくみ: 文章を単語に区切る → 漢字を含む単語はローマ字読みを取り出す → ひらがなに直す
    static func kanjiToHiragana(_ s: String) -> String {
        let cf = s as CFString
        let ns = s as NSString
        let tokenizer = CFStringTokenizerCreate(
            nil, cf, CFRangeMake(0, ns.length),
            kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale)

        var out = ""
        var pos = 0   // どこまで処理したか（文字の位置）
        while CFStringTokenizerAdvanceToNextToken(tokenizer) != [] {
            let r = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            // 単語と単語の間（スペースや記号）はそのまま残す
            if r.location > pos {
                out += ns.substring(with: NSRange(location: pos, length: r.location - pos))
            }
            let word = ns.substring(with: NSRange(location: r.location, length: r.length))
            if word.range(of: "\\p{Han}", options: .regularExpression) != nil,
               let latin = CFStringTokenizerCopyCurrentTokenAttribute(
                    tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String {
                // 漢字を含む単語 → ローマ字読み（例: toukyou）→ ひらがな（とうきょう）
                out += transform(latin, kCFStringTransformLatinHiragana)
            } else {
                // 漢字を含まない単語（ひらがな・カタカナ・英数字）はそのまま
                out += word
            }
            pos = r.location + r.length
        }
        if pos < ns.length { out += ns.substring(from: pos) }
        return out
    }

    /// メインの変換処理
    /// - readKanji: 漢字を読みに直すか
    /// - alnum: 英数字・記号を そのまま / 半角（123ABC）/ 全角（１２３ＡＢＣ）にするか
    static func convert(_ input: String, mode: Mode, readKanji: Bool, alnum: AlnumMode) -> String {
        var s = readKanji ? kanjiToHiragana(input) : input

        switch mode {
        case .hiragana:
            // 半角カナ → 全角カナ → ひらがな の順に直す
            s = transformMatches(s, pattern: "[\\uFF61-\\uFF9F]+") {
                transform($0, kCFStringTransformFullwidthHalfwidth, reverse: true)
            }
            s = transform(s, kCFStringTransformHiraganaKatakana, reverse: true)
        case .fullKana:
            s = transformMatches(s, pattern: "[\\uFF61-\\uFF9F]+") {
                transform($0, kCFStringTransformFullwidthHalfwidth, reverse: true)
            }
            s = transform(s, kCFStringTransformHiraganaKatakana)
        case .halfKana:
            s = transform(s, kCFStringTransformHiraganaKatakana)
            // カタカナと、カナでよく使う記号（ー、。「」・゛゜）を半角に
            s = transformMatches(s, pattern: "[\\p{Katakana}ー、。「」・゛゜]+") {
                transform($0, kCFStringTransformFullwidthHalfwidth)
            }
        }

        switch alnum {
        case .keep:
            break
        case .half:
            // 全角の数字・英字・スペース・よく使う記号を半角に
            s = transformMatches(s, pattern: "[０-９Ａ-Ｚａ-ｚ\\u3000！-／：-＠［-｀｛-～]+") {
                transform($0, kCFStringTransformFullwidthHalfwidth)
            }
        case .full:
            // 半角の数字・英字・スペース・記号（ASCII の範囲）を全角に
            s = transformMatches(s, pattern: "[\\u0020-\\u007E]+") {
                transform($0, kCFStringTransformFullwidthHalfwidth, reverse: true)
            }
        }
        return s
    }
}

// ---------------------------------------------------------------
// 画面（SwiftUI）
// ---------------------------------------------------------------
struct ContentView: View {
    // @AppStorage … 値を Mac に保存して、次回起動時も覚えておく
    //  （キー名は旧 AppKit 版と同じなので、前回の設定がそのまま引き継がれる）
    @AppStorage("mode") private var modeIndex = 0
    @AppStorage("readKanji") private var readKanji = true
    @AppStorage("alnum") private var alnumIndex = 1

    // @State … この画面の中だけで使う「状態」。値が変わると画面が自動で描き直される
    @State private var input = ""
    @State private var output = ""
    @State private var copied = false          // 「コピーしました ✓」表示中かどうか
    @FocusState private var inputFocused: Bool // 入力欄にカーソルがあるか

    private var mode: Mode { Mode.allCases[min(max(0, modeIndex), Mode.allCases.count - 1)] }
    private var alnum: AlnumMode {
        AlnumMode.allCases[min(max(0, alnumIndex), AlnumMode.allCases.count - 1)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // ── 変換モード（半角カナ / 全角カナ / ひらがな） ──
            Picker("変換モード", selection: $modeIndex) {
                ForEach(Array(Mode.allCases.enumerated()), id: \.offset) { i, m in
                    Text(m.rawValue).tag(i)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // ── オプション ──
            HStack(spacing: 20) {
                Toggle("漢字を読みに変換", isOn: $readKanji)
                Text("英数字・記号：")
                Picker("英数字・記号", selection: $alnumIndex) {
                    ForEach(Array(AlnumMode.allCases.enumerated()), id: \.offset) { i, a in
                        Text(a.rawValue).tag(i)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }

            // ── 入力欄 ──
            HStack {
                Text("入力").bold()
                Spacer()
                Button("貼り付け", action: pasteAndConvert)
                Button("クリア") { input = ""; inputFocused = true }
            }
            textArea($input).focused($inputFocused)

            // ── 結果欄（ここで直接直すこともできる） ──
            HStack {
                Text("変換結果").bold()
                Text("※読みが違うときは、ここで直接直せます")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(copied ? "コピーしました ✓" : "コピー", action: copyResult)
                    .buttonStyle(.borderedProminent)
            }
            textArea($output)

            Text("ショートカット: ⌘⇧C で結果をコピー ／ ⌘⇧V で貼り付けて変換")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(minWidth: 600, minHeight: 420)
        .onAppear { inputFocused = true; update() }
        // 入力や設定が変わるたびに変換し直す
        .onChange(of: input) { update() }
        .onChange(of: modeIndex) { update() }
        .onChange(of: readKanji) { update() }
        .onChange(of: alnumIndex) { update() }
        // メニューの「変換結果をコピー」「貼り付けて変換」から届く合図を受け取る
        .onReceive(NotificationCenter.default.publisher(for: .copyResult)) { _ in copyResult() }
        .onReceive(NotificationCenter.default.publisher(for: .pasteAndConvert)) { _ in pasteAndConvert() }
    }

    /// 枠つき・スクロールできる文字入力欄
    private func textArea(_ text: Binding<String>) -> some View {
        TextEditor(text: text)
            .font(.system(size: 16))
            .autocorrectionDisabled()                 // 勝手な自動修正をしない
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(Color(nsColor: .textBackgroundColor))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
            .frame(minHeight: 110)
    }

    // ── 変換を実行して結果欄に表示 ──
    private func update() {
        output = Converter.convert(input, mode: mode, readKanji: readKanji, alnum: alnum)
    }

    private func pasteAndConvert() {
        if let t = NSPasteboard.general.string(forType: .string) { input = t }
    }

    private func copyResult() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(output, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
    }
}

// メニューから画面へ送る「合図」の名前
extension Notification.Name {
    static let copyResult = Notification.Name("copyResult")
    static let pasteAndConvert = Notification.Name("pasteAndConvert")
}

// ウィンドウを閉じたらアプリも終わるようにする係
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

// ---------------------------------------------------------------
// アプリの起動（@main がついた所からアプリが始まる）
// ---------------------------------------------------------------
@main
struct KanaHenkanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Window … ウィンドウ1枚だけのアプリ（位置と大きさは自動で記憶される）
        Window("カナ変換", id: "main") {
            ContentView()
        }
        .defaultSize(width: 640, height: 480)
        .commands {
            // 「編集」メニューに独自の項目を追加（⌘C ⌘V ⌘Z などは SwiftUI が標準で用意）
            CommandGroup(after: .pasteboard) {
                Divider()
                Button("変換結果をコピー") {
                    NotificationCenter.default.post(name: .copyResult, object: nil)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                Button("貼り付けて変換") {
                    NotificationCenter.default.post(name: .pasteAndConvert, object: nil)
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])
            }
        }
    }
}
