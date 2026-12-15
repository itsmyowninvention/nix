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
# 提供编好的 vodka.exe + shader + 脚本 + Tauri 启动器, 校验 SHA256 即可。
#
# 三个入口:
#   vodka          Tauri 图形启动器 (Play / Mods / Runtimes / PC Setup / Settings)
#   vodka-run      透传它的 linux/run.sh (命令行启动; 排错时看完整输出)
#   vodka-setup    透传它的 linux/setup.sh (--check 做预检; 不带参数则准备 prefix + 编译器)
#
# Tauri 启动器 (vodka-launcher): 上游是按 Ubuntu/Arch 的 /usr/lib 布局链接 GTK3/WebKit2GTK
# 的 ELF。这里用 autoPatchelfHook 把 RPATH 指到 nixpkgs 的库, wrapGAppsHook3 设好 WebKit
# 运行时需要的 GSETTINGS / XDG_DATA_DIRS 等。它以内嵌的方式带前端资源, 不需要外部 dist/。
# 它以自身所在目录为根找 vodka.exe / shader-replace / linux/*.sh, 所以和它们一起放进
# share/vodka/, 启动时同样先同步到可写目录再执行。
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
  autoPatchelfHook,
  wrapGAppsHook3,
  # Tauri 启动器的动态链接库 (autoPatchelfHook 的搜索路径)
  gtk3,
  webkitgtk_4_1,
  libsoup_3,
  glib,
  cairo,
  gdk-pixbuf,
  dbus,
  pango,
  atk,
  harfbuzz,
  glib-networking,
  # 上游 linux/*.sh 和启动器的运行时依赖
  bash,
  coreutils,
  curl,
  cabextract,
  umu-launcher,
  winetricks, # setup.sh 用它往 Proton prefix 装 d3dcompiler_47.dll
  systemd, # 启动器用 systemd-inhibit 在游戏时阻止 KDE 熄屏/休眠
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

  # 上游 linux/*.sh 通过 `type -P` 查找的工具; 启动器也通过 PATH 找 umu-run / systemd-inhibit
  runtimePath = lib.makeBinPath [
    bash
    coreutils # realpath sha256sum od dd mktemp
    curl
    cabextract
    umu-launcher # 提供 umu-run
    winetricks
    systemd
  ];

  # proton-ge-bin 的 out 输出只是占位文件（"should not be installed into environments"），
  # 真正的 Proton 在 steamcompattool 输出里。与 Steam 的 extraCompatPackages 用同一份。
  protonDir = proton-ge-bin.steamcompattool;

  # 同步到可写目录时保留的用户状态: 键位设置、setup 装好的 shader 编译器、mods、便携存档。
  # 其余一切以 store 里的包为准。转成 find 的 `! -name` 条件 (不用 -regex: GNU find 默认
  # 的 Emacs 正则里 (a|b) 是字面量不是分组, 踩过一次)。
  userKept = ["bindings.ini" "d3dcompiler_47.dll" "mods" "data" "vodka-portable.txt" ".nix-out"];
  userKeptFindArgs = lib.concatMapStringsSep " " (n: "! -name ${lib.escapeShellArg n}") userKept;

  # 所有入口共用的前置：把 store 里的文件同步到可写目录，并设好 runner。
  # 上游 vodka_repo_root() 以脚本自身位置定位 vodka.exe, 启动器也以自身所在目录为根,
  # 所以都必须从可写副本里启动。
  #
  # 同步规则 (store 里有的以 store 为准, 用户状态保留):
  #   1. 包变了 (副本里的 .nix-out 标记不等于当前 store 路径, 包括没有标记的旧副本):
  #      删掉副本里除用户状态外的一切, 避免上一个包的文件残留。这不是假想: 从官方版
  #      换到这个 fork 时, 旧的 Tk 启动器 launcher.py 和官方的 run.sh 留在副本里并被执行,
  #      报 "Install Python Tk"。版本号相同但重新打包 (改了 patchelf 等) 时 store 路径也会变,
  #      所以用 store 路径而不是版本号做标记。
  #   2. cp -a 覆盖同步 (不是 cp -n: -n 永不覆盖, 旧文件会一直留着)。
  #      --no-preserve=ownership 让用户成为副本所有者 (store 里是 root:root)。
  #   3. chmod 去掉 store 的只读位, 否则上游脚本无法往旁边写文件。
  # @out@ 在 installPhase 由 substitute 填成 store 路径。
  # 它的 vodka_load_dirs() 让环境里已有的 PROTONPATH / LARP_* 优先于 ~/.config/vodka/linux.env,
  # 所以这里设的默认值会被尊重 (用户显式传的 PROTONPATH 仍然优先于默认值)。
  syncApp = ''
    export PATH="${runtimePath}:$PATH"
    VODKA_HOME="''${VODKA_HOME:-$HOME/.local/share/vodka}"
    app="$VODKA_HOME/app"
    src="@out@/share/vodka"
    mkdir -p "$app"
    if [ "$(cat "$app/.nix-out" 2>/dev/null)" != "@out@" ]; then
      (cd "$app" && find . -mindepth 1 -maxdepth 1 ${userKeptFindArgs} -exec rm -rf {} +)
    fi
    cp -a --no-preserve=ownership "$src/." "$app/"
    chmod -R u+rwX "$app"
    echo -n "@out@" > "$app/.nix-out"
    export PROTONPATH="''${PROTONPATH:-${protonDir}}"
  '';

  # 图形启动器入口: 同步后从副本目录执行 (cwd 也是副本目录, 它按相对路径找 shader-replace)
  launcherScript = pkgs.writeText "vodka" ''
    #!${bash}/bin/bash
    set -euo pipefail
    ${syncApp}
    cd "$app"
    exec "$app/vodka-launcher" "$@"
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

  desktopItem = pkgs.makeDesktopItem {
    name = pname;
    exec = pname;
    icon = pname;
    comment = "GTA VI Launcher (VODKA Linux/AMD): Xbox Series compatibility layer on AMD Radeon / Mesa RADV";
    desktopName = "GTA VI - Vodka - Linux";
    terminal = false;
    categories = ["Game"];
    keywords = ["GTA" "VI" "GTA6" "VODKA" "xbox" "Proton" "FSR" "AMD"];
    startupWMClass = "vodka-launcher";
  };
in
  stdenv.mkDerivation {
    inherit pname version src;

    nativeBuildInputs = [
      autoPatchelfHook
      wrapGAppsHook3
      pkgs.copyDesktopItems
    ];
    buildInputs = [
      gtk3
      webkitgtk_4_1
      libsoup_3
      glib
      cairo
      gdk-pixbuf
      dbus
      pango
      atk
      harfbuzz
      glib-networking
    ];
    desktopItems = [desktopItem];

    dontBuild = true;
    dontConfigure = true;

    # autoPatchelfHook 作用于整个 $out (启动器的 RPATH 在 fixupPhase 被指向 store 里的库)。
    # 但 wrapGAppsHook3 只扫 $out/bin 和 $out/libexec, 而启动器必须和 vodka.exe /
    # shader-replace 放在同一目录 (它以自身所在目录为根), 所以在 postFixup 用它提供的
    # wrapGApp 手动包装: 它带上 gappsWrapperArgs 里的 XDG_DATA_DIRS (GSettings schemas) /
    # GIO_EXTRA_MODULES / GDK_PIXBUF_MODULE_FILE 等, WebKit 运行时需要这些。
    postFixup = ''
      wrapGApp "$out/share/vodka/vodka-launcher" --argv0 vodka-launcher
    '';

    installPhase = ''
      runHook preInstall

      install -dm755 $out/share/vodka $out/bin
      # unpackPhase 已把 source root 设为 tarball 顶层的 vodka-v<ver>-linux-amd/
      cp -r ./. $out/share/vodka/
      chmod -R u+rw $out/share/vodka
      # 上游的 install.sh / build.sh / package.sh 是给源码 checkout 用的, 预编译包里不需要
      rm -f $out/share/vodka/linux/{build,install,package}.sh
      install -Dm644 icon.png $out/share/icons/hicolor/256x256/apps/vodka.png

      install -Dm755 ${launcherScript} $out/bin/vodka
      install -Dm755 ${builtins.elemAt terminalScripts 0} $out/bin/vodka-run
      install -Dm755 ${builtins.elemAt terminalScripts 1} $out/bin/vodka-setup
      # 填入本包在 store 里的路径（见 syncApp）
      substituteInPlace $out/bin/vodka $out/bin/vodka-run $out/bin/vodka-setup --subst-var out

      runHook postInstall
    '';

    meta = {
      description = "Xbox Series compatibility layer for GTA VI, Linux + AMD Radeon edition (Mhyster fork of skuza's VODKA; run via umu + Proton)";
      homepage = "https://github.com/Mhyster/vodka-linux-amd";
      license = lib.licenses.gpl3Plus;
      platforms = ["x86_64-linux"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "vodka";
    };
  }
