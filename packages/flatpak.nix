{inputs, ...}: {
  imports = [
    inputs.nix-flatpak.nixosModules.nix-flatpak
  ];
  services.flatpak = {
    enable = true;
    update.onActivation = true; # check for updates on every rebuild
    remotes = [
      {
        name = "flathub";
        location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
      }
    ];
    packages = [
      "com.usebottles.bottles"
      "com.tencent.WeChat"
      "com.qq.QQmusic" # QQ Music (community-maintained package)
      "com.geeks3d.furmark"
      "io.github.hypengw.Qcm"
      "moe.launcher.an-anime-game-launcher" # Genshin Impact (AAGL)
      "com.baidu.NetDisk"
    ];

    overrides.settings = {
      # umu-launcher (used by Bottles) installs auto-downloaded Proton builds such as
      # "GE-Proton (Latest)" into ~/.local/share/Steam/compatibilitytools.d. Bottles'
      # finish-args only grant xdg-data/umu and ~/Games/umu, so that directory lands
      # on the sandbox tmpfs and is discarded when the process exits, which makes
      # launching fail with "proton: not found" (exit code 127). Granting the path
      # explicitly makes it persistent.
      # NOTE: this directory is shared with the host Steam installation.
      "com.usebottles.bottles".Context.filesystems = ["~/.local/share/Steam"];
    };
  };
}
