# tpad-auto-switch build targets (macOS only)
#
# Default `make` is `make dev`: test, install the CLI to $(PREFIX)/bin, then restart the daemon from there.
# The daemon (LaunchAgent) runs the installed binary, so later rebuilds in .build/ do not touch it until `make install`.
# After `make install`, run the CLI directly: `tpad-auto-switch start|stop|restart|switch|status`.
# Each recipe is one shell via backslash continuations.

SHELL   = /bin/bash
PREFIX ?= $(HOME)/.local
BUILT  := .build/release/tpad-auto-switch
BIN    := $(PREFIX)/bin/tpad-auto-switch
LOG    := $(HOME)/Library/Logs/tpad-auto-switch.log
SPEC   := spec/TpadAutoSwitch.tla

.DEFAULT_GOAL := dev
.PHONY: dev help build check test spec install uninstall start stop restart switch status log need-macos

dev: test install ## テストのあと CLI をインストールし、daemon を再起動する（既定）

help: ## 利用可能なターゲット一覧を表示する
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

build: need-macos ## リリースビルドを作る（.build/release/tpad-auto-switch）
	swift build -c release

check: ## リポジトリの検査（scripts/check.sh）を実行する
	bash scripts/check.sh

test: check build spec ## 検査・swift test・形式検証（everystate）を実行する
	swift test

spec: ## TLA+ の仕様を everystate で検査する（違反時は終了コード 12）
	@command -v everystate >/dev/null || { echo "error: everystate not found" >&2; exit 1; }
	everystate $(SPEC)

install: build ## CLI を $(PREFIX)/bin にコピーし、daemon をそこから再起動する
	mkdir -p "$(PREFIX)/bin"
	install -m 755 "$(BUILT)" "$(BIN)"
	"$(BIN)" restart
	@case ":$$PATH:" in *":$(PREFIX)/bin:"*) ;; *) echo "note: $(PREFIX)/bin が PATH にありません" >&2;; esac

uninstall: ## daemon を止め、インストールした CLI を削除する
	-"$(BIN)" stop
	rm -f "$(BIN)"

start: ## daemon を開始する（~/.config/tpad-auto-switch/config.yaml が必要）
	"$(BIN)" start

stop: ## daemon を停止する（ログイン時にも起動しなくなる）
	"$(BIN)" stop

restart: ## daemon を再起動する（設定の変更を反映する）
	"$(BIN)" restart

switch: ## daemon に切り替えを頼む（持っていれば手放し、無ければつなぐ）
	"$(BIN)" switch

status: ## トラックパッドの状態と daemon の稼働を表示する
	"$(BIN)" status

log: ## デーモンのログを追いかけて表示する
	tail -F $(LOG)

need-macos:
	@if [ "$$(uname -s)" != "Darwin" ]; then echo "error: tpad-auto-switch needs macOS" >&2; exit 1; fi
