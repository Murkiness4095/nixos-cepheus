# nixos-cepheus

小米 9（Xiaomi Mi 9，代号 cepheus，Qualcomm SM8150）的标准 NixOS 移植。
启动链走 UEFI + systemd-boot，目标是支持标准 NixOS 世代菜单和滚动更新。

## 当前状态

- 第一版镜像只做 TTY 启动验证：自动登录、运行 `fastfetch`。
- 镜像全部由 GitHub Actions 构建，本地不构建镜像。
- Actions 缓存 Nix store（`cache-nix-action`），重复构建会复用内核产物。
- 可选 Cachix 二进制缓存：配置 `CACHIX_AUTH_TOKEN` secret（以及可选的 `CACHIX_CACHE_NAME` variable，默认 `cepheus`）后，每个成功构建的 derivation 会立即推送，失败或取消的构建不会丢掉之前的结果。
- 硬件支持来自 Mu UEFI 固件和 SM8150 内核；WiFi、蓝牙、音频、摄像头等尚未在 NixOS 下验证。

## 前置条件

1. 解锁 bootloader。
2. 刷入 cepheus 的 Mu UEFI 固件（来自 `Murkiness4095/linux-xiaomi-cepheus-uefi`）。
3. 分区为 ESP（FAT32）和 Linux 根分区（ext4）。默认按 GPT 分区标签识别：
   - ESP：`mindowsesp`
   - 根分区：`mindowswin`

   标签可以在 `modules/cepheus/default.nix` 里改。

## 构建

推送到 `main` 或手动触发 GitHub Actions（`workflow_dispatch` 可填镜像用户名和密码，默认都是 `cepheus`）。工作流 `build` 产出：

- `rootfs.img`：NixOS ext4 根文件系统，首次启动自动扩容。
- `esp.img`：FAT32 ESP，含 systemd-boot、内核和 initrd。
- `Image`：内核镜像，单独留档。
- `SHA256SUMS`：校验和。

本地要评估配置可以运行 `nix flake check --no-build`，但不要在本机构建镜像。

## 刷入

UEFI 固件本身刷到 boot 分区后，NixOS 侧只需要写 ESP 和根分区：

```bash
fastboot flash linux rootfs.img
```

ESP 按 UEFI 项目的方式写入（recovery 挂载后推送，或直接 dd/刷写 `esp.img` 到 ESP 分区）。
不要擦除 UEFI 固件所在的 boot 分区。

首次启动后 TTY 自动登录（默认用户 `cepheus`，密码 `cepheus`），并显示 `fastfetch`。
之后在设备上 `nixos-rebuild switch` 即可更新世代，不需要重新刷 boot。

## 仓库结构

```
flake.nix                     flake 输入与 CI 构建产物
hosts/cepheus/                设备主机配置
modules/cepheus/              设备模块：内核、分区、镜像
.github/workflows/ci.yml      GitHub Actions 构建
```

内核使用 `qianxiao1234/cepheus-linux`（Linux 7.0 主线 + cepheus 配置）。

## 许可

MIT。内核与 U-Boot 代码沿用各自原协议，详见 `LICENSE`。

