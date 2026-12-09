# Sashiko: agentic code review for the Linux kernel (Linux Foundation project).
# Source is the official GitHub release tarball (x86_64-unknown-linux-gnu), built
# upstream with `dtolnay/rust-toolchain@stable` on ubuntu-latest.
# Not in nixpkgs (stable or unstable) as of 2026-12.
#
# Why a prebuilt binary instead of buildRustPackage: ~448 crates incl. aws-lc-sys,
# libsql-sys, cmake and bindgen, which makes a source build slow and large; upstream
# also ships very frequently (0.9.3 -> 0.9.8 within Nov-Dec 2026).
#
# Updating versions: the git tag has an extra dot ("v.0.9.8", not "v0.9.8"), so
# copy it from https://github.com/sashiko-dev/sashiko/releases, then edit
# version/tag/hash below. Take the hash from the release's own .sha256 asset, or:
#   nix-prefetch-url https://github.com/sashiko-dev/sashiko/releases/download/v.0.9.8/sashiko-v.0.9.8-x86_64-unknown-linux-gnu.tar.gz
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  cacert,
  ncurses, # terminfo database for the `terminfo` crate / colored output
  git,
  # runtime deps for the tools sashiko shells out to (see PATH below)
  coreutils,
  which,
  bash,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "sashiko";
  version = "0.9.8";
  # upstream tag names are "v.<version>", not "v<version>"
  tag = "v.${finalAttrs.version}";

  src = fetchurl {
    url = "https://github.com/sashiko-dev/sashiko/releases/download/${finalAttrs.tag}/sashiko-${finalAttrs.tag}-x86_64-unknown-linux-gnu.tar.gz";
    hash = "sha256-HQ9Hg2wDkxI3XGd2ixAlJQB2Vu1a+jSZfrZOeu6hn7c=";
  };

  sourceRoot = "sashiko-${finalAttrs.tag}-x86_64-unknown-linux-gnu";

  dontBuild = true;
  dontConfigure = true;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  # libgcc_s.so.1 is dlopened/needed by the prebuilt binaries; stdenv.cc.cc.lib provides it
  buildInputs = [stdenv.cc.cc.lib];

  installPhase = ''
    runHook preInstall

    install -Dm755 sashiko $out/libexec/sashiko/sashiko
    install -Dm755 sashiko-cli $out/libexec/sashiko/sashiko-cli
    install -Dm644 LICENSE $out/share/licenses/sashiko/LICENSE
    install -Dm644 README.md $out/share/doc/sashiko/README.md

    for bin in sashiko sashiko-cli; do
      makeWrapper "$out/libexec/sashiko/$bin" "$out/bin/$bin" \
        --suffix PATH : ${lib.makeBinPath [git coreutils which bash]} \
        --set-default SSL_CERT_FILE ${cacert}/etc/ssl/certs/ca-bundle.crt \
        --set-default TERMINFO_DIRS ${ncurses}/share/terminfo
    done

    runHook postInstall
  '';

  # autoPatchelfHook: no extra runtime library path is needed, stdenv.cc.cc.lib
  # is already in buildInputs and the patchelf'd RUNPATH resolves via the nix store.
  meta = {
    description = "Agentic code review for the Linux kernel and other critical open-source systems software";
    homepage = "https://sashiko.dev";
    changelog = "https://github.com/sashiko-dev/sashiko/releases/tag/${finalAttrs.tag}";
    license = lib.licenses.asl20;
    mainProgram = "sashiko";
    platforms = ["x86_64-linux"];
    sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
  };
})
