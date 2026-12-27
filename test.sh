#!/bin/bash
# 核心测试和界面测试互不依赖，同时跑。界面测试的截图在 .build/shots
set -u
cd "$(dirname "$0")"
mkdir -p .build
app=$(ls Sources/*.swift | grep -v main.swift)
(swiftc Sources/{Store,Titles,Sublime,Reader}.swift Tests/core/*.swift -o .build/CoreTests && .build/CoreTests) & core=$!
(swiftc -j 4 $app Tests/ui/*.swift -o .build/UITests && .build/UITests .build/shots) & ui=$!
wait $core; a=$?
wait $ui; b=$?
exit $((a || b))
