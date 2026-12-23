# 在米 9 上维护 NixOS 配置

[返回首页](../README.md) · [启动与回退](boot.md) · [构建与缓存](build.md)

## 选择样板

已安装 TTY 的设备可以复制 [minimal](../examples/minimal/) 或 [flake-parts](../examples/flake-parts/)。两份样板都从 `nixosConfigurations.cepheus-base` 扩展，继承内核、设备树、固件和 USB 网络。[内核版本](build.md#内核维护与升级)随 `nixos-cepheus` 输入固定，个人配置无需另外声明 `cepheus-linux`。目标是 `.#cepheus`。先把样板中的 `users.users.cepheus` 改成已有账号的用户声明并用 `passwd` 设置密码。样板关闭自动登录和免密 sudo。

`cepheus-base` 保留 Wi-Fi、USB 网络和 NetworkManager，不创建普通用户，也不启用 SSH、自动登录或免密 sudo。已有用户模块时可直接扩展此基础系统，省略样板中的用户声明。`cepheus` 和 `cepheus-denial` 继续提供测试账号。切换前确认个人账号可登录，保留旧启动项。

自行组合系统时可直接导入 `nixosModules.cepheus`。该硬件模块不创建测试账号，`cepheus.usbNetwork.enable` 和 `cepheus.audio.enable` 默认关闭。仓库的 TTY 和 Denial 镜像均打开 USB 调试，只有 Denial 镜像启用实验性音频配置。

> [!IMPORTANT]
> 测试机已用 CI 提供的内核和设备树启动，测试启动项仍为手工配置。使用旧镜像时先做[ESP 迁移检查](boot.md#旧版-esp-一次性迁移)。执行 `sudo nixos-rebuild build --flake .#cepheus`，确认 `/boot/efi` 已挂载，并保留可用的启动项、内核、设备树、initrd 和系统世代。写入新启动项后，用 `sudo bootctl --esp-path=/boot/efi list` 检查实际引用的文件再重启。标准 rebuild 生成的启动项尚未在这台手机上完成回归。

## Wi-Fi

TTY 和 Denial 测试配置默认启用 `cepheus.wifi.enable`。单独导入硬件模块时可添加以下配置。

```nix
{
  cepheus.wifi.enable = true;
  networking.networkmanager.enable = true;
  networking.networkmanager.wifi.powersave = false;
}
```

[无线模块](../modules/cepheus/wifi.nix)会启动手机的原厂 modem。它只读挂载本机 `modem` 分区，由 `tqftpserv` 提供固件，`rmtfs -r -P` 将 EFS 写入留在内存。镜像只带运行时链接，不包含手机的 modem 分区内容或 EFS 数据。需要保留原厂 `modem`、`modemst1`、`modemst2`、`fsc` 和 `fsg` 分区。不希望启动 modem 时设置 `cepheus.wifi.enable = false;`。

在 `networkmanager` 组的普通用户可用 `nmtui` 连接。首次测试建议选择 2.4 GHz。启动后等待 `nmcli device` 显示 `wlan0`，若一直没有接口，检查 `journalctl -b -u cepheus-wifi -u cepheus-rmtfs -u cepheus-tqftp`。测试镜像仍只允许通过 USB 访问 SSH。

## Denial Mobile

使用 [minimal](../examples/minimal/flake.nix) 时，在 `modules` 中添加 Denial。这里直接使用样板已经声明的 `nixos-cepheus` 输入。

```nix
modules = [
  ./configuration.nix
  nixos-cepheus.nixosModules.denial
  {
    programs.denial.enable = true;
    hardware.graphics.enable = true;
  }
];
```

使用 [flake-parts 样板](../examples/flake-parts/modules/cepheus.nix) 时，在 `extendModules` 的 `modules` 中保留 `self.nixosModules.node-cepheus`，再加入 `inputs.nixos-cepheus.nixosModules.denial` 和上面两个选项所在的属性集。

[设备模块](../modules/denial.nix) 选择 ARM64 对应的 Denial 包，设置 `DENIAL_SHELL_PROFILE=mobile`，不修改 Nix 缓存或信任设置。`hardware.graphics.enable` 提供图形驱动运行环境。已有登录管理器的用户可保留原配置。需要自动进入锁屏会话时，参考[镜像的 greetd 配置](../hosts/cepheus/denial.nix)，并核对登录用户名。尚未实测米 9 的 Denial 会话。

### 手机应用

Denial 的手机应用（通话、相机、时钟、文件、相册、信息、传感器和 Vector5）不通过应用商店安装，而是作为 Nix 包 [denial-mobile-apps](../packages/denial-mobile-apps.nix) 声明式安装。启用 `nixosModules.denial` 后，[设备模块](../modules/denial.nix) 会把它加入 `environment.systemPackages` 和 `systemd.packages`，桌面菜单和随附的 systemd 用户服务随之出现。

- **来源**：[官方 ARM64 仓库](https://packages.denialwm.org/phone/aarch64) 的预编译包（`.pkg.tar.zst`），版本与哈希记录在 [apps.json](../packages/denial/apps.json)。
- **打包**：解包后保留二进制不动，用 `autoPatchelfHook` 补上 Nix 的 ELF 解释器和库路径；Wayland、EGL、GBM、Vulkan 这类运行时 `dlopen` 的库通过 `runtimeDependencies` 写入 RUNPATH。
- **更新**：[更新 Denial 工作流](../.github/workflows/update-denial.yml) 每 15 分钟检查一次，有新版本时由 [ci/update-denial-apps.py](../ci/update-denial-apps.py) 从官方包数据库刷新 `apps.json`，与 shell 版本一起开 PR，CI 通过后自动合并。

本地刷新清单（需要 `zstd`）：

```sh
python3 ci/update-denial-apps.py
git diff -- packages/denial/apps.json
```

单独构建该包：`nix build .#packages.aarch64-linux.denial-mobile-apps`。应用打不开或闪退时，先在终端运行菜单里的 `Exec` 命令查看报错，常见原因是运行时库没有进 RUNPATH。

## Droidloom 桌面容器

Droidloom 由 `programs.droidloom.enable` 打开。`programs.droidloom.user` 指定 Android 容器归属的桌面用户；未设置时使用 `cepheus.username`。首次配置需要 root 写入 `/etc/droidloom` 和 `/var/lib/droidloom`，而本移植的 `/etc` 位于 tmpfs，每次启动都会丢失，所以模块在启动时以 root 运行 `droidloom-package-helper setup`，并在 `droidloomd.service` 之前完成。它不阻塞 greetd：即使 Android 容器初始化缓慢或失败，Denial 桌面仍能启动。

模块同时安装 Polkit 规则：桌面用户无需密码即可启停 `droidloomd.service`，Droidloom 自己的 `org.droidloom.setup` 请求也直接放行，不会再弹出没有屏幕键盘的密码框。

带 Google 应用的包（`gapps = true`）只在 Android 数据从未启动过时自动启用。已有数据的 `.droidloom-gapps.json` 存在时，启动脚本会把 `/usr/lib/droidloom/addons/gapps` 写回 `cell.json`；已有数据从未启用 GApps 时不会强行加入，需要先移走数据目录再重新初始化。

## 核对缓存命中

要使用项目缓存，可在个人 `nix-config` 中按[首页示例](../README.md#denial-二进制缓存)配置 `flake.nix`，或将以下设置放进设备的 NixOS 配置。两种方式任选其一。

```nix
{
  nix.settings = {
    extra-substituters = [ "https://nixos-cepheus.cachix.org" ];
    extra-trusted-public-keys = [
      "nixos-cepheus.cachix.org-1:8Z01xtGR5mKaLCgQO64CetT/YeY4fesbwwx4qYNRUIE="
    ];
  };
}
```

在已启用 Denial 的个人配置目录中，检查当前 Nix 客户端的配置和该系统实际选中的包。最后一条命令只信任本项目公钥，验证远端路径的签名，不下载包内容。

```sh
nix config show substituters
nix config show trusted-public-keys
path=$(nix eval --raw .#nixosConfigurations.cepheus.config.programs.denial.package.outPath)
nix store verify --store https://nixos-cepheus.cachix.org \
  --option trusted-public-keys 'nixos-cepheus.cachix.org-1:8Z01xtGR5mKaLCgQO64CetT/YeY4fesbwwx4qYNRUIE=' \
  --no-contents --sigs-needed 1 "$path"
```

2026-12-17 验证通过的路径为 `/nix/store/hky409kp10d2b91qcmyf0lyiw3pjn2i1-denial-0.7.3`。若路径不同，先核对 `flake.lock` 里的硬件仓库、`nix-packages` 和 nixpkgs 版本。签名验证通过只说明远端有该包，实际构建还需要取得其依赖。

## 可选的 tmpfs 根目录

仅需整目录持久化时，在已完成首次启动的 ext4 系统上设置 `cepheus.rootfs.tmpfsRoot.enable = true;`。切换根文件系统需要重启。默认上限为内存的 25%，按需分配，可用 `cepheus.rootfs.tmpfsRoot.size` 调整。

| 挂载点 | 重启后的行为 |
| --- | --- |
| `/sysroot-storage` | 原 ext4 根分区，沿用 `cepheus.rootPartition`。 |
| `/nix`、`/persist`、`/boot` | 始终绑定原目录，保留 Nix store、系统世代、SSH 主机密钥和启动数据。 |
| `/home` | 默认随重启清空（原文件仍在 `/sysroot-storage/home`）。`cepheus.rootfs.tmpfsRoot.persistHome = true;` 时整目录绑定。 |
| `/etc`、`/var/lib` | 不再自动绑定，由 preservation 等模块按路径保留。 |
| `/boot/efi` | 独立 ESP，继续持久化。 |
| `/root`、`/var/log` 等未绑定目录 | 本次启动写入的内容随重启清空。排障前先导出日志。 |

启用前检查原分区中需要绑定的目录均存在。启动后用 `findmnt -M /`、`findmnt -M /nix` 和 `findmnt -T /home` 核对挂载。回退时选择保留的 ext4 启动项。

### 按路径持久化

**单文件模板** [tmpfs-root.nix](../examples/tmpfs-root.nix) 自带固定版本的 preservation 和完整路径清单。将文件复制到已有米 9 配置中，修改顶部的 `user`，确认用户已声明。先按下方说明在原 ext4 系统创建 `/etc/cepheus-password.hash`，或沿用自己的声明式凭据并移除模板中的 `hashedPasswordFile`。导入后即启用 tmpfs，无需另外添加 flake 输入。

```nix
{
  imports = [ ./tmpfs-root.nix ];
}
```

模板保留 `/var/lib`、日志、网络配置、机器 ID、SSH 密钥和列出的用户目录。切换前在 `preservation.preserveAt` 中补齐自己的数据路径，并保留可启动的旧世代。

在原 ext4 系统上用 `passwd` 设置个人密码后，执行以下命令，将已有账号的密码哈希保存到仅 root 可读的文件。将末尾的 `cepheus` 换成上面配置的用户名。不要把哈希文件加入 Git。

```sh
sudo bash -c '
  set -euo pipefail
  test "$(findmnt -n -o FSTYPE -M /)" = ext4
  hash=$(getent shadow "$1" | cut -d: -f2)
  [[ $hash == \$* ]] || exit 1
  umask 077
  tmp=$(mktemp /etc/cepheus-password.XXXXXX)
  printf "%s\n" "$hash" > "$tmp"
  mv -T "$tmp" /etc/cepheus-password.hash
' bash cepheus
```

切换后，原 ext4 分区挂载到 `/sysroot-storage`。修改密码时请同步更新 `/sysroot-storage/etc/cepheus-password.hash`。

如果个人配置已导入 preservation 并设置好持久化清单，可将保存位置设为 `/sysroot-storage`，再关闭两个整目录绑定。两个开关相互独立。

```nix
cepheus.rootfs.tmpfsRoot = {
  enable = true;
  persistHome = false;
};
```

关闭前确认清单覆盖 `/etc/machine-id`、正在使用的 SSH 主机密钥、`/etc/NetworkManager/system-connections`、需要的 `/var/lib` 状态和个人文件。机器 ID 应在 initrd 阶段挂载。请提前声明登录凭据或配置独立的账号持久化，否则交互式修改的密码可能在重启后丢失。未列入清单的原文件仍在 `/sysroot-storage` 下，但不会自动出现在新系统中。不要同时绑定父目录和其中的文件。

### 镜像首启

默认镜像继续使用 ext4。自定义 tmpfs 镜像应配套使用同一配置生成的 ESP 和 rootfs。tmpfs 启动项由 initrd 挂载根目录和原分区，`cepheus-register` 从 `/sysroot-storage/nix-path-registration` 导入 Nix 数据库并创建初始系统世代。已完成注册的系统无需再次导入。直接首启 tmpfs 镜像和按路径持久化仍待米 9 实机验证。
