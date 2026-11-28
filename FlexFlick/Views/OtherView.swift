import FlexFlickCore
import SwiftUI

struct OtherView: View {
    @Environment(SettingsModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        List {
            Section {
                NavigationLink("キーボードの有効化手順") { SetupGuideView() }
                NavigationLink("技術的な制約について") { ConstraintsView() }
                NavigationLink("プライバシーポリシー") { PrivacyPolicyView() }
                NavigationLink("OSSライセンス") { LicensesView() }
            }
            Section("アプリ情報") {
                LabeledContent("バージョン", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
                LabeledContent("ビルド", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-")
                LabeledContent("設定の共有", value: model.isSharedContainerAvailable ? "App Group" : "この端末内のみ")
                if let error = model.saveError {
                    Text("保存エラー: \(error)").foregroundStyle(.red).font(.footnote)
                }
            }
            Section {
                Button("すべての設定を初期化", role: .destructive) { confirmReset = true }
            } footer: {
                Text("プロファイル・ユーザー辞書・定型文を含むすべての設定が初期状態に戻ります。")
            }
        }
        .navigationTitle("その他")
        .confirmationDialog("すべての設定を初期化しますか？", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("初期化", role: .destructive) { model.resetAll() }
        }
    }
}

struct SetupGuideView: View {
    var body: some View {
        List {
            Section("有効化の手順") {
                Label("「設定」アプリを開く", systemImage: "1.circle")
                Label("「一般」→「キーボード」→「キーボード」", systemImage: "2.circle")
                Label("「新しいキーボードを追加」→「FlexFlick」を選択", systemImage: "3.circle")
                Label("追加した「FlexFlick」をタップし「フルアクセスを許可」をオン（推奨）", systemImage: "4.circle")
                Label("入力時に地球儀キーを長押しして「FlexFlick」を選ぶ", systemImage: "5.circle")
            }
            Section {
                Button("設定アプリを開く") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
            Section("フルアクセスについて") {
                Text("""
                フルアクセスは、このアプリで変更した設定（サイズ・位置・キー配置・プロファイルなど）をキーボードと共有するためだけに使います。入力した文字が外部に送信されることはありません。

                フルアクセスを許可しなくても、標準設定のキーボードとして日本語フリック入力・変換・一括削除はすべて利用できます。この場合、設定アプリでの変更はキーボードに反映されず、変換の学習はキーボード内にのみ保存されます。
                """)
                .font(.callout)
            }
        }
        .navigationTitle("有効化手順")
    }
}

struct ConstraintsView: View {
    var body: some View {
        List {
            Section("iOS の制約と代替方法") {
                constraint("キーボードの横幅", "iOS はカスタムキーボードの表示領域の幅を画面幅に固定します。FlexFlick は表示領域の中で、実際のキー領域の大きさ・位置を自由に変更することで横幅と配置の自由度を実現しています。キー領域の外側はキーボードの背景として表示されます。")
                constraint("キーボードの高さ", "高さは自由に変更できますが、iOS が受け付ける範囲（約560pt）を超える場合は自動的に縮めます。")
                constraint("開閉状態・ヒンジ角度", "iOS 27.1 以降の UIHingeInteraction で取得します。取得できない場合は、画面の縦横比や横幅から推定し、判定条件はユーザーが変更できます。手動での状態切り替えも可能です。")
                constraint("傾き", "モーションセンサー（Core Motion）で取得します。誤判定を避けるため既定では無効です。")
                constraint("設定の共有", "キーボード拡張が App Group の共有領域を読むにはフルアクセスが必要です。許可されていない場合は標準設定で動作します。")
                constraint("振動・効果音", "フルアクセスがない場合、iOS によって無効化されることがあります。システムのクリック音の音量は端末の設定に従います。")
                constraint("カーソル前の文字列", "iOS から取得できる文字列の範囲（通常は現在の段落の一部）でのみ一括削除を行います。範囲外の文字は削除しません。")
                constraint("キーボードの有効化状況", "有効化状況を直接調べる公開 API はないため、キーボードが最後に起動した記録から表示しています。")
            }
        }
        .navigationTitle("技術的な制約")
    }

    private func constraint(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(detail).font(.callout).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            Text("""
            FlexFlick プライバシーポリシー

            1. 収集する情報
            FlexFlick は、入力された文字列・入力履歴・個人情報を収集しません。外部のサーバーとは一切通信しません。

            2. 端末内に保存する情報
            ・キーボードの設定（サイズ、位置、キー配置、デザイン、プロファイル）
            ・ユーザー辞書と定型文
            ・かな漢字変換の学習データ（設定でオフにできます）
            ・最近使った絵文字
            これらはすべて端末内（アプリと App Group の共有領域）にのみ保存され、端末の外へ送信されることはありません。

            3. フルアクセス
            フルアクセスは、本体アプリで変更した設定をキーボードと共有するためにのみ使用します。ネットワーク通信には使用しません。

            4. 広告・トラッキング
            広告の表示、トラッキング、解析ツールの組み込みは行っていません。アカウント登録も不要です。

            5. データの削除
            「その他」→「すべての設定を初期化」、または「入力・操作」→「日本語変換」→「学習データをリセット」で削除できます。アプリを削除すると、すべてのデータが削除されます。
            """)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("プライバシーポリシー")
    }
}

struct LicensesView: View {
    private let licenses: [(name: String, license: String, note: String)] = [
        ("AzooKeyKanaKanjiConverter", "MIT License", "Copyright (c) 2023 Miwa / Ensan\nかな漢字変換エンジン"),
        ("azooKey_dictionary_storage", "Apache License 2.0", "Copyright 2024 Miwa / ensan\n変換用辞書データ"),
        ("azooKey_emoji_dictionary_storage", "Mozc emoji data (BSD 3-Clause)", "絵文字変換用データ。Google Mozc の emoji_data.tsv を元に生成されています。\nCopyright 2010-2018, Google Inc."),
        ("swift-algorithms", "Apache License 2.0", "Apple Inc. and the Swift project authors"),
        ("swift-collections", "Apache License 2.0", "Apple Inc. and the Swift project authors"),
        ("swift-numerics", "Apache License 2.0", "Apple Inc. and the Swift project authors"),
        ("swift-tokenizers（swift-transformers のフォーク）", "Apache License 2.0", "Hugging Face / ensan-hcl"),
        ("Jinja (swift)", "MIT License", "Copyright (c) 2024 John Mai"),
    ]

    var body: some View {
        List(licenses, id: \.name) { item in
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.headline)
                Text(item.license).font(.subheadline)
                Text(item.note).font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("OSSライセンス")
    }
}
