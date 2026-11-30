#!/bin/sh
# Replace the vendored libfixmath sources with upstream commit $1.
set -eu
sha=${1:?usage: $0 <commit-sha>}
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -sSfL --retry 5 --retry-all-errors \
	"https://codeload.github.com/PetteriAimonen/libfixmath/tar.gz/$sha" | tar xz -C "$tmp"
src=$(echo "$tmp"/libfixmath-*)
rm -rf "$here/libfixmath"
mkdir "$here/libfixmath"
cp "$src"/libfixmath/*.c "$src"/libfixmath/*.h "$here/libfixmath/"
cp "$src/LICENSE" "$src/AUTHORS" "$here/"
echo "now at $sha: update README.md"
