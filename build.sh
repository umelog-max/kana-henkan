#!/bin/zsh
# ===============================================
#  カナ変換アプリを組み立てて、デスクトップに置くスクリプト
#  使い方: ターミナルで  ./build.sh
# ===============================================
set -e
cd "$(dirname "$0")"
APP="カナ変換.app"

echo "① 前回のアプリを削除"
rm -rf "build/$APP"
mkdir -p "build/$APP/Contents/MacOS"

echo "② Swift（SwiftUI）のプログラムを機械語に変換（コンパイル）"
swiftc -O -parse-as-library main.swift -o "build/$APP/Contents/MacOS/KanaHenkan"

echo "③ アイコンと設定ファイル（Info.plist）を作成"
mkdir -p "build/$APP/Contents/Resources"
swift make_icon.swift "character.textbox.ja" A06CD5 6A3FA0 "build/$APP/Contents/Resources/AppIcon.icns"
cat > "build/$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>カナ変換</string>
  <key>CFBundleDevelopmentRegion</key><string>ja</string>
  <key>CFBundleLocalizations</key><array><string>ja</string></array>
  <key>CFBundleDisplayName</key><string>カナ変換</string>
  <key>CFBundleIdentifier</key><string>local.kana-henkan</string>
  <key>CFBundleExecutable</key><string>KanaHenkan</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

echo "④ 自分用の署名＋サンドボックス（通信・ファイルアクセス禁止）をつける"
codesign --force --sign - --entitlements KanaHenkan.entitlements "build/$APP"

echo "⑤ デスクトップにコピー"
rm -rf "$HOME/Desktop/$APP"
cp -R "build/$APP" "$HOME/Desktop/"
echo "完了！ デスクトップの「$APP」をダブルクリックで起動できます。"
