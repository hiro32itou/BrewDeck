#!/bin/sh
# brew が sudo を必要としたときに呼ばれる。起動中の BrewDeck に問い合わせ、
# 返ってきたパスワードを標準出力で sudo に渡すだけで、どこにも保存しない。
# BrewDeck が応答しない・キャンセルされた場合は失敗し、brew 側の操作も中止される。
SOCK="$HOME/Library/Application Support/BrewDeck/askpass.sock"
[ -S "$SOCK" ] || exit 1
PW=$(printf '%s\n' "$1" | /usr/bin/nc -U "$SOCK") || exit 1
[ -n "$PW" ] || exit 1
printf '%s\n' "$PW"
