#!/bin/zsh
set -e
cd "$(dirname "$0")"
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "请先安装 XcodeGen：brew install xcodegen"
  exit 1
fi
xcodegen generate
open InterviewSpeakingCoach.xcodeproj
