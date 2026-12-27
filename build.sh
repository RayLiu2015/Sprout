#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ $# -ne 0 ]]; then
    echo "请直接运行 ./build.sh，构建结果在 .build 目录中。" >&2
    exit 2
fi
app=".build/芒种草稿.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -X Info.plist "$app/Contents/Info.plist"
swiftc Sources/Theme.swift Tools/main.swift -o .build/Icon
.build/Icon
iconutil -c icns .build/Sprout.iconset -o "$app/Contents/Resources/Sprout.icns"
binary="$app/Contents/MacOS/Sprout"
swiftc -target "$(uname -m)-apple-macosx14.0" -O -whole-module-optimization \
    -file-prefix-map "$PWD=." -debug-prefix-map "$PWD=." -module-name Sprout \
    Sources/*.swift -o "$binary"
strip -S -x "$binary"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
echo "已构建 $app"
