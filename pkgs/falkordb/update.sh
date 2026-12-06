#!/usr/bin/env bash
# Update falkordb to the newest v6 release: version, source and cargo hashes,
# the vendored RediSearch crates, and the FetchContent pins the new RediSearch
# checkout asks for.
#
# Run from the root of the flake or nixpkgs checkout that holds the package.
set -euo pipefail

for tool in curl jq nix nix-update sed grep; do
  if ! command -v "$tool" >/dev/null; then
    echo "$tool not on PATH -- run inside an environment that provides it" >&2
    exit 1
  fi
done

attr=falkordb
package_file=$(dirname "$(readlink -f "$0")")/package.nix

if [[ -f flake.nix ]]; then
  nix_update=(nix-update --flake)
  build() { nix build --no-link --print-out-paths ".#$1" 2>&1; }
  current=$(nix eval --raw ".#$attr.version")
else
  nix_update=(nix-update)
  build() { nix-build --no-out-link -A "$1" 2>&1; }
  current=$(nix-instantiate --eval --raw -A "$attr.version")
fi

latest=$(
  curl -fsSL "https://api.github.com/repos/FalkorDB/FalkorDB/releases?per_page=50" |
    jq -r '.[] | select(.draft | not) | select(.prerelease | not) | .tag_name' |
    grep -E '^v6\.[0-9]+\.[0-9]+$' |
    sed 's/^v//' |
    sort -V |
    tail -n1
)

if [[ -z $latest ]]; then
  echo "no v6 release found" >&2
  exit 1
fi

if [[ $latest == "$current" ]]; then
  echo "$attr is up to date at $current"
  exit 0
fi

echo "$attr: $current -> $latest"
"${nix_update[@]}" "$attr" --version "$latest"

# Prints the hash a fixed-output derivation reports when its hash is empty.
got_hash() {
  build "$1" | grep -oP 'got:\s+\K\S+' | head -n1
}

# Sets the `hash` that follows the first line matching $1 in package.nix.
set_hash_after() {
  sed -i "\\|$1|,\\|hash = |s|hash = \"[^\"]*\";|hash = \"$2\";|" "$package_file"
}

src=$(build "$attr.src" | tail -n1)
fetchcontent_dir=$src/deps/RediSearch/deps/VectorSimilarity
svs_cmake=$fetchcontent_dir/deps/ScalableVectorSearch/cmake

# key in passthru.fetchContentSources, repo name, cmake file that pins its tag.
pins=(
  "CPU_FEATURES:cpu_features:$fetchcontent_dir/cmake/cpu_features.cmake"
  "EVE:eve:$svs_cmake/eve.cmake"
  "FMT:fmt:$svs_cmake/fmt.cmake"
  "ROBINMAP:robin-map:$svs_cmake/robin-map.cmake"
  "SPDLOG:spdlog:$svs_cmake/spdlog.cmake"
  "TOMLPLUSPLUS:tomlplusplus:$svs_cmake/toml.cmake"
)

for pin in "${pins[@]}"; do
  IFS=: read -r key repo cmake_file <<<"$pin"
  wanted=$(grep -oP 'GIT_TAG\s+\K\S+' "$cmake_file" | head -n1)
  pinned=$(sed -n "/repo = \"$repo\";/,/tag = /s/.*tag = \"\([^\"]*\)\";.*/\1/p" "$package_file")
  if [[ $wanted != "$pinned" ]]; then
    echo "$repo: $pinned -> $wanted"
    sed -i "/repo = \"$repo\";/,/tag = /s|tag = \"[^\"]*\";|tag = \"$wanted\";|" "$package_file"
    set_hash_after "repo = \"$repo\";" ""
    set_hash_after "repo = \"$repo\";" "$(got_hash "$attr.fetchContentSources.$key")"
  fi
done

set_hash_after 'cargoRoot = "deps/RediSearch/src/redisearch_rs";' ""
set_hash_after 'cargoRoot = "deps/RediSearch/src/redisearch_rs";' "$(got_hash "$attr.redisearchCargoDeps")"
