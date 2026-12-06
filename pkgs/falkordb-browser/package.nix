{
  lib,
  stdenv,
  buildNpmPackage,
  fetchFromGitHub,
  autoPatchelfHook,
  makeWrapper,
  nodejs_24,
}:

buildNpmPackage (finalAttrs: {
  pname = "falkordb-browser";
  version = "2.9.2";

  src = fetchFromGitHub {
    owner = "FalkorDB";
    repo = "falkordb-browser";
    tag = "v${finalAttrs.version}";
    hash = "sha256-whfZ/tr0DDd3orVxg+JTY1C2H8ztBIn/Ux7Nn6H6ubg=";
  };

  npmDepsHash = "sha256-DipF2n8nHxJKOf5EfUWCt83v6ud1DmepGGSGPgFIVJM=";

  # The lockfile records react-syntax-highlighter's own refractor range, not
  # the ^4.9.0 that package.json's overrides force. Offline, npm then looks for
  # a refractor 3.x that the lockfile never fetched.
  postPatch = ''
    substituteInPlace package-lock.json \
      --replace-fail '"refractor": "^3.6.0"' '"refractor": "^4.9.0"'
  '';

  nodejs = nodejs_24;

  npmFlags = [ "--legacy-peer-deps" ];

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [ stdenv.cc.cc.lib ];

  env = {
    NEXT_TELEMETRY_DISABLED = "1";
    SCARF_ANALYTICS = "false";
  };

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/falkordb-browser
    cp -r .next/standalone/. $out/share/falkordb-browser/
    cp -r public $out/share/falkordb-browser/public
    cp -r .next/static $out/share/falkordb-browser/.next/static

    makeWrapper ${lib.getExe finalAttrs.nodejs} $out/bin/falkordb-browser \
      --add-flags $out/share/falkordb-browser/server.js \
      --set NODE_ENV production \
      --set NEXT_TELEMETRY_DISABLED 1

    runHook postInstall
  '';

  # Prebuilt native addons ship for several libcs and platforms; only the glibc
  # build for this host can load, and the others would fail autoPatchelf.
  postInstall =
    let
      arch = if stdenv.hostPlatform.isx86_64 then "x64" else "arm64";
    in
    ''
      rm -rf $out/share/falkordb-browser/node_modules/@img/*-linuxmusl-*
      find $out/share/falkordb-browser/node_modules/@falkordb/text-to-cypher \
        -name 'text-to-cypher.*.node' ! -name 'text-to-cypher.linux-${arch}-gnu.node' -delete
    '';

  passthru.updateScript = ./update.sh;

  meta = {
    description = "Web interface for querying and visualising FalkorDB graphs";
    homepage = "https://github.com/FalkorDB/falkordb-browser";
    changelog = "https://github.com/FalkorDB/falkordb-browser/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.sspl;
    maintainers = with lib.maintainers; [ stfl ];
    mainProgram = "falkordb-browser";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
