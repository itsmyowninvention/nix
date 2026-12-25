{pkgs, ...}: {
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    dockerSocket.enable = true;
  };

  # docker 是 podman 的兼容 shim，podman compose 从 PATH 上的 docker-compose 找 provider
  environment.systemPackages = [pkgs.docker-compose];
}
