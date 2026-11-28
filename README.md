# FlexFlick

折りたたみ iPhone（iPhone Duo）向けの日本語フリック入力キーボードです。
端末の開閉状態や向きに合わせて、キーボードの大きさ・位置・キー配置を自動で切り替えます。

## 主な機能

- **端末状態ごとの切り替え**：閉じた状態・開いた状態（縦／横）、半開き、ブックスタイル、ノートPCスタイルなどを判定し、状態ごとに別のプロファイルを使える
  - 開閉状態・ヒンジ角度は iOS 27.1 以降の `UIHingeInteraction` で取得し、取得できない場合は画面の縦横比・横幅から推定する
  - 傾き・水平置きの判定（Core Motion）にも対応（既定では無効）
- **プロファイル**：標準／右手入力／左手入力／両手入力／コンパクト／寝ながら入力 をあらかじめ用意し、自分で追加・編集もできる
- **レイアウトエディター**：キーの配置・サイズ・フリック方向の割り当てを編集できる（取り消し・やり直し対応）
- **日本語変換**：[AzooKeyKanaKanjiConverter](https://github.com/azooKey/AzooKeyKanaKanjiConverter) による端末内でのかな漢字変換
  - 予測変換、確定後の次の語の予測、入力ミスの補正、絵文字候補（変換中にも読みの前方一致で絵文字を出す。例：「ごめん」→ 🙇）
  - 変換の学習（オン／オフの切り替え・リセットができる）
  - ユーザー辞書・定型文
- **英字入力の配列**：フリック（12キー）と PC 配列（QWERTY、シフト・大文字固定つき）を端末状態とプロファイルごとに選べる
- **削除キー**：カーソル前の文字列をまとめて削除する
- **カーソル移動**：候補欄のツールバーに置いた帯をスワイプして、指を離さずにカーソルを動かす（距離・速さに応じて移動量が変わり、上下のスワイプで改行単位の行移動もできる）。置き場所（ツールバー・キーの上下左右）・感度・速度・加速・振動は端末状態とプロファイルごとに設定できる
- **誤操作の防止**：キーボードの位置（左寄せ・右寄せなど）は設定画面でのみ変更でき、キーボード上には位置を切り替えるボタンを置かない
- **デザイン**：キーボードの見た目を変更できる

## プライバシー

- 入力した文字列・入力履歴・個人情報は収集しません。外部のサーバーとは一切通信しません。
- 設定・ユーザー辞書・変換の学習データは、端末内（アプリと App Group の共有領域）にのみ保存します。

## 構成

| ディレクトリ | 内容 |
|---|---|
| `FlexFlick/` | 本体アプリ（設定画面・プロファイル・レイアウトエディター・入力テスト） |
| `FlexFlickKeyboard/` | キーボード拡張（Custom Keyboard Extension） |
| `FlexFlickCore/` | 本体アプリとキーボードで共有するフレームワーク（入力エンジン・変換・レイアウト計算・描画・設定の保存） |
| `FlexFlickCoreTests/` | FlexFlickCore のユニットテスト |

## 動作環境

- iOS 18.0 以降（開閉状態の取得には iOS 27.1 以降が必要）
- Xcode 27 以降

## ビルド方法

1. `FlexFlick.xcodeproj` を Xcode で開く（Swift Package の依存関係は自動で取得されます）
2. TARGETS の `FlexFlick` と `FlexFlickKeyboard` の「Signing & Capabilities」で、自分の開発チームを選ぶ
   - Bundle Identifier（`jp.lustage.FlexFlick`）と App Group（`group.jp.lustage.FlexFlick`）は、必要に応じて自分のものに変更してください
3. 実行先にシミュレータか実機を選び、⌘R で実行する

実機で動かす場合は、iPhone の「設定」→「プライバシーとセキュリティ」→「デベロッパモード」をオンにし、初回は「設定」→「一般」→「VPNとデバイス管理」で開発元を信頼してください。

テストは ⌘U で実行できます。

## キーボードの有効化

1. 「設定」→「一般」→「キーボード」→「キーボード」→「新しいキーボードを追加」から「FlexFlick」を選ぶ
2. 追加した「FlexFlick」をタップし、「フルアクセスを許可」をオンにする（推奨）
3. 入力するときに地球儀キーを長押しして「FlexFlick」を選ぶ

フルアクセスは、本体アプリで変えた設定をキーボードと共有するためだけに使います。許可しない場合も、標準設定のキーボードとしてフリック入力・変換・一括削除は使えますが、本体アプリで変えた設定はキーボードに反映されません。

## 使用しているライブラリ

| ライブラリ | ライセンス |
|---|---|
| [AzooKeyKanaKanjiConverter](https://github.com/azooKey/AzooKeyKanaKanjiConverter) | MIT License |
| azooKey_dictionary_storage | Apache License 2.0 |
| azooKey_emoji_dictionary_storage | Mozc emoji data (BSD 3-Clause) |
| [swift-algorithms](https://github.com/apple/swift-algorithms) | Apache License 2.0 |
| [swift-collections](https://github.com/apple/swift-collections) | Apache License 2.0 |
| [swift-numerics](https://github.com/apple/swift-numerics) | Apache License 2.0 |
| [swift-tokenizers](https://github.com/ensan-hcl/swift-tokenizers)（swift-transformers のフォーク） | Apache License 2.0 |
| [Jinja](https://github.com/johnmai-dev/Jinja) | MIT License |
