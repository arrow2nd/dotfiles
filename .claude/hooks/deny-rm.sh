#!/usr/bin/env bash
# Home Manager で用意した実行環境を優先する。
export PATH="$HOME/.claude/bin:$PATH"
python3 -I "$(dirname "$0")/deny-rm.py" "$@" && exit 0

# agy は非ゼロ終了を無視するため、判定処理の異常も拒否として返す。
if [[ $1 == agy ]]; then
  echo '{"decision":"deny","reason":"rm の判定に失敗しました。フックの設定を確認してください。"}'
else
  exit 2
fi
