#!/bin/zsh
# Build a separate local Flower.app without installing it.
set -e
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-/private/tmp/flower-compiler-cache}"
export SWIFT_MODULECACHE_PATH="${SWIFT_MODULECACHE_PATH:-/private/tmp/flower-compiler-cache}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-/private/tmp/flower-compiler-cache}"
mkdir -p "$CLANG_MODULE_CACHE_PATH"
exec ./build.sh --flower-local
