# Pure overlay: lift selected packages from nixpkgs-unstable onto pkgs.
inputs: final: prev: let
  unstable = import inputs.nixpkgs-unstable {
    system = prev.stdenv.hostPlatform.system;
    config = {
      allowUnfree = true;
      # enable on demand if an unstable package turns out to need it
      # allowUnfreePredicate = ...;
    };
  };
in {
  # only inherit packages missing from 26.05, or whose stable version is too outdated and must come from unstable
  inherit
    (unstable)
    chatgpt # official ChatGPT desktop app (Codex GUI); absent from 26.05, see packages/default.nix
    code-cursor
    codex # Codex CLI; stable 26.05 has 0.146.0, too outdated
    cursor-cli
    qbittorrent-enhanced
    qq
    podman-desktop
    zed-editor
    wivrn
    steam
    proton-ge-bin
    monado
    lutris
    ;
}
