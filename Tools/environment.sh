#!/bin/bash
# Source from the project root.
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/clang-cache"
export POST_SDK="${POST_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
POST_SWIFT_OPTIONS=(--sdk "$POST_SDK" --cache-path "$PWD/.build/spm-cache" --config-path "$PWD/.build/spm-config" --security-path "$PWD/.build/spm-security" --disable-sandbox --build-system native)
