# VODKA — skuza 的 Xbox Series 兼容层（larp 的高性能 fork），用于在 PC 上运行
# 自己持有的 Xbox Series 版 GTA VI。运行时是 Windows x64 D3D12 程序，Linux 支持是
# 实验性的：通过 umu-launcher + Proton 运行，D3D12 由 vkd3d-proton 翻译。
#
# 这里打包的是 Mhyster/vodka-linux-amd（Linux + AMD Radeon 版）的预编译 release, 而不是
# 官方 skuza-oss/vodka: 官方明确把 Radeon 标为 "experimental", NVIDIA 才是测试基准;
# 这个 fork 同步官方代码, 并加上 RDNA 2/3/4 + Mesa RADV 的适配 (111 个 shader 改动, 多数
# 来自 VGLALALA/vodka-rdna; 自动锁定独显 / 选预设 / VRAM 余量保护 / KDE 防休眠等)。
# 本机是 RX 7900 XT (RDNA 3), 属于它宣称支持的范围。
#
# 为什么用预编译包而不从源码编: 官方 v0.7.4/v0.7.5 没附 Linux 包, 从源码交叉编译要
# cargo-xwin + Windows SDK, 在 Nix 沙箱里要额外固定 600 MB 的微软 SDK; 这个 fork 直接
# 提供编好的 vodka.exe + shader + 脚本, 校验 SHA256 即可。
#
# 不含它的 Tauri 图形启动器 (vodka-launcher): 那是按 Ubuntu/Arch 的 /usr/lib 布局链接
# WebKit2GTK/GTK3 的 ELF, NixOS 上跑不起来; 下面的 vodka-run / vodka-setup 透传它的
# run.sh / setup.sh, 功能完整。
#
# 为什么运行时要复制到可写目录（见下方 wrapper）：它的 setup.sh 会用 winetricks 往 Proton
# prefix 装 d3dcompiler_47.dll, run.sh 以脚本自身位置定位 vodka.exe; Nix store 只读。
#
# 更新版本：从 https://github.com/Mhyster/vodka-linux-amd/releases 取
# vodka-v<ver>-linux-amd.tar.gz 的 SHA256SUMS 摘要（sha256 十六进制），用
# `nix hash to-sri --type sha256 <hex>` 转换后替换下面 version/hash 两行, 并把 src.url
# 里的 tag 改成 release 的 tag 名（它的 tag 形如 v0.7.1-linux-amd.1, 与 version 不同）。
{
  lib,
  stdenv,
  pkgs,
  fetchurl,
  # 上游 linux/*.sh 的运行时依赖
  bash,
  coreutils,
  curl,
  cabextract,
  umu-launcher,
  winetricks, # setup.sh 用它往 Proton prefix 装 d3dcompiler_47.dll
  # Proton 目录（含可执行 proton）。它的 vodka_find_proton 优先用 PROTONPATH, 其次扫
  # Steam 目录; NixOS 上由这里显式指定, 用户可用 PROTONPATH 覆盖（例如用已装的
  # protonup-qt 下载更新的 GE-Proton: 上游要求 11-16+）。
  proton-ge-bin ? pkgs.proton-ge-bin,
}: let
  pname = "vodka";
  version = "0.7.1";
  # release tag 与 version 不同 (它带 -linux-amd.<build> 后缀)
  tag = "v0.7.1-linux-amd.1";

  src = fetchurl {
    url = "https://github.com/Mhyster/vodka-linux-amd/releases/download/${tag}/vodka-v${version}-linux-amd.tar.gz";
    hash = "sha256-kivVAoRK8f/SywopjSAj0Z0rFWy7ZxHO/qOQkY7odY0=";
  };

  # 上游 linux/*.sh 通过 `type -P` 查找的工具
  runtimePath = lib.makeBinPath [
    bash
    coreutils # realpath sha256sum od dd mktemp
    curl
    cabextract
    umu-launcher # 提供 umu-run
    winetricks
  ];

  # proton-ge-bin 的 out 输出只是占位文件（"should not be installed into environments"），
  # 真正的 Proton 在 steamcompattool 输出里。与 Steam 的 extraCompatPackages 用同一份。
  protonDir = proton-ge-bin.steamcompattool;

  # 所有入口共用的前置：把 store 里的文件增量同步到可写目录，并设好 runner。
  # 上游 vodka_repo_root() 以脚本自身位置定位 vodka.exe，所以必须调用可写副本里的脚本。
  # cp -n 不覆盖用户已有文件；--no-preserve=ownership 让用户成为副本所有者（store 里是
  # root:root）；chmod 去掉 store 的只读位，否则上游脚本无法往旁边写文件。@out@ 在
  # installPhase 由 substitute 填成 store 路径。
  # 它的 vodka_load_dirs() 让环境里已有的 PROTONPATH / LARP_* 优先于 ~/.config/vodka/linux.env,
  # 所以这里设的默认值会被尊重 (用户显式传的 PROTONPATH 仍然优先于默认值)。
  syncApp = ''
    export PATH="${runtimePath}:$PATH"
    VODKA_HOME="''${VODKA_HOME:-$HOME/.local/share/vodka}"
    app="$VODKA_HOME/app"
    mkdir -p "$app"
    cp -an --no-preserve=ownership "@out@/share/vodka/." "$app/"
    chmod -R u+rwX "$app"
    export PROTONPATH="''${PROTONPATH:-${protonDir}}"
  '';

  # 终端入口：透传上游 run.sh / setup.sh
  #   vodka-run [--print-env|--dry-run|--prepare-shaders] <游戏目录或 exe> [-- 传给 vodka.exe 的参数]
  #   vodka-setup [--check]
  terminalScripts = map (script:
    pkgs.writeText "vodka-${script}" ''
      #!${bash}/bin/bash
      set -euo pipefail
      ${syncApp}
      exec "${bash}/bin/bash" "$app/linux/${script}.sh" "$@"
    '')
  ["run" "setup"];
in
  stdenv.mkDerivation {
    inherit pname version src;

    dontBuild = true;
    dontConfigure = true;

    installPhase = ''
      runHook preInstall

      install -dm755 $out/share/vodka $out/bin
      # unpackPhase 已把 source root 设为 tarball 顶层的 vodka-v<ver>-linux-amd/
      cp -r ./. $out/share/vodka/
      chmod -R u+rw $out/share/vodka
      # 上游的 install.sh / build.sh / package.sh 是给源码 checkout 用的, 预编译包里不需要
      rm -f $out/share/vodka/linux/{build,install,package}.sh

      install -Dm755 ${builtins.elemAt terminalScripts 0} $out/bin/vodka-run
      install -Dm755 ${builtins.elemAt terminalScripts 1} $out/bin/vodka-setup
      # 填入本包在 store 里的路径（见 syncApp）
      substituteInPlace $out/bin/vodka-run $out/bin/vodka-setup --subst-var out

      runHook postInstall
    '';

    meta = {
      description = "Xbox Series compatibility layer for GTA VI, Linux + AMD Radeon edition (Mhyster fork of skuza's VODKA; run via umu + Proton)";
      homepage = "https://github.com/Mhyster/vodka-linux-amd";
      license = lib.licenses.gpl3Plus;
      platforms = ["x86_64-linux"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "vodka-run";
    };
  }
