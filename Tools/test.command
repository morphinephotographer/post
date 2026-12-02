#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/environment.sh
bash Tools/build-dependencies.command
swift run --package-path Packages/PostEngine --scratch-path "$PWD/.build/checks-engine" "${POST_SWIFT_OPTIONS[@]}" PostEngineChecks --no-parallel
swift run --scratch-path "$PWD/.build/checks-workspace" "${POST_SWIFT_OPTIONS[@]}" PostWorkspaceChecks --no-parallel
