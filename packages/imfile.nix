# imFile — Motrix 的长期维护 fork，全功能下载器（HTTP/FTP/BT/磁力/ed2k），内嵌 go-aria2 引擎。
# 上游不进 nixpkgs，这里打包官方 GitHub Release 的 x64 AppImage。
# 更新版本：从 https://github.com/imfile-io/imfile-desktop/releases 取新 AppImage 的
# browser_download_url 和 digest（sha256 十六进制），用 `nix hash to-sri --type sha256 <hex>` 转换后替换下面两行。
{
  lib,
  fetchurl,
  appimageTools,
}: let
  pname = "imfile";
  version = "2.3.5";
  src = fetchurl {
    url = "https://github.com/imfile-io/imfile-desktop/releases/download/v${version}/imFile-${version}.AppImage";
    hash = "sha256-CjZk8tOSxK1TE+bC7hiZ5uJgJkLnG/ZNVyIws1BVVns=";
  };
  appimageContents = appimageTools.extractType2 {inherit pname version src;};
in
  appimageTools.wrapType2 {
    inherit pname version src;

    # Electron 自带绝大多数运行库；缺什么再往这里加
    extraPkgs = pkgs: with pkgs; [];

    extraInstallCommands = ''
      # 从 AppDir 里取 .desktop 和图标（桌面项文件名不依赖具体叫什么，用 glob 兜底）
      mkdir -p $out/share/applications $out/share/icons
      for f in ${appimageContents}/*.desktop; do
        [ -e "$f" ] || continue
        install -Dm644 "$f" $out/share/applications/${pname}.desktop
        # AppImage 里的 Exec 指向 AppRun，改成 wrapType2 生成的启动器
        sed -i 's|^Exec=.*|Exec=${pname} %U|' $out/share/applications/${pname}.desktop
      done
      if [ -d ${appimageContents}/usr/share/icons ]; then
        cp -r ${appimageContents}/usr/share/icons/. $out/share/icons/
      fi
    '';

    meta = {
      description = "Full-featured download manager (Motrix fork, long-term maintained) with a bundled go-aria2 engine";
      homepage = "https://github.com/imfile-io/imfile-desktop";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = pname;
    };
  }
