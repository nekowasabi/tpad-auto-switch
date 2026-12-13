# tpad-auto-switch build targets (macOS only)
#
# Default `make` is `make dev`: test, then restart the daemon (LaunchAgent) with the fresh build.
# The LaunchAgent points at the absolute path of .build/release/tpad-auto-switch,
# so rebuilding without restarting keeps the old binary running.
# Each recipe is one shell via backslash continuations.

SHELL = /bin/bash
BIN   := .build/release/tpad-auto-switch
LABEL := local.tpad-auto-switch
LOG   := $(HOME)/Library/Logs/tpad-auto-switch.log
SPEC  := spec/TpadAutoSwitch.tla

.DEFAULT_GOAL := dev
.PHONY: dev help build test spec start stop restart switch status log need-macos

dev: test ## テストのあと daemon を再起動する（既定）
	$(BIN) restart
	launchctl print "gui/$$(id -u)/$(LABEL)" | grep -E 'state =|pid ='

help: ## 利用可能なターゲット一覧を表示する
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

build: need-macos ## リリースビルドを作る
	swift build -c release

test: build spec ## swift test と形式検証（everystate）を実行する
	swift test

spec: ## TLA+ の仕様を everystate で検査する（違反時は終了コード 12）
	@command -v everystate >/dev/null || { echo "error: everystate not found" >&2; exit 1; }
	everystate $(SPEC)

start: build ## daemon を開始する（~/.config/tpad-auto-switch/config.yaml が必要）
	$(BIN) start

stop: ## daemon を停止する（ログイン時にも起動しなくなる）
	$(BIN) stop

restart: build ## daemon を再起動する（設定や再ビルドを反映する）
	$(BIN) restart

switch: ## daemon に切り替えを頼む（持っていれば手放し、無ければつなぐ）
	$(BIN) switch

status: build ## トラックパッドの状態と daemon の稼働を表示する
	$(BIN) status

log: ## デーモンのログを追いかけて表示する
	tail -F $(LOG)

need-macos:
	@if [ "$$(uname -s)" != "Darwin" ]; then echo "error: tpad-auto-switch needs macOS" >&2; exit 1; fi
