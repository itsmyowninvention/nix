# VODKA — skuza 的 Xbox Series 兼容层（larp 的高性能 fork），用于在 PC 上运行
# 自己持有的 Xbox Series 版 GTA VI。运行时是 Windows x64 D3D12 程序，Linux 支持是
# 实验性的：通过 umu-launcher + Proton（或 Wine）运行，D3D12 由 vkd3d-proton 翻译。
#
# 上游不进 nixpkgs，这里打包官方 release 的 vodka-linux-x86_64.tar.gz（v0.7.1 起提供），
# 内含 vodka.exe、编译好的替换 shader、Bash 封装脚本和一个 Python/Tk 桌面启动器。
#
# 为什么运行时要复制到可写目录（见下方 wrapper）：上游 setup.sh --install-compiler 会把
# 校验过的 d3dcompiler_47.dll 硬链接到 vodka.exe 旁边，而 Nix store 只读；preflight 也只认
# 「vodka.exe 旁边」或「Wine prefix 的 system32」这两个位置。
#
# 更新版本：从 https://github.com/skuza-oss/vodka/releases 取 vodka-linux-x86_64.tar.gz
# 的 SHA256SUMS 摘要（sha256 十六进制），用 `nix hash to-sri --type sha256 <hex>` 转换后
# 替换下面 version/hash 两行。
{
  lib,
  stdenv,
  pkgs,
  fetchurl,
  writeText,
  makeDesktopItem,
  copyDesktopItems,
  # 上游 linux/*.sh 与 launcher.py 的运行时依赖
  bash,
  coreutils,
  curl,
  cabextract,
  python3,
  umu-launcher,
  # Proton 目录（含可执行 proton）。上游 common.sh 的自动发现只找 Steam 目录下的
  # GE-Proton*，NixOS 上由这里显式指定；用户可用 PROTONPATH 覆盖（例如用已装的
  # protonup-qt 下载更新的 GE-Proton：上游推荐 11-16+，社区在 11-17 上验证过）。
  proton-ge-bin ? pkgs.proton-ge-bin,
}: let
  pname = "vodka";
  version = "0.7.1";

  src = fetchurl {
    url = "https://github.com/skuza-oss/vodka/releases/download/v${version}/vodka-linux-x86_64.tar.gz";
    hash = "sha256-wm0DTCopqBVSv4EBTwctuj9UqWXLIhfJ80o9Xd+FQdI=";
  };

  # 上游 launcher.py 需要 tkinter 才能起 GUI
  pythonWithTk = python3.withPackages (ps: [ps.tkinter]);

  # 上游 linux/common.sh / setup.sh 通过 `type -P` 查找的工具
  runtimePath = lib.makeBinPath [
    bash
    coreutils # realpath sha256sum od dd mktemp
    curl
    cabextract
    umu-launcher # 提供 umu-run
  ];

  # proton-ge-bin 的 out 输出只是占位文件（"should not be installed into environments"），
  # 真正的 Proton 在 steamcompattool 输出里。与 Steam 的 extraCompatPackages 用同一份。
  protonDir = proton-ge-bin.steamcompattool;

  # 所有入口共用的前置：把 store 里的文件增量同步到可写目录，并设好 runner。
  # 上游 layout() 以脚本自身位置定位 vodka.exe，所以必须调用可写副本里的脚本。
  # cp -n 不覆盖用户已有文件（如安装好的编译器 DLL）；--no-preserve=ownership 让用户成为
  # 副本所有者（store 里是 root:root）；chmod 去掉 store 的只读位，否则上游 setup.sh
  # 无法在 vodka.exe 旁边建临时目录/硬链接编译器 DLL。@out@ 在 installPhase 由 substitute
  # 填成 store 路径。
  syncApp = ''
    export PATH="${runtimePath}:$PATH"
    VODKA_HOME="''${VODKA_HOME:-$HOME/.local/share/vodka}"
    app="$VODKA_HOME/app"
    mkdir -p "$app"
    cp -an --no-preserve=ownership "@out@/share/vodka/." "$app/"
    chmod -R u+rwX "$app"
    export PROTONPATH="''${PROTONPATH:-${protonDir}}"
    export VODKA_RUNNER="''${VODKA_RUNNER:-proton}"
  '';

  # 桌面启动器：Tk GUI
  launcherScript = writeText "vodka" ''
    #!${bash}/bin/bash
    set -euo pipefail
    ${syncApp}
    exec "${pythonWithTk}/bin/python3" -B "$app/linux/launcher.py" "$@"
  '';

  # 终端入口：透传上游 run.sh / setup.sh（排错、无 GUI 时用）
  terminalScripts = map (script:
    writeText "vodka-${script}" ''
      #!${bash}/bin/bash
      set -euo pipefail
      ${syncApp}
      exec "${bash}/bin/bash" "$app/linux/${script}.sh" "$@"
    '')
  ["run" "setup"];

  desktopItem = makeDesktopItem {
    name = pname;
    exec = pname;
    # 发布包里不带图标（上游只有源码树里的 Tauri icon.ico），不额外抓取，用桌面环境默认图标
    comment = "Xbox Series compatibility layer for GTA VI (Linux, experimental)";
    desktopName = "VODKA";
    terminal = false;
    categories = ["Game"];
    keywords = ["GTA" "VI" "GTA6" "xbox" "emulator" "compatibility"];
  };
in
  stdenv.mkDerivation {
    inherit pname version src;

    nativeBuildInputs = [copyDesktopItems];
    desktopItems = [desktopItem];

    dontBuild = true;
    dontConfigure = true;

    installPhase = ''
      runHook preInstall

      install -dm755 $out/share/vodka $out/bin
      # unpackPhase 已把 source root 设为 tarball 顶层的 vodka/
      cp -r ./. $out/share/vodka/
      chmod -R u+rw $out/share/vodka

      install -Dm755 ${launcherScript} $out/bin/vodka
      install -Dm755 ${builtins.elemAt terminalScripts 0} $out/bin/vodka-run
      install -Dm755 ${builtins.elemAt terminalScripts 1} $out/bin/vodka-setup
      # 填入本包在 store 里的路径（见 syncApp）
      substituteInPlace $out/bin/vodka $out/bin/vodka-run $out/bin/vodka-setup --subst-var out

      runHook postInstall
    '';

    meta = {
      description = "High-performance Xbox Series compatibility layer for running GTA VI on PC (Linux, experimental)";
      homepage = "https://github.com/skuza-oss/vodka";
      license = lib.licenses.gpl3Plus;
      platforms = ["x86_64-linux"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "vodka";
    };
  }
