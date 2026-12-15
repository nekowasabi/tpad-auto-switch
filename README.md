# tpad-auto-switch

Apple 純正の Magic Trackpad を、いま使っている Mac へ自動でつなぎ替える常駐プログラムです。各 Mac に同じものを入れて使います。メニューバーのアプリはありません。

## 仕組み

1. 画面ロックを解除するか、スリープから復帰すると、その Mac は「使用中」になります。
2. 使用中の Mac は、トラックパッドがつながっていなければ、ペアリングして接続を試みます。ほかの Mac（先客）がつないでいる間は失敗し、先客から奪いません。
3. 先客がロックしても、つないだままにします。使用中で未接続の Mac は、ペアリングの前に毎回「ロック中なら手放して」と送り、先客がロック中ならペアリングを解除して手放します。`retry_interval_seconds` ごとに繰り返すので、先客をロックすれば移ります。
4. つないでいない Mac で `switch` を実行すると、「手放して」と送ります。先客は使用中でも手放し、次のロック解除かスリープ復帰まで取り返しません。つないでいる Mac で `switch` を実行すると、その場で手放します。
5. Mac 同士の通信は、この2種類の UDP の一斉送信（47821 番）だけです。2台が同じネットワークにいる必要があります。初回は macOS がローカルネットワークの利用許可を求めます。

トラックパッドは1台分の鍵しか持たず、鍵が残っている間は別の Mac とペアリングできません。どの Mac ともペアリングしないまま数分たつと応答しなくなり、電源の入れ直しが必要になります（2台で実測）。先客がスリープしている間は手放すよう頼めないので、移す前に先客を起こしてください。

トラックパッドを USB ケーブルで別の Mac につないでペアリングすると、元の Mac に古い鍵が残り、`switch` でつなげなくなります。元の Mac の「システム設定 → Bluetooth」でトラックパッドの登録を1回解除してください。`switch` で移したときは自動で解除されるので、この操作は要りません。

## 必要なもの

- macOS 12 以降、Swift 5.9 以降（Xcode）
- 形式検証を流すときは `everystate`
- 外部の Swift パッケージは使いません。

## 使い方

1. 設定ファイル `~/.config/tpad-auto-switch/config.yaml` を作ります。アドレスは `system_profiler SPBluetoothDataType` の Magic Trackpad の欄で確かめます。

   ```yaml
   device: AA-BB-CC-DD-EE-FF
   retry_interval_seconds: 10
   ```

   `device` は必須です。区切りは `-` でも `:` でもかまいません。`retry_interval_seconds` は正の整数で、省略すると10秒です。未知のキーや重複があると、起動時にエラーで止まります。

2. `make` を実行します。テストを通してから CLI を `~/.local/bin/tpad-auto-switch` にインストールし、daemon（LaunchAgent `local.tpad-auto-switch`）をそこから再起動します。以後は `tpad-auto-switch start` のように直接実行できます（`~/.local/bin` が PATH に入っている前提。別の場所なら `make PREFIX=/usr/local`）。
3. `make log` で動きを確かめます。ログは `~/Library/Logs/tpad-auto-switch.log` に1行1イベントで出ます。

## コマンド

| コマンド | 内容 |
|---|---|
| `tpad-auto-switch start` | daemon を開始する。ログイン時にも自動で起動する |
| `tpad-auto-switch stop` | daemon を停止する。ログイン時にも起動しなくなる |
| `tpad-auto-switch restart` | daemon を再起動する。設定の変更や再ビルドを反映する |
| `tpad-auto-switch switch` | daemon に切り替えを頼む。この Mac が持っていれば手放し、次のロック解除かスリープ復帰までつなぎ直さない。持っていなければすぐにつなぎに行く |
| `tpad-auto-switch status` | トラックパッドの paired / connected と、daemon の稼働を表示する |
| `make` | ビルド、形式検証、テストのあと、CLI をインストールして daemon を再起動する |
| `make install` / `make uninstall` | CLI のインストールと削除（削除の前に daemon を止める） |
| `make test` | ビルド、`everystate` による形式検証、`swift test` |
| `make start` / `stop` / `restart` / `switch` / `status` | インストールした CLI で上の各コマンドを実行する |
| `make log` | ログを追いかけて表示する |

switch は daemon を通して動くので、daemon が止まっているとエラーになります。手で切り替えるときは、使いたい Mac でだけ switch を実行します。

daemon はインストールした `~/.local/bin/tpad-auto-switch` を実行します。ビルドし直しただけでは daemon は変わらないので、`make install` で反映してください。

## ファイル

| パス | 内容 |
|---|---|
| `Sources/tpad-auto-switch/` | 本体。状態機械（StateMachine.swift）、Bluetooth 操作、常駐処理、LaunchAgent、設定の読み込み |
| `Tests/TpadAutoSwitchTests/` | 状態機械と設定のテスト |
| `spec/TpadAutoSwitch.tla` | TLA+ の仕様。排他性・先客の維持・頼まれたあとの解放・再取得・switch で手放したあと取り返さないことを検査 |
| `VERIFICATION.md` | 検証項目と、TLA+ の性質・テスト・実機手順の対応表 |
| `VERIFY.md` | 2台の Mac で動作を確かめる手順と、元に戻す手順 |
| `DESIGN.md` | 設計案と実験結果 |
| `scripts/check.sh` | コンパイラでは止められない誤りの検査。`make check` で実行する |

## まだ確かめていないこと

- 使用中の Mac へ、ロックした Mac から自動で移るか（2台での実測）
- 両方向の `switch` を続けて実行したときの安定性

## 元に戻す

`make uninstall` で daemon を止め、インストールした CLI を削除します。設定ファイルとログは残るので、不要なら手で消してください。トラックパッドが戻らないときは、使いたい Mac に USB ケーブルで一度つなぎます。
