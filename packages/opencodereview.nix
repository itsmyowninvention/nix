# OpenCodeReview: Alibaba's AI code review CLI (alibaba/open-code-review), command `ocr`.
# Reads git diffs and generates LLM review comments with line-level precision;
# native mode uses a user-configured LLM provider, delegation mode reuses the host agent.
# Not in nixpkgs (stable or unstable) as of 2026-12.
#
# Why a prebuilt binary instead of a source build: it is a Go binary with a large
# embedded WebUI/agent bundle, and upstream also ships very frequently
# (e.g. v1.14.5 -> v1.14.12 within Dec 2026). The binary is statically linked, so
# no autoPatchelfHook is needed; git is the only external tool it shells out to
# (upstream requires git >= 2.41 for diff generation and code search).
#
# Updating versions: tags are plain "v<version>", assets are bare binaries named
# opencodereview-<os>-<arch> (no tarball). Copy the tag from
# https://github.com/alibaba/open-code-review/releases, then edit version and the
# hashes below. Take each hash from the release's own sha256sum.txt asset, or:
#   nix-prefetch-url https://github.com/alibaba/open-code-review/releases/download/v1.14.12/opencodereview-linux-amd64
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  cacert,
  git,
  # runtime deps for common shell-outs and interactive pagers
  coreutils,
  bash,
}: let
  # release assets per host system (bare binaries, hashes are upstream sha256sum.txt)
  assets = {
    "x86_64-linux" = {
      suffix = "linux-amd64";
      hash = "sha256-Iz9DbZDyLl444Bpdxi9hUW80KFqIfeaWJT69/zR1cx8=";
    };
    "aarch64-linux" = {
      suffix = "linux-arm64";
      hash = "sha256-koWfGbGPF4IGL13X8/mWmhk8bLi555/6wW46HJhwB9w=";
    };
  };
  asset = assets.${stdenv.hostPlatform.system};
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "open-code-review";
    version = "1.14.12";

    src = fetchurl {
      url = "https://github.com/alibaba/open-code-review/releases/download/v${finalAttrs.version}/opencodereview-${asset.suffix}";
      inherit (asset) hash;
    };

    dontUnpack = true;
    dontBuild = true;
    dontConfigure = true;

    nativeBuildInputs = [makeWrapper];

    installPhase = ''
      runHook preInstall

      # upstream installs the command as `ocr` (npm package docs: "the `ocr` command
      # is available globally"); the release asset name is just opencodereview
      install -Dm755 $src $out/bin/.ocr-unwrapped
      makeWrapper "$out/bin/.ocr-unwrapped" "$out/bin/ocr" \
        --suffix PATH : ${lib.makeBinPath [git coreutils bash]} \
        --set-default SSL_CERT_FILE ${cacert}/etc/ssl/certs/ca-bundle.crt

      runHook postInstall
    '';

    meta = {
      description = "AI-powered code review CLI with deterministic pipelines plus an LLM agent and line-level comments";
      homepage = "https://open-codereview.ai";
      changelog = "https://github.com/alibaba/open-code-review/releases/tag/v${finalAttrs.version}";
      license = lib.licenses.asl20;
      mainProgram = "ocr";
      platforms = ["x86_64-linux" "aarch64-linux"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
    };
  })
