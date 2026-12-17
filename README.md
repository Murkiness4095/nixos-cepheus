# nixos-cepheus

在小米 9（`cepheus`，骁龙 855 / SM8150）上运行 NixOS。实测启动链为 **Mu UEFI → systemd-boot → Linux 7.0.0-sm8150 → NixOS 27.05 TTY**。系统装在手机内置 UFS 上，已验证 ext4 根目录和可选的 tmpfs 根目录。

> [!WARNING]
> **当前 CI 镜像还不能按原样复现实机启动。** 测试机使用按 4096 字节逻辑扇区重新制作的 ESP，以及修正 UFS 供电的内核设备树。直接覆盖 ESP 会丢失这些修正。菜单中的 `UEFI DTB` 在测试机上曾导致白屏和竖线，请勿选择。

![米 9 实机 TTY，根目录使用 tmpfs，持久化分区使用 ext4](docs/cepheus-tmpfs-landscape.png)

## 从这里开始

| 目标 | 文档 |
| --- | --- |
| 核对实机启动条件、分区和回退方式 | [启动与恢复](docs/boot.md) |
| 查看硬件测试结果、已知问题和下一步 | [移植进度](docs/port-status.md) |
| 在已安装的手机上维护个人配置 | [minimal](examples/minimal/) · [flake-parts](examples/flake-parts/) · [tmpfs 样板](examples/tmpfs-root.nix) |
| 启用 Denial Mobile、配置二进制缓存 | [Cachix 配置](#denial-二进制缓存) · [设备配置](docs/configuration.md) |
| 构建 TTY 或 Denial 镜像、检查 CI 缓存 | [构建与维护](docs/build.md) |

## 实机进度

截至 2026-12-17，测试机已将 Mu UEFI 写入 `boot`，保留独立的 OrangeFox Recovery。Fastboot 重启和 NixOS 内普通重启均直接进入 TTY。拔线关机后按电源键冷启动仍待验证。

| 状态 | 实测范围 |
| --- | --- |
| 已通过 | 内置存储读写和首启扩容、屏幕和亮度、音量键、USB NCM 和 SSH、Adreno 640 离屏渲染 |
| 部分可用 | 触控能上报多指事件，但空闲中断过高。蓝牙能扫描，未测配对。USB 充电时电量上升。s2idle 能定时唤醒，日志有 I²C 超时。 |
| 当前受阻 | Wi-Fi 没有网卡接口，ALSA 没有声卡，RTC 时间异常。防火墙重启后仍需临时修复。 |
| 尚未验收 | Denial 镜像已构建，未在米 9 上启动。桌面合成、手势、自动旋转、相机、指纹、蜂窝与定位仍待验证。 |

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

设备上的 [Denial 模块](modules/denial.nix) 在 `programs.denial.enable = true;` 时也会把这组配置写入系统的 `nix.settings`。已验证缓存中 `aarch64-linux` 的 Denial 0.7.3 签名。能否复用取决于完整的 Nix store 路径，详见[如何核对缓存命中](docs/configuration.md#核对缓存命中)。

## 组件来源

| 组件 | 上游与版本 | 本仓库的工作 |
| --- | --- | --- |
| Linux 内核、配置和设备树 | [qianxiao1234/cepheus-linux · c64a93a](https://github.com/qianxiao1234/cepheus-linux/tree/c64a93adf665b1e66d33e7cca5dd458c563c9487) | [内核模块](modules/cepheus/kernel.nix) 读取 `cepheus/cepheus.config`，从源码推导版本，调整 [GPU 与 ADSP 固件路径](modules/cepheus/firmware-paths.patch)。实机 UFS 修正还未合入。 |
| Mu UEFI | [Project Aloha · 2412.74](https://github.com/Project-Aloha/mu_aloha_platforms/releases/tag/2412.74) | 实机使用 `uefi-images-hana-sm8150.zip` 中的 `xiaomi-cepheus_NOSB.img`。UEFI 需单独取得，`esp.img` 不含它。 |
| 设备固件、ALSA UCM2 | [qaz6750/linux-xiaomi-cepheus-uefi · 5eb6480](https://github.com/qaz6750/linux-xiaomi-cepheus-uefi/tree/5eb6480bd2a654e43b2d493aae0dbea2ca0b954e) | 从该米 9 Ubuntu 移植的固件目录[选取文件](packages/firmware-cepheus.nix)，合并 [UCM2 配置](packages/alsa-ucm-cepheus.nix)。`cepheus-support` 通过 fork 固定同一提交。 |
| NixOS、systemd-boot、镜像工具 | [NixOS/nixpkgs · 0e38b80](https://github.com/NixOS/nixpkgs/tree/0e38b80e89954d74990f056730ca713b6d95cdd6) | [构建 ext4 和 ESP](modules/cepheus/images.nix)，配置首启注册、USB 调试和可选 tmpfs。 |
| Denial Mobile | [denialwm/denial · v0.7.3](https://github.com/denialwm/denial/releases/tag/v0.7.3) | 使用 [Murkiness4095/nix-packages 的打包实现](https://github.com/Murkiness4095/nix-packages/tree/edb0f604fc42e3f5a129f410a86432af0796aa70/pkgs/denial) 和模块，设置 Mobile 会话。桌面镜像另配 greetd。 |

## 许可

本仓库自有代码采用 [MIT 许可](LICENSE)。内核、设备固件、UEFI、UCM 配置和桌面组件各自遵循上游许可。分发镜像前请核对所含固件的再分发条件。

## 致谢

- 感谢 [qianxiao1234](https://github.com/qianxiao1234/cepheus-linux) 及内核贡献者提供米 9 内核树。设备树文件署名 [Alexey Minnekhanov](https://github.com/qianxiao1234/cepheus-linux/blob/c64a93adf665b1e66d33e7cca5dd458c563c9487/arch/arm64/boot/dts/qcom/sm8150-xiaomi-cepheus.dts)。
- 感谢 [Project Aloha](https://github.com/Project-Aloha/mu_aloha_platforms) 提供 SM8150 平台的 Mu UEFI 移植与预编译镜像。
- 感谢 [qaz6750 的米 9 Ubuntu 移植](https://github.com/qaz6750/linux-xiaomi-cepheus-uefi) 整理设备固件与音频配置，以及该项目沿用的 [GengWei1997/raphael 移植](https://github.com/GengWei1997/linux-xiaomi-raphael-uefi)。
- 感谢 [Denial](https://github.com/denialwm/denial)、[NixOS](https://github.com/NixOS/nixpkgs) 和 [systemd](https://github.com/systemd/systemd) 社区提供桌面、系统构建和启动工具。
