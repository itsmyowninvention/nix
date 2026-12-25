_: {
  imports = [
    ./openlist.nix
    ./sillytavern.nix
  ];

  services.podman.enable = true;
}
