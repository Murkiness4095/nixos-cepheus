# 米 9 启动与恢复

[返回首页](../README.md) · [实机验证记录](port-status.md) · [设备配置](configuration.md)

本文记录一台已解锁米 9 的单系统移植。测试机将原 `userdata` 空间重新分区，Android 用户数据已清空。以下分区号只用于核对这台设备，不能作为其他手机的写入目标。动手前请备份用户数据、GPT、boot、recovery 和已有 ESP，并验证能进入 Fastboot 和恢复环境。

## 启动链和分区

| 位置 | 测试机内容 |
| --- | --- |
| `boot` | Mu UEFI，负责启动 EFI 应用。安装前已备份原 Android boot。 |
| `recovery` | OrangeFox R12.1_0，和 `boot` 独立。 |
| `mindowsesp` | 512 MiB FAT32 ESP，挂载于 `/boot/efi`。包含 systemd-boot、内核、initrd、设备树和启动项。 |
| `mindowswin` | ext4。默认直接挂载到 `/`，使用 tmpfs 时改挂到 `/sysroot-storage`。 |

分区标签由 `cepheus.espPartition` 和 `cepheus.rootPartition` 指定。测试机上 `rootfs.img` 首次启动后扩展至 108.88 GiB，GPT 边界保持不变。`cepheus-register.service` 读取 `/nix-path-registration`，导入 Nix 数据库并注册第一个系统世代。

## 从实机修正到镜像构建

1. **ESP 扇区大小。** 首次测试的 CI 镜像的 FAT32 逻辑扇区为 512 字节，测试机 UFS 为 4096 字节。实测采用 4096 字节扇区重新制作 FAT32，并复制同一构建的 EFI 文件。[打包脚本](../modules/cepheus/make-esp.sh) 现按 4096 字节扇区、每簇一扇区生成 FAT32。`esp.img` 只对应 ESP，不能写入 `boot`。
2. **UFS 供电。** 原设备树出现 `UFS link startup failed` 和 `-EIO`。在内核设备树上将 PM8150 `ldo10` 的 `regulator-min-microvolt` 设为 `2950000`，并给 `ldo9` 加 `regulator-always-on`，保留原显示配置后成功启动。修正文件为 `EFI/nixos/ufs-test.dtb`，SHA-256 为 `a939320b1c88a09133b666ce8d7e391375031549f35474fccbee0e6876e849e6`。[内核补丁](https://github.com/Murkiness4095/cepheus-linux/commit/87beaa9c9501b35221d3f1b46667f865662effe1) 现直接修改设备树源码。`f74b5c3` 的设备树与最初手工修正的 DTB 反编译排序后节点与属性一致。后续版本另有触控引脚修正。
3. **菜单。** 测试机手工保留 `cepheus-ufs.conf`（ext4，原 initrd）与 `cepheus-tmpfs.conf`（tmpfs，独立 initrd）。两项都加载上述设备树。新 ESP 只生成加载内核设备树的 `nixos.conf`。**测试机选择 `UEFI DTB` 曾出现白屏竖线。**

在新镜像完成真机回归前，保留能启动的 ESP 和对应系统世代。镜像写入会覆盖整个目标分区。请勿直接用新 CI 镜像替换现有系统。

## UEFI 来源和校验

从 [Project Aloha 2412.74](https://github.com/Project-Aloha/mu_aloha_platforms/releases/tag/2412.74) 的 `uefi-images-hana-sm8150.zip` 解出米 9 的 NOSB 镜像。下面的哈希对应包内单个文件。

```sh
unzip -p uefi-images-hana-sm8150.zip xiaomi-cepheus/xiaomi-cepheus_NOSB.img > cepheus-uefi.img
echo 'd21bf57074ebb713b17ba36ca03f61ff3e84d5d19874a9c49d1518686d1bd847  cepheus-uefi.img' | sha256sum -c -
```

测试时先运行 `fastboot getvar product` 确认 `cepheus`，再用 `fastboot boot cepheus-uefi.img` 临时启动。该命令不会替换原 `boot`。在测试机上，临时启动通过后才把同一文件写入 `boot`。写入后两次读回前 3,047,424 字节，均与镜像完全一致，`recovery` 分区的 SHA-256 也与备份一致。

## 启动失败时

- **停在小米 Logo**。测试机最初保留 Android boot，但 `userdata` 已改作 Linux 分区。从橙狐关机后直接开机曾卡在 Logo。pstore 为空，无法定位卡住的具体阶段。进入 Fastboot 后临时加载上述 UEFI 即恢复，无需重新格式化。
- **能进入 systemd-boot，tmpfs 启动失败**。若保留了测试机同样的启动项，在菜单选择 `NixOS cepheus (UFS fix)` 回到 ext4。先核对 `devicetree`、`initrd` 和 `init=` 指向的系统路径是否都存在。
- **进入 TTY 后需要维护**。在持久安装前，已实测 `sudo reboot bootloader` 进入 Fastboot，`sudo reboot recovery` 进入橙狐。持久安装后已实测 `fastboot reboot` 和 `sudo reboot` 直接回到 NixOS。拔线冷启动和持久安装后的 Recovery 切换仍待复测。
