{
  lib,
  llvmPackages,
  rustPlatform,
  fetchFromGitHub,
  symlinkJoin,
  applyPatches,
  boost188,
  cmake,
  git,
  openssl,
  perl,
  pkg-config,
  removeReferencesTo,
  python3,
  zlib,
  zstd,
}:

let
  # RediSearch's cmake build pulls these through FetchContent. The sandbox has
  # no network, so each pinned tag is fetched here and handed to cmake as
  # FETCHCONTENT_SOURCE_DIR_<NAME>.
  fetchContentSources = falkordbSrc: {
    CPU_FEATURES = fetchFromGitHub {
      owner = "google";
      repo = "cpu_features";
      tag = "v0.10.1";
      hash = "sha256-IBJc1sHHh4G3oTzQm1RAHHahsEECC+BDl14DHJ8M1Ys=";
    };
    EVE = fetchFromGitHub {
      owner = "jfalcou";
      repo = "eve";
      tag = "v2023.02.15";
      hash = "sha256-k7dDtLR9PoJp9SR0z4j6uNwm8JOJQiHXbr09kXtRJ7g=";
    };
    FMT = fetchFromGitHub {
      owner = "fmtlib";
      repo = "fmt";
      tag = "12.1.0";
      hash = "sha256-ZmI1Dv0ZabPlxa02OpERI47jp7zFfjpeWCy1WyuPYZ0=";
    };
    ROBINMAP = fetchFromGitHub {
      owner = "Tessil";
      repo = "robin-map";
      tag = "v1.4.0";
      hash = "sha256-Hkgxiq2i0TuqMK/bI5OMOn3LkmSE40NimDjK1FBZpsA=";
    };
    SPDLOG = fetchFromGitHub {
      owner = "gabime";
      repo = "spdlog";
      tag = "v1.15.3";
      hash = "sha256-0rOR9G2Y4Z4OBZtUHxID0s1aXN9ejodHrurlVCA0pIo=";
    };
    # A source dir override skips FetchContent's PATCH_COMMAND, so the patch
    # SVS carries for toml++ is applied here.
    TOMLPLUSPLUS = applyPatches {
      name = "tomlplusplus-patched";
      src = fetchFromGitHub {
        owner = "marzer";
        repo = "tomlplusplus";
        tag = "v3.3.0";
        hash = "sha256-INX8TOEumz4B5coSxhiV7opc3rYJuQXT2k1BJ3Aje1M=";
      };
      patches = [
        "${falkordbSrc}/deps/RediSearch/deps/VectorSimilarity/deps/ScalableVectorSearch/cmake/patches/tomlplusplus_v330.patch"
      ];
    };
  };

  redisearchCmakeFlags =
    sources:
    [
      "-DBOOST_DIR=${lib.getDev boost188}/include"
      # Build Intel SVS from the vendored source rather than downloading
      # Intel's prebuilt shared library.
      "-DSVS_SHARED_LIB=OFF"
      "-DFETCHCONTENT_FULLY_DISCONNECTED=ON"
    ]
    ++ lib.mapAttrsToList (name: dir: "-DFETCHCONTENT_SOURCE_DIR_${name}=${dir}") sources;

  inherit (llvmPackages) stdenv;

  # A static libomp, as upstream links it: graph/build.rs links
  # $LIBOMP_PREFIX/lib/libomp.a when present, so the module needs no OpenMP
  # runtime, and with it no python3 from the shared build's gdb plugin.
  libomp-static = symlinkJoin {
    name = "libomp-static-${llvmPackages.openmp.version}";
    paths =
      let
        openmp = llvmPackages.openmp.override {
          ompdSupport = false;
          devExtraCmakeFlags = [ (lib.cmakeBool "LIBOMP_ENABLE_SHARED" false) ];
        };
      in
      [
        openmp
        openmp.dev
      ];
  };

  buildRustPackage =rustPlatform.buildRustPackage.override { inherit stdenv; };
in
buildRustPackage (finalAttrs: {
  pname = "falkordb";
  version = "6.2.1";

  src = fetchFromGitHub {
    owner = "FalkorDB";
    repo = "FalkorDB";
    tag = "v${finalAttrs.version}";
    fetchSubmodules = true;
    hash = "sha256-+PKTqZ8OVfXMDkM7XcV82906II0JctEWIkpodLZ+ouc=";
  };

  cargoHash = "sha256-AHOxGC75BEFl6Y7p81ISoZbE3hhD41+neWnkNJo9RMQ=";

  # RediSearch builds its own Rust workspace with a separate Cargo.lock.
  redisearchCargoDeps = rustPlatform.fetchCargoVendor {
    inherit (finalAttrs) src;
    name = "${finalAttrs.pname}-${finalAttrs.version}-redisearch";
    cargoRoot = "deps/RediSearch/src/redisearch_rs";
    hash = "sha256-xRzGleHGw+7WsWfyv4cupQjYdpYh3tpQ7ji6LLeHBZA=";
  };

  nativeBuildInputs = [
    cmake
    git
    perl
    pkg-config
    python3
    removeReferencesTo
    llvmPackages.llvm
    rustPlatform.bindgenHook
  ];

  buildInputs = [
    openssl
    zlib
    zstd
  ];

  dontUseCmakeConfigure = true;

  postPatch = ''
    patchShebangs deps/RediSearch

    # Cargo reads this file when RediSearch's cmake runs cargo inside the
    # crate directory, so the nested workspace resolves to its own vendor dir.
    substitute ${finalAttrs.redisearchCargoDeps}/.cargo/config.toml vendor.toml \
      --subst-var-by vendor ${finalAttrs.redisearchCargoDeps}
    cat vendor.toml >> deps/RediSearch/src/redisearch_rs/.cargo/config.toml
    rm vendor.toml

    substituteInPlace native-deps/src/recipes/redisearch.rs \
      --replace-fail '-DCMAKE_POSITION_INDEPENDENT_CODE=ON' \
        '-DCMAKE_POSITION_INDEPENDENT_CODE=ON ${lib.concatStringsSep " " (redisearchCmakeFlags finalAttrs.passthru.fetchContentSources)}'
  '';

  env = {
    LIBOMP_PREFIX = "${libomp-static}";
    LLVM_OBJDUMP = "${llvmPackages.llvm}/bin/llvm-objdump";
    LLVM_OBJCOPY = "${llvmPackages.llvm}/bin/llvm-objcopy";
  };

  preBuild = ''
    export FALKORDB_DEPS_CACHE=$TMPDIR/falkordb-deps
    export HOME=$TMPDIR
  '';

  # The test suite drives a running server; the NixOS test covers that.
  doCheck = false;

  # Assert and panic messages embed build-time paths of headers and vendored
  # sources, and GraphBLAS records its compiler for runtime JIT kernels. None
  # is needed at runtime: without a compiler, GraphBLAS uses its PreJIT and
  # generic kernels, as in upstream's runtime image.
  postInstall = ''
    mv $out/lib/libfalkordb.so $out/lib/falkordb.so
    rm -f $out/lib/*.rlib
    remove-references-to \
      -t ${stdenv.cc} \
      -t ${lib.getDev boost188} \
      -t ${libomp-static} \
      -t ${finalAttrs.redisearchCargoDeps} \
      ${
        lib.concatMapStringsSep " " (dir: "-t ${dir}") (
          lib.attrValues finalAttrs.passthru.fetchContentSources
        )
      } \
      $out/lib/falkordb.so
  '';

  disallowedReferences = [
    stdenv.cc
    (lib.getDev boost188)
    libomp-static
  ];

  passthru = {
    fetchContentSources = fetchContentSources finalAttrs.src;
    updateScript = ./update.sh;
  };

  meta = {
    description = "Graph database module for Redis and Valkey, queried with OpenCypher";
    homepage = "https://www.falkordb.com";
    changelog = "https://github.com/FalkorDB/FalkorDB/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ stfl ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
