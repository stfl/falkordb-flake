#!/usr/bin/env bash
# Release bump: when FalkorDB has published a new v6 release, move the nixpkgs
# input, falkordb and falkordb-browser together. Without a new FalkorDB
# release, nothing changes.
#
# Leaves the changes in the working tree; building and committing them is the
# caller's job.
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")/.."

if ! command -v git >/dev/null; then
  echo "git not on PATH" >&2
  exit 1
fi

pkgs/falkordb/update.sh

if git diff --quiet -- pkgs/falkordb; then
  echo "no new FalkorDB release; nothing to bump"
  exit 0
fi

nix flake update nixpkgs
pkgs/falkordb-browser/update.sh
