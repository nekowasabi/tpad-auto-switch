# Magic Trackpad の検証項目

A と B は同じトラックパッドを登録した Mac。以下は合格条件で、実機結果は未記入。準備と記録方法は [VERIFY.md](VERIFY.md) に従う。Swift の欄はテスト関数名を示す。

| 項目 | TLA+ の性質 | Swift のテスト | 2台での操作と合格条件 |
|---|---|---|---|
| 初期状態 | OnlyActiveStarts, InactiveSafe | testInitiallyLocked | B をロックしたまま A をロック。B は接続を試みない |
| 解除で取得 | SoloProgress | testUnlockConnects | A をロック後、B を解除。B で接続開始が記録され、カーソルが動く |
| 先客と排他性 | Exclusive, NoSteal | testConnectedDoesNotRetry | A 接続中に B を解除。A で操作を続けられ、同時に両機の接続が成立しない |
| タイムアウト後の再試行 | SoloProgress, SingleFlight | testTimeoutRetriesOnTick | A 使用中の B でタイムアウトを確認。B は完了前に試行を重ねず、次の周期で再試行する。A をロックすると B が取得する |
| ロックで解放 | EventuallyRelease | testLockReleases | A をロック。切断が記録され、ロック中に再接続しない |
| 睡眠と復帰 | EventuallyRelease, SoloProgress | testSleepReleasesAndWakeReconnects | A をスリープ。B に移ったら B をロック。A は復帰してロックが外れたときに再取得する |
| ロックしたまま復帰 | OnlyActiveStarts, InactiveSafe | testWakeWhileLockedDoesNotConnect | A をロックして眠らせ、復帰しても解除せずに待つ。B の接続が続き、A の接続開始がない |
| 睡眠中の解除 | OnlyActiveStarts, InactiveSafe | testUnlockWhileAsleepWaitsForWake | A の復帰と解除を続けて行い、通知が逆順でも両方そろうまで試行しない。逆順を再現できない場合は単体テストで確認 |
| 接続中の重複通知 | SingleFlight | testNoOverlappingConnect | A 使用中に B を解除。B の接続処理中に周期が来ても新たな試行を始めない |
| 遅れて成功 | InactiveSafe, EventuallyRelease | testLateConnectionIsReleased | B が試行中に B、A の順にロック。B で成功が遅れて届いた場合、直後に解放する |
| 切断中の解除 | SoloProgress | testUnlockDuringRelease | A をロック後すぐに解除。切断が完了するまで接続を重ねず、完了後に再取得を試す |
| 外部切断 | SoloProgress | testDisconnectedRetries | A の接続中に機器の電源を切り、再投入。B をロックしたまま A が再試行する |
| ロック中の自発的な再接続 | InactiveSafe（接続の発生自体はモデル外） | testSpontaneousReconnectWhileLockedIsReleased | A をロックしたまま機器の電源を入れ直す。A に再接続された場合は次の確認で手放す |
| switch で手放す | YieldReleases, YieldNoRetake | testToggleWhileConnectedHandsOver | A で switch。A が切断し、ロック解除かスリープ復帰まで取り返さない。その間に B が取得できる |
| 別の Mac の switch で手放す | YieldReleases, YieldNoRetake | testHandOverReleasesOnlyWhenConnected | 同じネットワークの B で switch。A がつないでいれば切断し、ロック解除かスリープ復帰まで取り返さない。つないでいなければ何もしない |
| switch で取りに行く | SoloProgress | testToggleWhileDisconnectedConnectsNow | A が手放したあと B で switch。周期を待たずに接続を試みる。ロック中の switch は何もしない |
| 自分の合図を無視 | モデル外 | testRequestIsAcceptedOnlyFromAnotherMacForTheSameDevice | B で switch。B 自身の合図が遅れて届いても、B は手放さない |
| 設定 | モデル外 | testDeviceOnlyUsesDefaultRetryInterval, testReadsBothKeysWithCommentsBlankLinesAndQuotes, testRejectsInvalidInput | 両機で同じアドレスを使う。未指定の間隔は10秒。設定なし、不正な値、未知・重複キーは status が理由を表示して非0終了する |
| 開始と停止 | モデル外 | 対象外 | 両機で start 後にログを確認し、restart で pid が変わり、stop 後に常駐が止まることを確認する |

## 検査方法

```sh
everystate spec/TpadAutoSwitch.tla
everystate -json -dump dot,actionlabels /tmp/tpad-auto-switch-full.dot spec/TpadAutoSwitch.tla
swift test
```

[状態遷移図](spec/TpadAutoSwitch.dot) は全体の DOT 出力を A の状態に絞り、同じ遷移をまとめ、変化のない辺を省いたもの。2台分の144状態から1台分の13状態・40遷移が得られる。各辺の名前は遷移前後の差と [TpadAutoSwitch.tla](spec/TpadAutoSwitch.tla) から復元した。下図はロックと睡眠を「使用停止」にまとめた要約。解除と復帰のうち、使用中になる最後の通知を「再開」と呼ぶ。

```mermaid
stateDiagram-v2
    state "使用停止・未接続" as Idle
    state "使用中・再試行待ち" as Wait
    state "使用中・接続試行中" as Opening
    state "使用停止・接続結果待ち" as Late
    state "使用中・接続済み" as Held
    state "使用停止・切断中" as Closing
    state "使用再開・切断結果待ち" as Resume
    [*] --> Idle
    Idle --> Opening: 再開
    Opening --> Held: 接続成功
    Opening --> Wait: タイムアウト
    Wait --> Opening: 再試行
    Wait --> Idle: ロックか睡眠
    Held --> Wait: 外部切断
    Held --> Closing: ロックか睡眠
    Opening --> Late: ロックか睡眠
    Late --> Opening: 再開
    Late --> Idle: タイムアウト
    Late --> Closing: 遅れて接続成功
    Closing --> Idle: 切断完了
    Closing --> Resume: 再開
    Resume --> Closing: ロックか睡眠
    Resume --> Opening: 切断完了
```

## 対応する遷移

Mac ごとにロックと睡眠を独立に記憶し、両方が解除された場合だけ使用中とする。接続の実測値と処理中の操作を別に持つ。初期状態はロック・起床・未接続・操作なし。起動時に実機の状態を反映する。

| TLA+ | Swift の入力 | 動作 |
|---|---|---|
| Lock / Unlock | lock / unlock | ロック状態を更新する |
| WillSleep / DidWake | willSleep / didWake | 睡眠状態だけを更新する |
| RetryTick | retryTick | 待機中なら接続を試みる |
| ConnectSuccess | connected | 接続を確定。既にロック中か睡眠中なら解放する |
| ConnectTimeout | disconnected | 接続試行を終え、次の周期まで待つ |
| Disconnect | disconnected | 解放を完了。解放中に使用を再開していれば接続を試みる |
| LinkLoss | disconnected | 接続を失ったら次の周期で再試行する |

操作中の通知は状態だけを更新する。Swift は処理中でないときに実際の接続状態を確認する。外部切断を最初に観測した周期では LinkLoss と RetryTick を続けて処理する。Swift の出力は connect / release / none。接続先の空き判定はトラックパッドの挙動を表す。各 Mac は相手の状態を読まない。

## 公平性と適用範囲

周期処理・接続試行の完了・切断の完了には弱公平性を置く。空き状態での接続成功には強公平性を置く。空き状態での試行が何度も可能なら、いつかは成功するとの仮定である。使用中の Mac が1台に落ち着いたときの再取得を検査する。機器の電源断が続く場合、ペアリングに失敗し続ける場合、通知の欠落、睡眠前に切断が間に合うかどうかはこの仮定では保証できない。

先客がいれば接続成功は起きず、試行はタイムアウトする。この制約は機器についての仮定であり、モデル検査で実機の挙動を証明することはできない。NoSteal は使用中の先客が解放を開始していない限り、外部切断を除いて接続が続くことを確認する。SoloProgress は外部切断も起こり得るため、接続が永久に続くことまでは要求しない。切断命令の失敗はモデル外で、実装ではロックまたは睡眠中に次の周期で再試行する。
