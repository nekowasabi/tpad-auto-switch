# 2台の Mac で Magic Trackpad の切り替えを確かめる

A はいまトラックパッドを使っている Mac、B は移動先。内蔵トラックパッドか別の入力機器を使える状態にする。実験中は USB ケーブルを抜き、Bluetooth 設定での再登録をしない。途中でペアリングをやり直すと、自動で移れたか判定できなくなる。

`make help` で使えるコマンドを一覧できる。`make` だけで、テストのあと CLI を `~/.local/bin` にインストールし、daemon を再起動する。以後は `tpad-auto-switch` を直接実行する。手で切り替えるときは、持っている Mac、使いたい Mac の順に `tpad-auto-switch switch` を実行する。

## 両機で準備する

1. macOS 12 以降で Swift 5.9 以降を使う。両機に同じソース一式を置き、各ディレクトリで次を実行する。外部パッケージは不要。

   ```sh
   swift build -c release
   swift test
   system_profiler SPBluetoothDataType
   mkdir -p ~/.config/tpad-auto-switch
   ```

2. A の Magic Trackpad の Bluetooth アドレスを確認する。両機で `~/.config/tpad-auto-switch/config.yaml` を開き、例のアドレスを実物のものに置き換える。既存の設定があれば内容を確認してから編集する。

   ```yaml
   device: AA-BB-CC-DD-EE-FF
   retry_interval_seconds: 10
   ```

   1行に1組ずつ指定する。アドレスはコロン区切りでもよい。間隔は正の整数で、省略時は10秒。未知のキーや重複はエラーになる。

3. 両機で `tpad-auto-switch status` を実行する。Bluetooth の利用許可を求められたら許可する。A は `paired=true connected=true`、B は `paired=true connected=false` が開始条件。B が未登録なら初回ペアリングが必要。両機の登録と A の無線接続がそろわなければ、準備段階で止まったことを記録する。tpad-auto-switch はペアリングを操作しない。

4. A、B の順でログイン中の利用者として次を実行する。登録直後から接続を試みる。sudo は使わない。

   ```sh
   tpad-auto-switch start
   launchctl print "gui/$(id -u)/local.tpad-auto-switch"
   tail -F ~/Library/Logs/tpad-auto-switch.log
   ```

   `~/Library/LaunchAgents/local.tpad-auto-switch.plist` はインストールした `~/.local/bin/tpad-auto-switch` を参照する。再ビルドのあとは `make install`、設定の変更のあとは `tpad-auto-switch restart` で反映する。手動で前面起動する `tpad-auto-switch daemon` と二重に動かさない。

## 実験1

両機の時計を合わせ、各回のログとカーソルが動いた時刻を残す。状態の確認には別のターミナルで `tpad-auto-switch status` を使う。

1. **先客の維持**。A は解除したまま操作し、B も解除する。B が接続を試みている間と試行後に、A の接続とカーソル操作が保たれることを確認する。A の操作が奪われたら試験を中止し、両機で登録を解除する。
2. **A から B**。B をロックし、進行中の試行があれば完了を待つ。A を Control＋Command＋Q でロックし、すぐ B を解除する。A の切断と B の接続完了を確認し、B でカーソルを動かす。A のロックから B の接続完了までと、B の解除から操作できるまでの秒数を別々に記録する。
3. **逆方向**。A と B を入れ替え、同じ手順で B から A へ戻す。両方向ともケーブルや再登録なしでカーソルが動けば、その往復では再ペアリング不要と判定できる。
4. **起きたまま待機**。今度は B を解除したまま A をロックする。B の再試行で移るか確認する。次はロックの代わりに A をスリープさせて試す。復帰した A がロック中なら接続を試みないことも確認する。

| 方向 | 先客のロック／睡眠時刻 | 切断完了 | 移動先の解除 | 接続完了 | 操作可能 | 所要秒数・結果 |
|---|---|---|---|---|---|---|
| A → B | | | | | | |
| B → A | | | | | | |

## ログの見方

時刻は UTC でミリ秒まで表示する。以下は例。起動時にも画面の状態に応じて `lock` または `unlock` が記録される。

```text
2026-12-13T08:00:00.000Z event=lock action=release result=started
2026-12-13T08:00:00.800Z event=disconnected action=release result=ok connected=false
2026-12-13T08:00:02.000Z event=unlock action=connect result=started
2026-12-13T08:00:03.200Z event=connected action=connect result=ok connected=true
```

上の例は最初の2行が A、後の2行が B。ロックから接続完了までは3.2秒。これは実測値ではない。再試行は `event=retryTick`、睡眠と復帰は `willSleep` と `didWake`。処理中の通知は `result=busy` になり、同時に次の接続を始めない。試作で約15秒かかったタイムアウトは `IOBluetooth(-536870186)`。再試行間隔は切り替え完了までの上限ではない。

タイムアウトだけでは再ペアリングが必要とは判定できない。先客側が実際に切断したか、電源、距離、両機の Bluetooth 許可と登録状態、ログの通知順を確認する。複数回失敗したら両機で登録を解除し、移動先で daemon を start して `tpad-auto-switch switch` を試す。再登録前は失敗し、USB で再登録して抜いた後にだけ回復するかを記録する。逆方向でも再現すれば、再ペアリングが必要な可能性が高い。

## 元に戻す

両機でログの追跡を Control＋C で終え、次を実行する。

```sh
tpad-auto-switch stop
launchctl print "gui/$(id -u)/local.tpad-auto-switch"
```

最後のコマンドでサービスが見つからなければ解除済み。設定とログ、現在の接続は残す。必要なら daemon を start したうえで、接続中の Mac、使う Mac の順に `tpad-auto-switch switch` を実行する。戻せなければ使う Mac に USB ケーブルで接続する。

全項目の合格条件は [検証表](VERIFICATION.md) を参照。
