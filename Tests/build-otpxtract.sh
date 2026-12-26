#!/bin/bash
# Resolves the SwiftPM OtpXtract checkout for this repo and builds a cached static
# library + swiftmodule for standalone swiftc test scripts (macos | iphonesimulator).
set -euo pipefail

platform=${1:-macos}
root=$(cd "$(dirname "$0")/.." && pwd -P)

find_checkout() {
  if [[ -n "${OTPXTRACT_CHECKOUT:-}" && -d "$OTPXTRACT_CHECKOUT/runtimes/swift/Sources/OtpXtract" ]]; then
    echo "$OTPXTRACT_CHECKOUT"
    return 0
  fi

  local git_common repo_id_path repo_name repo_hash spm_dir
  git_common=$(git -C "$root" rev-parse --git-common-dir 2>/dev/null || echo "$root")
  if [[ "$git_common" != /* ]]; then
    git_common="$root/$git_common"
  fi
  repo_id_path=$(cd "$git_common" 2>/dev/null && pwd -P || echo "$root")
  repo_name=$(basename "$(dirname "$repo_id_path")")
  if [[ "$repo_name" == "/" || "$repo_name" == "." ]]; then
    repo_name=$(basename "$root")
  fi
  repo_hash=$(printf '%s' "$repo_id_path" | shasum -a 256 | awk '{print substr($1,1,12)}')
  spm_dir="${XCODE_SOURCE_PACKAGES_PATH:-$HOME/Library/Caches/XcodeWorktreeCache/SourcePackages/${repo_name}-${repo_hash}}"

  if [[ -d "$spm_dir/checkouts/OtpXtract/runtimes/swift/Sources/OtpXtract" ]]; then
    echo "$spm_dir/checkouts/OtpXtract"
    return 0
  fi

  local candidate
  for candidate in "$HOME"/Library/Developer/Xcode/DerivedData/CodeDrop-*/SourcePackages/checkouts/OtpXtract; do
    if [[ -d "$candidate/runtimes/swift/Sources/OtpXtract" ]]; then
      echo "$candidate"
      return 0
    fi
  done

  mkdir -p "$spm_dir"
  xcodebuild -project "$root/CodeDrop.xcodeproj" \
    -resolvePackageDependencies \
    -clonedSourcePackagesDirPath "$spm_dir" >/dev/null
  if [[ -d "$spm_dir/checkouts/OtpXtract/runtimes/swift/Sources/OtpXtract" ]]; then
    echo "$spm_dir/checkouts/OtpXtract"
    return 0
  fi

  echo "Unable to locate SwiftPM checkout for OtpXtract" >&2
  return 1
}

checkout=$(find_checkout)
src_dir="$checkout/runtimes/swift/Sources/OtpXtract"
rev=$(git -C "$checkout" rev-parse --short=12 HEAD 2>/dev/null || echo "unknown")
swift_sig=$(swiftc --version 2>&1 | head -n 1 | shasum -a 256 | awk '{print substr($1,1,8)}')

cache_base="${XCODE_CACHE_ROOT:-$HOME/Library/Caches/XcodeWorktreeCache}/SwiftModuleCache/OtpXtract"
out_dir="$cache_base/${platform}-${rev}-${swift_sig}"

if [[ ! -f "$out_dir/libOtpXtract.a" || ! -f "$out_dir/OtpXtract.swiftmodule" ]]; then
  tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/otpxtract-build.XXXXXX")
  trap 'rm -rf "$tmp_dir"' EXIT
  mkdir -p "$cache_base"
  case "$platform" in
    macos)
      swiftc -swift-version 6 -O -whole-module-optimization -parse-as-library \
        -module-name OtpXtract -emit-module -emit-library -static \
        -module-cache-path "$tmp_dir/cache" \
        -emit-module-path "$tmp_dir/OtpXtract.swiftmodule" \
        -o "$tmp_dir/libOtpXtract.a" \
        "$src_dir"/*.swift
      ;;
    iphonesimulator)
      sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
      xcrun --sdk iphonesimulator swiftc -swift-version 6 -O -whole-module-optimization -parse-as-library \
        -sdk "$sdk" -target arm64-apple-ios26.0-simulator \
        -module-name OtpXtract -emit-module -emit-library -static \
        -module-cache-path "$tmp_dir/cache" \
        -emit-module-path "$tmp_dir/OtpXtract.swiftmodule" \
        -o "$tmp_dir/libOtpXtract.a" \
        "$src_dir"/*.swift
      ;;
    *)
      echo "Unsupported platform: $platform (expected macos or iphonesimulator)" >&2
      exit 2
      ;;
  esac
  mkdir -p "$out_dir"
  cp "$tmp_dir/OtpXtract.swiftmodule" "$tmp_dir/OtpXtract.swiftdoc" "$tmp_dir/libOtpXtract.a" "$out_dir/" 2>/dev/null || true
  cp "$tmp_dir/OtpXtract.swiftmodule" "$tmp_dir/libOtpXtract.a" "$out_dir/"
fi

echo "$out_dir"
