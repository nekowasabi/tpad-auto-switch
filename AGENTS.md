# tpad-auto-switch: agent rules

- Before you finish a change, run `make test`. CI runs the same command.
- When the operator corrects you, fix the mistake and add a row below. If the row was already there and nothing enforces it, enforce it in the same change: architecture first, then types or `scripts/check.sh`, then a test.
- Drop a row once its mistake can't happen.

| Rule | Enforced by |
|---|---|
| This repo is public: no real Bluetooth addresses. Use AA-BB-CC-DD-EE-FF | `scripts/check.sh` |
| Ask `Trackpad.connected` whether the trackpad is connected, never IOBluetooth's `isConnected()` | `scripts/check.sh` |
| Only `Trackpad.swift` talks to IOBluetooth | `scripts/check.sh` |
| Only the code that failed states the reason. The CLI shows the daemon's last result and does not guess | `LaunchAgent.lastResult`, `testLastResultIsTheLastFinishedAttempt` (the new-message case: nothing) |
| Every test and every TLA+ action has a row in `VERIFICATION.md` | `scripts/check.sh` |
| Usage steps live in `README.md`, hardware facts and decisions in `DESIGN.md`. Update them in the same commit as the behavior | nothing: judgment |
| Before building on a hardware or macOS behavior, find it in the table in `DESIGN.md`, or try it on the device and add it there. Passing tests and the TLA+ spec only prove the logic | nothing: CI has no trackpad |
