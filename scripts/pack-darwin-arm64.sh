#!/usr/bin/env bash
# Copyright The Dagu Authors
# SPDX-License-Identifier: GPL-3.0-or-later
# Local CLI and embedded UI build. No upload, signing service or VM helpers.
set -euo pipefail
cd "$(dirname "$0")/.."

tag=${1:-}
if [[ ! "$tag" =~ ^fork-([0-9]+\.[0-9]+\.[0-9]+)-([0-9]+)$ ]]; then
  echo "usage: $0 fork-X.Y.Z-N" >&2
  exit 1
fi
version="${BASH_REMATCH[1]}-fork.${BASH_REMATCH[2]}"
[[ "$(uname -sm)" == "Darwin arm64" ]] || { echo "Use an Apple Silicon Mac" >&2; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Build from a clean checkout" >&2; exit 1; }
[[ "$(git rev-parse "$tag^{commit}")" == "$(git rev-parse HEAD)" ]] || exit 1

out="$PWD/.local/release/$tag"
mkdir -p "$out"
(cd ui && pnpm install --frozen-lockfile && pnpm build)
make cp-assets
sh scripts/notices/generate.sh ui ui "$out/ui-notices"
go test -count=1 -v ./internal/runtime/builtin/harness -run '^TestACPSession$'
CGO_ENABLED=0 GOOS=darwin GOARCH=arm64 go build -trimpath \
  -ldflags="-s -w -X main.version=$version" -o "$out/dagu" ./cmd
go version -m "$out/dagu" | grep -F "vcs.revision=$(git rev-parse HEAD)"
[[ "$("$out/dagu" version)" == "$version" ]]
sh scripts/notices/generate.sh dagu "$out/dagu" "$out/ui-notices" "$out/THIRD-PARTY-NOTICES.txt"
cp LICENSE "$out/"
cd "$out"
COPYFILE_DISABLE=1 /usr/bin/tar --uid 0 --gid 0 --uname root --gname wheel \
  -czf dagu-darwin-arm64.tar.gz dagu LICENSE THIRD-PARTY-NOTICES.txt
shasum -a 256 dagu-darwin-arm64.tar.gz dagu | tee checksums.txt
echo "$out"
