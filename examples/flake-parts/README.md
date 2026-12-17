# 小米 9 flake-parts 个人配置

复制本目录到已安装 NixOS 的设备，编辑 `modules/cepheus.nix`。目标 `.#cepheus` 继承硬件仓库的 `cepheus-base` 基础系统和锁定的 nixpkgs，无需额外生成 `hardware-configuration.nix`。从 Denial 镜像切换到此配置后，新世代只提供命令行。

`import-tree` 自动加载 `modules/` 下的 flake-parts 模块。可在 `flake.nixosModules.node-cepheus` 中添加 `imports` 引入个人 NixOS 模块，不要直接放进自动扫描目录。

将 `users.users.cepheus` 中的 `cepheus` 改成已有账号，先用 `passwd` 确认设置了自己的密码。样板不设置初始密码，关闭自动登录，sudo 需要密码。默认根分区为 `mindowswin`，ESP 为 `mindowsesp`，自定义分区需同步设置 `cepheus.rootPartition` 和 `cepheus.espPartition`。

> [!WARNING]
> 米 9 旧镜像的启动文件可能被标准重建清理。先完成[ESP 迁移检查](../../docs/boot.md#旧版-esp-一次性迁移)。运行 `nixos-rebuild boot` 前请阅读[启动差异与回退](../../docs/boot.md)，保留已验证的 ESP 和旧世代。重启前确认新启动项使用修正后的设备树。

如需 tmpfs 根目录，取消样板中 `cepheus.rootfs.tmpfsRoot.enable` 的注释。默认保留整个 `/etc`、`/var/lib` 和 `/home`。按路径持久化请先准备[持久化清单](../../docs/configuration.md#按路径持久化)。首次切换请保留可启动的 ext4 世代。默认最多显示最近 3 个系统世代，可用 `boot.loader.systemd-boot.configurationLimit` 调整。

[配置 Denial、Cachix 和 tmpfs](../../docs/configuration.md)

```sh
findmnt --mountpoint /boot/efi
nix flake lock
git add flake.nix modules flake.lock  # 仅 Git 仓库需要
sudo nixos-rebuild build --flake .#cepheus
sudo nixos-rebuild boot --flake .#cepheus
bootctl --esp-path=/boot/efi list
```

确认 ESP 已挂载后再写入启动项。保留旧世代，检查菜单后重启。保留生成的 `flake.lock`，日后用 `nix flake update nixos-cepheus` 更新硬件输入。
