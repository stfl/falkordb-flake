#!/usr/bin/env bash
# Update falkordb-browser to its newest release: version, source and npm
# dependency hashes.
#
# Run from the root of the flake or nixpkgs checkout that holds the package.
set -euo pipefail

for tool in curl jq nix nix-update sed grep; do
  if ! command -v "$tool" >/dev/null; then
    echo "$tool not on PATH -- run inside an environment that provides it" >&2
    exit 1
  fi
done

attr=falkordb-browser

if [[ -f flake.nix ]]; then
  nix_update=(nix-update --flake)
  current=$(nix eval --raw ".#$attr.version")
else
  nix_update=(nix-update)
  current=$(nix-instantiate --eval --raw -A "$attr.version")
fi

# Upstream's tags include malformed ones such as `v.2.9.1`; only vX.Y.Z counts.
latest=$(
  curl -fsSL "https://api.github.com/repos/FalkorDB/falkordb-browser/releases?per_page=50" |
    jq -r '.[] | select(.draft | not) | select(.prerelease | not) | .tag_name' |
    grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' |
    sed 's/^v//' |
    sort -V |
    tail -n1
)

if [[ -z $latest ]]; then
  echo "no release found" >&2
  exit 1
fi

if [[ $latest == "$current" ]]; then
  echo "$attr is up to date at $current"
  exit 0
fi

echo "$attr: $current -> $latest"
"${nix_update[@]}" "$attr" --version "$latest"
