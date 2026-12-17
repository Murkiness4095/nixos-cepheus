# 在米 9 上维护 NixOS 配置

[返回首页](../README.md) · [启动与回退](boot.md) · [构建与缓存](build.md)

## 选择样板

已安装 TTY 的设备可以复制 [minimal](../examples/minimal/) 或 [flake-parts](../examples/flake-parts/)。两份样板都从 `nixosConfigurations.cepheus` 扩展，继承内核、设备树、固件和 USB 网络。[内核版本](build.md#内核维护与升级)随 `nixos-cepheus` 输入固定，个人配置无需另外声明 `cepheus-linux`。目标是 `.#cepheus`。先把 `cepheus.username` 改为已有账号并用 `passwd` 设置密码。样板关闭自动登录和免密 sudo。

自行组合系统时可直接导入 `nixosModules.cepheus`。该硬件模块不创建测试账号，`cepheus.usbNetwork.enable` 和 `cepheus.audio.enable` 默认关闭。仓库的 TTY 和 Denial 镜像均打开 USB 调试，只有 Denial 镜像启用实验性音频配置。

> [!IMPORTANT]
> 测试机已用 CI 提供的内核和设备树启动，测试启动项仍为手工配置。先执行 `sudo nixos-rebuild build --flake .#cepheus`，确认 `/boot/efi` 已挂载，并保留可用的启动项、内核、设备树、initrd 和系统世代。写入新启动项后，用 `sudo bootctl --esp-path=/boot/efi list` 检查实际引用的文件再重启。标准 rebuild 生成的启动项尚未在这台手机上完成回归。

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

使用 [minimal](../examples/minimal/flake.nix) 时，把 `outputs` 中的 `modules = [ ./configuration.nix ];` 换成下面的列表。这里直接使用样板已经声明的 `nixos-cepheus` 输入。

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

在已完成首次启动的 ext4 系统上导入 [tmpfs-root.nix](../examples/tmpfs-root.nix)，或在 NixOS 模块中设置 `cepheus.rootfs.tmpfsRoot.enable = true;`。切换根文件系统需要重启。默认上限为内存的 25%，按需分配，可用 `cepheus.rootfs.tmpfsRoot.size` 调整。

| 挂载点 | 重启后的行为 |
| --- | --- |
| `/sysroot-storage` | 原 ext4 根分区，沿用 `cepheus.rootPartition`。 |
| `/nix`、`/etc`、`/var/lib` | 绑定原目录，保留 Nix store、账号、主机密钥和服务状态。 |
| `/home` | 默认绑定原目录。`cepheus.rootfs.tmpfsRoot.persistHome = false;` 时，新文件随重启清空，原文件仍在 `/sysroot-storage/home`。 |
| `/boot/efi` | 独立 ESP，继续持久化。 |
| `/root`、`/var/log` 等未绑定目录 | 本次启动写入的内容随重启清空。排障前先导出日志。 |

启用前检查原分区中需要绑定的目录均存在。启动后用 `findmnt -M /`、`findmnt -M /nix` 和 `findmnt -M /home` 核对挂载。回退时选择保留的 ext4 启动项。
