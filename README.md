# Nix Configuration

基于 Nix Flake 的声明式系统配置，管理两台 NixOS (x86_64-linux) 机器。

## 概览

- **NixOS 26.05**：KDE Plasma 6 桌面环境，Hyprland 窗口管理器，PipeWire 音频，fcitx5 输入法
- 使用 **Lix** 替代标准 Nix
- 通过 **sops-nix + age** 管理密钥
- 通过 **home-manager** + **plasma-manager** 统一管理用户与桌面配置
- **lanzaboote** 安全启动 + TPM2 LUKS 解密
- **nixpkgs-unstable overlay**：按需引入 unstable 软件包（Cursor、Zed 等）
- 游戏与串流：Steam、Sunshine、WiVRn + Monado（OpenXR/VR）
- 网络：NetworkManager

## 前置条件

- 启用 flake 的 Nix（或 Lix）

```nix
# ~/.config/nix/nix.conf 或 /etc/nix/nix.conf
experimental-features = nix-command flakes
```

## 机器

| Flake target | 主机名 | 主板 / 硬件 | 网卡 | GPU | 特殊内核模块 |
|-------------|--------|-------------|------|-----|-------------|
| `.#hades` | `hades` | — | — | AMD RDNA3 | — |

机器使用 Btrfs 子卷 + LUKS + TPM2 自动解密，Zen 内核，ROCm 支持。

## 快速开始

本项目仅维护 `hades` 一台机器，构建与切换固定使用 `.#hades`：

```bash
# 构建检查
nixos-rebuild build --flake .#hades

# 应用配置
sudo nixos-rebuild switch --flake .#hades
```

> Nix 只在 git 追踪的文件上操作，修改 `.nix` 文件后需先 `git add` 再构建。

## 项目结构

```text
.
├── flake.nix                    # Flake 入口，定义系统配置和输入源
├── flake.lock
├── .sops.yaml                   # SOPS 加密配置
├── default.nix                  # 系统配置入口 (KDE Plasma 6 + SDDM + PipeWire + fcitx5)
├── sops.nix                     # 密钥管理 (API keys)
├── sshd.nix                     # SSH 服务
├── zram.nix                     # ZRAM 内存压缩 (zstd)
├── firewall.nix                 # 防火墙端口 (Openlist, New API)
├── overlays/                    # nixpkgs overlay
│   ├── default.nix              # 挂载 unstable overlay
│   └── unstable.nix             # 从 nixpkgs-unstable 引入选定软件包
├── hardware/                    # 机器硬件配置
│   └── hades.nix                # Hades (LUKS+TPM2, Zen, ROCm, lanzaboote)
├── packages/                    # 系统级软件包与服务
│   ├── default.nix              # 桌面应用 + Steam + Sunshine + 开发工具
│   ├── flatpak.nix              # Flatpak 支持
│   ├── podman.nix               # Podman 容器
│   ├── hyprland.nix             # Hyprland 窗口管理器
│   ├── ccache.nix               # C/C++ 编译缓存
│   ├── coolercontrol.nix        # 硬件温控 (liquidctl)
│   ├── wivrn.nix                # WiVRn + Monado VR 串流
│   ├── nix-ld.nix               # nix-ld 动态链接支持
│   ├── incus.nix                # Incus 容器/虚拟机
│   ├── waydroid.nix             # Waydroid Android 容器
│   ├── waydroid-script.nix      # Waydroid 辅助脚本
│   ├── codegraph.nix            # Codegraph 工具
│   ├── oh-my-pi.nix             # Oh My Pi 自定义包
│   ├── claude-desktop.nix       # Claude Desktop 封装
│   └── nipaplay/                # NipaPlay 源码构建封装
├── home/                        # home-manager 配置
│   ├── default.nix              # 入口（挂载 home-manager）
│   ├── zhaochanglong.nix        # 用户入口（导入各模块）
│   ├── git.nix                  # Git 配置 (SSH 签名 via 1Password)
│   ├── ssh.nix                  # SSH 配置
│   ├── zsh.nix                  # Zsh 配置
│   ├── tmux/                    # Tmux 配置
│   ├── direnv.nix               # Direnv 配置
│   ├── helix.nix                # Helix 编辑器
│   ├── nixvim/                  # Neovim (nixvim) 配置
│   ├── uv.nix                   # Python uv 工具
│   ├── codex.nix                # Codex CLI
│   ├── kitty.nix                # Kitty 终端
│   ├── zed.nix                  # Zed 编辑器
│   ├── 1password.nix            # 1Password 自动启动
│   ├── appimage.nix             # AppImage 集成
│   ├── mcp.nix                  # MCP 服务器 (playwright, sequential-thinking, exa)
│   ├── mpd.nix                  # MPD 音乐服务器
│   ├── podman/                  # Openlist 和 SillyTavern + Cloudflare Tunnel
│   └── config/                  # 桌面环境配置
│       ├── hypr/                # Hyprland 窗口管理器
│       ├── rofi/                # Rofi 启动器
│       └── waybar/              # Waybar 状态栏
└── secrets/                     # SOPS 加密密钥文件
    └── api_keys.yaml            # API 密钥 (DeepSeek, Exa)
```

## 密钥管理

使用 sops-nix + age 加密密钥文件。

```bash
# 编辑或创建密钥
sops secrets/<name>.yaml

# 保存时自动加密，系统激活时解密到 /run/secrets/
```

管理的密钥：

- `exa_api_key` / `deepseek_api_key` — API 密钥（导出为环境变量）

Secure Boot 证书通过 lanzaboote 的 `pkiBundle = "/etc/secureboot"` 引用，需在目标机器上预先部署。

## SillyTavern + Cloudflare Tunnel

1. 先在 Cloudflare Zero Trust → Access → Applications 新建 Self-hosted 应用。填完整域名（如 `st.example.com`），路径留空。仅保留一条 `Allow → Include → Emails → 你的完整邮箱`，不要添加 Bypass 或 Everyone。可用 One-time PIN 登录，建议为邮箱开启两步验证。
2. 新建专用的 Cloudflared Tunnel，暂不发布路由。复制 Docker 安装命令中 `--token` 后的值，不要执行安装命令，也不要把令牌发给别人。
3. 在仓库根目录运行下面的命令。仅在隐藏输入提示中粘贴令牌，成功后再执行下一段。

```bash
(
  token=$(systemd-ask-password 'Cloudflare Tunnel Token:') &&
  test -n "$token" &&
  printf 'cloudflared_tunnel_token: "%s"\n' "$token" |
    sops encrypt --filename-override secrets/cloudflared.yaml --output secrets/cloudflared.yaml
)
```

4. 备份 `~/.config/sillytavern/` 并停止旧实例。`home/podman/sillytavern.nix` 仅在加密令牌文件纳入 flake 后启用两个容器。应用整套 `hades` 配置后，Home Manager 通过用户级 systemd 管理它们。不要再启动映射了 8000 的旧实例。

```bash
git add home/podman/sillytavern.nix secrets/cloudflared.yaml &&
sudo nixos-rebuild switch --flake .#hades &&
systemctl --user start podman-cloudflared.service &&
systemctl --user status podman-sillytavern.service podman-cloudflared.service
```

5. Tunnel 显示 Healthy 后，添加与 Access 完全相同的域名，类型 HTTP，目标 `127.0.0.1:8000`。开启 Protect with Access，选择上述应用。两个容器共享网络，宿主机无需开放端口。
6. 无痕访问首页和 `/api/` 应先进入 Access 或被拒绝；其他邮箱不能进入。本人通过后还需输入原酒馆的 Basic Auth 账号密码（如已启用）。用 `ss -lnt 'sport = :8000'` 确认宿主机没有监听。

查看日志：`journalctl --user -u podman-sillytavern -u podman-cloudflared -n 50`。停止两个容器：`systemctl --user stop podman-sillytavern`。轮换令牌后重新加密、应用系统配置，再用 `systemctl --user restart podman-cloudflared` 重新挂载令牌文件。

## Flake 输入

| 输入 | 用途 |
|------|------|
| `nixpkgs` | 软件包仓库 (nixos-26.05) |
| `nixpkgs-unstable` | 选定软件包的 unstable 来源（经 overlay 引入） |
| `home-manager` | 用户环境管理 (release-26.05) |
| `lanzaboote` | NixOS 安全启动 (v1.1.0) |
| `sops-nix` | 密钥管理 |
| `nix-flatpak` | Flatpak 支持 (v0.7.0) |
| `plasma-manager` | KDE Plasma 配置管理 |
| `nixvim` | Neovim 声明式配置 (nixos-26.05) |
| `opencode` | OpenCode (官方 flake 源码构建，pin v2.0.27) |

## 开发

### 修改流程

1. 编辑配置文件
2. `git add` 暂存更改（Nix 只识别 git 追踪的文件）
3. `nixos-rebuild build --flake .#hades` 构建检查
4. `sudo nixos-rebuild switch --flake .#hades` 应用更改
5. `git commit` 提交

### 新增软件惯例

- **系统级 GUI 应用 / CLI 工具** → `packages/default.nix` 的 `environment.systemPackages`
- **用户级 home-manager 配置** → `home/` 下新建 `.nix` 文件，在 `home/zhaochanglong.nix` 的 `imports` 中引用
- **自定义包** → `packages/` 下新建 `.nix` 文件，在 `packages/default.nix` 中用 `callPackage` 引用
- **系统服务** → 新建 `.nix` 模块文件，在 `default.nix` 的 `imports` 中引用
- **密钥** → `secrets/` 下新建/编辑 `.yaml`，在 `sops.nix` 中声明

### 更新依赖

```bash
nix flake update              # 更新所有输入
nix flake update nixpkgs      # 仅更新 nixpkgs
nix flake lock --update-input nixpkgs
```

### 格式化

```bash
nix fmt  # 使用 Alejandra 格式化所有 .nix 文件
```

### CI

`.github/workflows/ci.yml` 会在所有分支的 push 与 pull request 事件中构建 `.#hades` 对应的 NixOS 系统闭包，用于验证 flake 配置可成功构建。
