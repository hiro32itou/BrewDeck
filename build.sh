#!/bin/bash
# BrewDeck.app を dist/ にビルドする（Apple Silicon専用）
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64

APP="dist/BrewDeck.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"
cp "$BIN_DIR/BrewDeck" "$APP/Contents/MacOS/BrewDeck"
cp "Support/Info.plist" "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp "Support/askpass.sh" "$APP/Contents/Resources/askpass"
chmod 755 "$APP/Contents/Resources/askpass"
# アプリアイコン（図柄を変えるときは Support/make_icon.sh で作り直す）
cp "Support/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
# ライセンスの文面をアプリにも同梱する
cp "LICENSE" "$APP/Contents/Resources/LICENSE"
# 対応言語を宣言する。macOSが用意するメニューなどが、設定した言語に合うようになる。
for LANG_CODE in en ja zh-Hans es; do
    mkdir -p "$APP/Contents/Resources/$LANG_CODE.lproj"
    touch "$APP/Contents/Resources/$LANG_CODE.lproj/Localizable.strings"
done
# 署名する。証明書の識別子はソースに含めず、次のどちらかで指定する。
#   - 環境変数 BREWDECK_SIGN_IDENTITY
#   - このフォルダの .signing.local（1行目に識別子。git の管理対象外）
# 識別子は `security find-identity -v -p codesigning` で調べられる。
# 指定が無い、または証明書が見つからないときは、その場限りの署名（ad-hoc）にする。
IDENTITY="${BREWDECK_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ] && [ -f .signing.local ]; then
    IDENTITY="$(head -n 1 .signing.local | tr -d '[:space:]')"
fi
if [ -n "$IDENTITY" ] && security find-identity -v -p codesigning | grep -q "$IDENTITY"; then
    codesign --force --sign "$IDENTITY" "$APP"
    echo "署名: 指定の証明書"
else
    codesign --force --sign - "$APP"
    echo "署名: その場限り（ad-hoc）"
fi

echo "ビルド完了: $(pwd)/$APP"

# アプリケーションフォルダに入れ替える。起動中なら終了し、入れ替え後に起動し直す。
INSTALLED="/Applications/BrewDeck.app"
WAS_RUNNING=0
if pgrep -x BrewDeck >/dev/null; then
    WAS_RUNNING=1
    pkill -x BrewDeck || true
    sleep 1
fi
rm -rf "$INSTALLED"
ditto "$APP" "$INSTALLED"
echo "コピー完了: $INSTALLED"
if [ "$WAS_RUNNING" = "1" ]; then
    open "$INSTALLED"
    echo "BrewDeck を起動し直しました"
fi
