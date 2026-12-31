# nixos-cepheus

小米 9（`cepheus`，骁龙 855 / SM8150）的 NixOS 移植。手机从 **Mu UEFI → systemd-boot → NixOS** 启动，内核由 [linux-perpetua](https://github.com/Murkiness4095/linux-perpetua/tree/cepheus) 提供。内置 UFS 支持 ext4 或 tmpfs 根目录；可选 Denial Mobile 桌面和 Droidloom。

> [!WARNING]
> **新 ESP 和 rootfs 的全新安装仍待验证。** CI 内核和设备树已在现有 ESP 上启动 tmpfs 系统。新 ESP 已离线核对 4096 字节逻辑扇区。旧镜像菜单中的 `UEFI DTB` 曾导致白屏和竖线，请勿选择。升级前保留可用的 ESP 和系统世代。

![米 9 实机 TTY，根目录使用 tmpfs，持久化分区使用 ext4](docs/cepheus-tmpfs-landscape.png)

## 从这里开始

| 目标 | 文档 |
| --- | --- |
| 刷机、更新和恢复 | [刷机教程](docs/flash.md) |
| 核对实机启动条件、分区和回退方式 | [启动与恢复](docs/boot.md) |
| 查看驱动状态、硬件测试结果和已知问题 | [移植进度](docs/port-status.md) |
| 在已安装的手机上维护个人配置 | [minimal](examples/minimal/) · [flake-parts](examples/flake-parts/) · [独立 tmpfs 模板](examples/tmpfs-root.nix) |
| 启用 Denial Mobile、配置二进制缓存 | [Cachix 配置](#denial-二进制缓存) · [设备配置](docs/configuration.md) |
| 构建 TTY 或 Denial 镜像、检查 CI 缓存 | [构建与维护](docs/build.md) |

## 实机状态

测试机已启动 Linux 7.3.7 和 Denial，USB NCM 可用于 SSH。以下是不同测试世代的结果，不代表新镜像已完成整机回归。

| 功能 | 已验证与限制 |
| --- | --- |
| 显示、触控 | EA8076 当前运行在 1080×2340、60 Hz。已有多指坐标实测；部分机器的触控启动失败仍待复现。 |
| 无线、音频 | 2.4 GHz 已联网；5 GHz 在指定 160 MHz 热点通过测试。扬声器有实测，其他音频路径见[移植进度](docs/port-status.md)。 |
| 蜂窝 | 实机可拨打、接听电话，移动数据可上网。短信未验证。 |
| NFC、红外 | NFC 候选 DTB 完成了控制器初始化，未测实体标签。红外候选已构建，未用实体接收器解码。 |
| 充电、指纹 | 5 V Type-C 充电可用，固定 PD 快充未实测；当前内核未绑定无线充电驱动。Goodix 的传输候选不含录入和解锁。 |

完整状态与验证条件见[真机验证记录](docs/port-status.md)。旧配置保留在归档标签 [`archive/linux-7.0`](https://github.com/Murkiness4095/nixos-cepheus/tree/archive/linux-7.0)，不再维护。

## 仓库边界

本仓库维护米 9 的 NixOS 模块、固件选择、启动和镜像。驱动与设备树在 [内核仓库](https://github.com/Murkiness4095/linux-perpetua/tree/cepheus)维护。账号、应用、Home Manager 和地区配置放在个人 flake，直接从 [minimal](examples/minimal/) 或 [flake-parts](examples/flake-parts/) 示例开始。已安装的设备用 [更新与回退](docs/flash.md#6-更新与回退) 写入新世代，不需要重刷镜像。

## Denial 二进制缓存

在个人 `flake.nix` **顶层**与 `inputs` 并列加入以下配置。已有 `nixConfig` 时，把地址和公钥分别追加到对应列表，保留其他缓存。首次构建前核对公钥，再接受 Nix 的信任提示。读取公开缓存不需要上传令牌。

```nix
nixConfig = {
  extra-substituters = [ "https://nixos-cepheus.cachix.org" ];
  extra-trusted-public-keys = [
    "nixos-cepheus.cachix.org-1:8Z01xtGR5mKaLCgQO64CetT/YeY4fesbwwx4qYNRUIE="
  ];
};
```

缓存由个人配置按需启用。能否复用取决于完整的 Nix store 路径，详见[如何核对缓存命中](docs/configuration.md#核对缓存命中)。

## 硬件组件来源

| 组件 | 源码与版本 | 集成方式 |
| --- | --- | --- |
| Linux 内核、配置和设备树 | [linux-perpetua 的 `cepheus` 分支](https://github.com/Murkiness4095/linux-perpetua/tree/cepheus) | `flake.lock` 锁定内核提交；[NixOS 模块](modules/cepheus/kernel.nix) 使用 Perpetua 的共享配置和米 9 配置片段。详见[内核维护与升级](docs/build.md#内核维护与升级)。 |
| Mu UEFI | [Project Aloha · 2412.74](https://github.com/Project-Aloha/mu_aloha_platforms/releases/tag/2412.74) | 实机使用 `uefi-images-hana-sm8150.zip` 中的 `xiaomi-cepheus_NOSB.img`。UEFI 需单独取得，`esp.img` 不含它。 |
| 设备固件、ALSA UCM2 | [qaz6750/linux-xiaomi-cepheus-uefi · 5eb6480](https://github.com/qaz6750/linux-xiaomi-cepheus-uefi/tree/5eb6480bd2a654e43b2d493aae0dbea2ca0b954e) | 从该米 9 Ubuntu 移植的固件目录[选取文件](packages/firmware-cepheus.nix)，合并 [UCM2 配置](packages/alsa-ucm-cepheus.nix)。`cepheus-support` 通过 fork 固定同一提交。 |

## 许可

本仓库自有代码采用 [MIT 许可](LICENSE)。内核、设备固件、UEFI、UCM 配置和桌面组件各自遵循上游许可。分发镜像前请核对所含固件的再分发条件。

## 硬件移植致谢

- **内核与设备树** · [qianxiao1234/cepheus-linux](https://github.com/qianxiao1234/cepheus-linux) 提供米 9 内核树与配置。[米 9 设备树](https://github.com/qianxiao1234/cepheus-linux/blob/c64a93adf665b1e66d33e7cca5dd458c563c9487/arch/arm64/boot/dts/qcom/sm8150-xiaomi-cepheus.dts) 署名 Alexey Minnekhanov。
- **显示** · Danila Tikhonov 编写的 [Samsung EA8076 面板驱动](https://github.com/qianxiao1234/cepheus-linux/blob/c64a93adf665b1e66d33e7cca5dd458c563c9487/drivers/gpu/drm/panel/panel-samsung-ea8076.c)。
- **触控** · STMicroelectronics ACD 软件团队编写的 [FTS521 驱动](https://github.com/qianxiao1234/cepheus-linux/blob/c64a93adf665b1e66d33e7cca5dd458c563c9487/drivers/input/touchscreen/fts521/fts.c)，由 qianxiao1234 集成到米 9 内核树。
- **UEFI** · [Project Aloha](https://github.com/Project-Aloha/mu_aloha_platforms) 提供 SM8150 平台的 Mu UEFI 移植与预编译镜像。
- **固件与音频** · [qaz6750 的米 9 Ubuntu 移植](https://github.com/qaz6750/linux-xiaomi-cepheus-uefi) 整理了本项目使用的设备固件和 ALSA UCM2 配置。
