#!/bin/bash
# Development-only research run. Does not build/install/modify post.app.
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/environment.sh
bash Tools/build-dependencies.command
lab="$PWD/.build/102mp"
mkdir -p "$lab/fixtures" "$lab/outputs" "$lab/reports"
swiftc -O -sdk "$POST_SDK" Tools/generate-102mp.swift -o "$lab/generate-fixture"
for spec in 'P3-RGBA16-o1 p3 1 opaque' 'P3-RGBA16-o6 p3 6 opaque' 'AdobeRGB-RGBA16-o1 adobe 1 opaque' 'sRGB-RGBA16-alpha-o1 srgb 1 alpha'; do
  read -r name profile orientation alpha <<< "$spec"
  file="$lab/fixtures/synthetic-102MP-$name.tiff"
  if [[ ! -f "$file" ]]; then "$lab/generate-fixture" "$file" "$profile" "$orientation" "$alpha"; fi
done
shasum -a 256 "$lab"/fixtures/*.tiff > "$lab/reports/fixtures-before.sha256"
swift build --package-path Packages/PostEngine --product post-diagnostic -c release --scratch-path "$lab/baseline" "${POST_SWIFT_OPTIONS[@]}"
swift build --package-path Packages/PostEngine --product post-diagnostic -c release --scratch-path "$lab/benchmark" "${POST_SWIFT_OPTIONS[@]}" -Xswiftc -DPOST_102MP_BENCHMARK
baseline="$lab/baseline/arm64-apple-macosx/release/post-diagnostic"
bench="$lab/benchmark/arm64-apple-macosx/release/post-diagnostic"
# Unique report directory retains earlier evidence, including incomplete watchdog runs.
run_dir=$(mktemp -d "$lab/reports/run-XXXXXX")
run_case() {
  local name="$1" input="$2" width="$3" repeats="$4"
  set +e
  "$bench" "$lab/fixtures/$input" "$lab/outputs" "$width" --repeat "$repeats" --report "$run_dir/$name.json" > "$run_dir/$name.log" 2>&1
  local code=$?
  set -e
  printf 'EXIT_CODE=%s\n' "$code" >> "$run_dir/$name.log"
  echo "$name: exit $code"
  # Exit 86/87 is a bounded benchmark failure, never a passing job.
  if [[ "$code" != 0 && "$code" != 86 && "$code" != 87 ]]; then cat "$run_dir/$name.log"; exit "$code"; fi
}
set +e
"$baseline" "$lab/fixtures/synthetic-102MP-P3-RGBA16-o1.tiff" "$lab/outputs" 1440 > "$run_dir/stock-guard.log" 2>&1
code=$?
set -e
printf 'EXIT_CODE=%s\n' "$code" >> "$run_dir/stock-guard.log"
[[ "$code" == 0 ]]
run_case p3-o1-1080 synthetic-102MP-P3-RGBA16-o1.tiff 1080 2
run_case p3-o1-3072 synthetic-102MP-P3-RGBA16-o1.tiff 3072 2
run_case p3-o1-1440-batch synthetic-102MP-P3-RGBA16-o1.tiff 1440 5
run_case adobe-o1-1440 synthetic-102MP-AdobeRGB-RGBA16-o1.tiff 1440 1
run_case srgb-alpha-o1-1440 synthetic-102MP-sRGB-RGBA16-alpha-o1.tiff 1440 1
run_case p3-o6-1440 synthetic-102MP-P3-RGBA16-o6.tiff 1440 2
set +e
"$bench" "$lab/fixtures/synthetic-102MP-P3-RGBA16-o1.tiff" "$lab/outputs" 1440 --cancel-at 0.4 > "$run_dir/cancellation.log" 2>&1
code=$?
set -e
printf 'EXIT_CODE=%s\n' "$code" >> "$run_dir/cancellation.log"
[[ "$code" == 3 ]]
swiftc -O -sdk "$POST_SDK" Tools/validate-102mp.swift -o "$lab/validate-output"
"$lab/validate-output" "$run_dir"
python3 Tools/inspect-102mp-jpeg.py "$run_dir"
shasum -a 256 -c "$lab/reports/fixtures-before.sha256"
python3 Tools/summarize-102mp.py "$run_dir"
echo "Research reports: $run_dir"
echo "Process success does not mean the 4 GiB acceptance budget passed; inspect each peak and watchdog status."
