<p align="center">
  <img src="Resources/LogiBattery.png" width="96" height="96" alt="LogiBattery">
</p>
<h1 align="center">LogiBattery</h1>
<p align="center">ロジクールのキーボードとマウスの残量をMacのメニューバーに2段で表示。アイコンを隠して、残量だけを表示することもできます。</p>
<p align="center"><a href="./README.ja.md"><strong>🇯🇵 日本語</strong></a> ｜ <a href="./README.md">🇺🇸 English</a> ｜ <a href="./README.zh-CN.md">🇨🇳 简体中文</a></p>
<p align="center">
  <a href="https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3"><img src="docs/images/version.svg" alt="v1.2.3"></a>
  <img src="docs/images/macos.svg" alt="macOS 15+">
  <img src="docs/images/chip.svg" alt="Apple Silicon">
  <img src="docs/images/swift.svg" alt="Swift 6.2.3">
</p>
<p align="center">
  <a href="https://github.com/songoku-coder/LogiBattery/releases/download/v1.2.3/LogiBattery-1.2.3-macOS-arm64.zip"><img src="docs/images/ja/download.svg" width="300" height="44" alt="Mac版をダウンロード · v1.2.3"></a><br>
  <sub><a href="https://github.com/songoku-coder/LogiBattery/releases/download/v1.2.3/SHA256SUMS.txt">SHA-256</a>　·　<a href="https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3">リリースノート</a>　·　macOS 15+ / arm64</sub>
</p>
<p align="center">
  <img src="docs/images/ja/overview-light.png" width="816" alt="ライトモードで表示したキーボードとマウスの残量"><br>
  <sub>実際のアプリ画面です。デバイス、残量、アクセス権の状態にはサンプルデータを使用しています。</sub>
</p>

## メニューバーの表示を選ぶ

「一般」またはメニューバーのメニューで**「デバイスアイコンを表示」**をオフにすると、上段にキーボード、下段にマウスの残量だけが表示されます。どちらで切り替えてもすぐに反映され、次回起動時も設定が引き継がれます。初期設定ではアイコンが表示され、従来よりも数字との間隔が狭くなっています。

| 1.2.2 | 1.2.3 · アイコンあり | 1.2.3 · 残量のみ |
| :---: | :---: | :---: |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-before-dark.png"><img src="docs/images/bar-before-light.png" width="108" height="44" alt="1.2.2 · 86% / 72%"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-icons-dark.png"><img src="docs/images/bar-icons-light.png" width="78" height="44" alt="1.2.3 · アイコンあり · 86% / 72%"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-plain-dark.png"><img src="docs/images/bar-plain-light.png" width="54" height="44" alt="1.2.3 · 残量のみ · 86% / 72%"></picture> |
| 54 pt | 39 pt | 27 pt |

高さ22 ptのボタンで、どちらも充電していないときの表示幅を測定しました。残量のみの表示は54 ptから27 ptになり、1.2.2に比べて**表示幅が50%縮小**しました。画像はサンプルデータを使った実際の画面を拡大したものです。macOSが追加する余白は含みません。充電中はどちらの表示でも緑の稲妻の分だけ7 pt広がります。残量低下時の色分けや、残量が不明なときの「--」もそのままです。

## 1つのアイコンで、2台の残量を確認

- **上段にキーボード、下段にマウス。** 残量を個別に表示します。11〜20%はオレンジ、10%以下は赤、充電中は緑の稲妻が目印です。Dockには表示されません。
- **詳しい情報はウインドウで。** デバイスのイラストとともに、充電状況、接続方法、最終更新時刻を表示。「診断」から取得状況も確認できます。4つの画面すべてがライトモードとダークモードに対応しています。
- **残量低下を個別に通知。** 通知をオンにすると、残量が20%以下になったときにお知らせします。充電中や残量を取得できないときは通知しません。
- **必要なときに更新。** 手動で更新できるほか、自動更新の間隔を1分、5分、10分、30分、60分から選べます。初期設定は5分です。
- **言語をその場で切り替え。** macOSの設定に従うか、日本語、英語、簡体字中国語から選べます。メニューバーとウインドウのどちらで変更しても、両方にすぐ反映されます。

## 画面の紹介

| デバイス · ダークモード | 一般 |
| :---: | :---: |
| ![デバイス · ダークモード](docs/images/ja/overview-dark.png) | ![一般](docs/images/ja/general-light.png) |
| **通知** | **アプリ情報** |
| ![通知](docs/images/ja/notices-light.png) | ![アプリ情報](docs/images/ja/about-dark.png) |

## システム要件と対応機器

**macOS 15以降を搭載したAppleシリコンMac（arm64）** が必要です。Intel Macには対応していません。取得できる情報は機種や接続方法によって異なります。

| 接続方法 | 対応状況 |
| --- | --- |
| macOSから取得 | 初期設定では、macOSが提供するロジクール製キーボードとマウスの正確な残量を使用します。 |
| Logi Bolt | USB-Aレシーバー `046D:C548` では直接取得を有効にできます。以前の動作確認では、このレシーバー経由でMX Keys SとMX Master 3Sの残量を取得できました。 |
| Bluetooth | 対応するロジクールのHID++インターフェイスを備えた一部の機種で直接取得できます。 |

Unifyingや製品IDの異なるBoltレシーバー経由の直接取得には対応していません。1.2.3のテストには模擬デバイスを使用しており、実機での再検証は行っていません。

## インストールとアップデート

1. 上のボタンからアプリのZIPファイルをダウンロードし、SHA-256の照合用ファイルも同じフォルダに保存します。ターミナルでそのフォルダに移動し、`shasum -a 256 -c SHA256SUMS.txt` を実行して `OK` と表示されることを確認します。
2. 旧バージョンを使用中の場合は、メニューバーから終了します。ZIPファイルを展開し、`LogiBattery.app` を「アプリケーション」フォルダに移動して開きます。アップデートの場合は旧版を置き換えてください。設定は引き継がれます。
3. 本アプリは **アドホック署名** で配布しています。Developer IDによる署名とAppleの公証は受けていないため、macOSが起動をブロックする場合があります。入手元とチェックサムを確認し、照合に失敗した場合やマルウェアの警告が出た場合は実行しないでください。ソースからビルドすることもできます。

## アクセス権とプライバシー

- **入力監視** はBoltまたはBluetooth経由で残量を直接取得する場合にのみ必要です。「システム設定」→「プライバシーとセキュリティ」→「入力監視」でLogiBatteryを許可し、アプリを終了して開き直してから「一般」で直接取得をオンにします。アップデート後に再度許可が必要な場合があります。
- **通知** と **ログイン時に開く** は初期設定ではオフです。通知を初めてオンにすると、macOSから許可を求められます。
- 残量データはMac内でのみ処理します。キー入力、マウス操作、シリアル番号、Bluetoothアドレスは記録しません。ペアリングも変更しません。Boltの診断では問い合わせの回数やエラーの状態をMac内に記録します。バックグラウンド通信は行いません。「アプリ情報」のリンクをクリックするとブラウザが開きます。

## 使い方

メニューバーのアイコンをクリックして、残量を更新するか「LogiBatteryを開く」を選択します。⌘, で「一般」を開き、⌘W でウインドウを閉じます。閉じた後もメニューバーの表示は続きます。手動で起動するとウインドウが開き、ログイン時の自動起動では開きません。

「一般」→「言語」またはメニューバーの「言語」から表示言語を選べます。「システム設定に従う」では、macOSの優先する言語のうち、最も優先順位の高い対応言語を使います。中国語はすべて簡体字で表示し、対応言語がない場合は英語で表示します。手動で選んだ言語は次回の起動時にも引き継がれます。

## よくある質問

**残量が `--` になるのはなぜですか？** デバイスがスリープ中か、通信範囲外にあるか、残量を段階でしか通知できない可能性があります。充電完了の情報だけで100%とは表示しません。「デバイス」の「診断」をご確認ください。

**言語を変えるたびに再接続されますか？** いいえ。表示中のページはそのままで、残量の再取得も行いません。アクセス権の確認ダイアログはmacOSの言語設定に従います。

**削除したり、以前のバージョンに戻したりするには？** 「ログイン時に開く」をオフにし、アプリを終了して「アプリケーション」フォルダから削除します。必要に応じてアクセス権も取り消してください。旧版は[リリース一覧](https://github.com/songoku-coder/LogiBattery/releases)から入手できます。

## ソースからビルド

XcodeをインストールしたAppleシリコンMacで、クローンしたリポジトリのルートから実行します。SwiftUIとAppKitを使用し、外部パッケージには依存しません。

```sh
./Scripts/build.sh
open dist/1.2.3/LogiBattery.app
```

新しいビルドを開く前に、起動中のLogiBatteryを終了してください。デスクトップにログインした状態で `./Scripts/window-tests.sh` を実行すると、独立したテスト用アプリで模擬データを使ったテストができます。

## 更新履歴

- [1.2.3 · ビルド9](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3) — アイコンと残量の間隔を調整。アイコンを隠すと、通常時の表示幅が従来の半分になります。
- [1.2.2 · ビルド8](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.2) — 直接取得の信頼性、古い結果の扱い、残量低下の通知、スリープ復帰時の処理を改善。
- [1.2.0 · ビルド6](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.0) — 簡体字中国語に加え、日本語と英語に対応。言語の自動選択と再起動不要の切り替えが可能になりました。
- [1.1.0](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.1.0) — 4つの画面を備えたネイティブウインドウ、独自のキーボードとマウスのイラスト、メニューバーとの設定の同期を追加しました。
- [1.0.0](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.0.0) — メニューバーでの2段表示とLogi Bolt経由の残量の直接取得に対応しました。

---

本アプリはロジクールとは関係のない非公式のプロジェクトです。LinuxのHID++ドライバとSolaarのプロトコル情報を参考にしており、両プロジェクトのコードは同梱していません。各商標はそれぞれの権利者に帰属します。このリポジトリにはオープンソースライセンスが指定されていません。
