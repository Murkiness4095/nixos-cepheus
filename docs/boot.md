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

## 系统世代和回退

新镜像首次启动只生成 `nixos.conf`。内核、initrd 和设备树存放在 `EFI/cepheus/`，与 NixOS 重建时清理的 `EFI/nixos/` 分开。`nixos-rebuild boot` 从已有系统世代生成 `nixos-*.conf`。默认菜单保留最近 3 代，等待 3 秒，关闭内核参数编辑。可在个人配置中覆盖以下默认值。

```nix
boot.loader.systemd-boot = {
  configurationLimit = 3;
  bootCounting = {
    enable = true;
    tries = 2;
  };
};
```

新生成的世代带有启动计数。systemd-boot 在启动时递减计数；仅当系统以计数项启动并到达 `boot-complete.target` 时，NixOS 自带的 `systemd-bless-boot` 才会移除计数并把该项标为成功。若连续两次都没有标记成功，下次开机应优先选择其他可用世代。卡死时仍需手动重启。计数只反映系统启动状态，不能判断触控、Wi-Fi 或桌面是否可用。

项目不重写 `boot-complete.target`，也不把 greetd 作为引导成功条件；这是 systemd 的自动引导评估链负责的事情。这样 `nixos-rebuild boot` 写入的计数项沿用 NixOS/systemd 的标准路径，不会因为项目自定义 unit 覆盖而产生另一套判定。需要桌面验收时，另行检查 `greetd.service` 和 Denial 会话；它们不是 boot-counting 的替代品。

qcom 硬件看门狗在 stage 1 和 stage 2 都已从 PID 1 武装（30 秒；该驱动的默认值，请求 120 秒会被驱动拒绝，systemd 随后不会 ping），D 状态卡死的启动会自动复位，而不是无限等待。journald 另设 `SyncIntervalSec=1s`，硬复位前最后几秒的日志也会留在持久化 journal 中。早期卡死发生在持久化日志挂载之前时，stage 1 的 journal 会每 3 秒快照到 `/persist/initrd-journal.log`，下次启动后可据此定位。这些诊断设置应在早期启动问题解决后收紧或移除。
 
测试机曾成功标记手工计数项。systemd-boot 把计数归零的项排在菜单开头，自动选择的默认项取菜单末尾，因此失败项不会一直占据默认位置。`loader.conf` 里的 `preferred` 不是 systemd-boot 的配置项（v262），不参与选择。首次更新请保留能手动选择的已验证启动项。测试机可选 `cepheus-wifi2.conf`，旧系统世代自带的 DTB 可能缺少 UFS 修正。

`configurationLimit` 只限制菜单世代数。手工项和原始镜像仍依赖 `options` 中 `init=` 指向的 Nix store 路径。清理旧世代前，先为需要保留的回退系统创建 GC root。例如，确认当前运行的系统可正常使用后执行以下命令。已有同名链接时先检查它的目标。

```sh
sudo ln -sT "$(readlink -f /run/current-system)" /nix/var/nix/gcroots/cepheus-known-good
```

### 旧版 ESP 一次性迁移

旧镜像的 `nixos.conf` 和部分手工项引用 `EFI/nixos/` 下的文件。标准重建会清理这些文件。`boot` 和 `switch` 写入启动项前会检查并迁移这些引用。脚本将引用的文件复制到 `EFI/cepheus-legacy/`，逐个比对后替换对应启动项，保留源文件和 `loader.conf`。同名文件内容不一致或 ESP 空间不足时，重建会停止。

迁移期间源文件和副本同时占用 ESP，某些文件可能在启动项改写前就已复制。遇到 `No space left on device`，先备份 ESP 到其他分区，再核对默认项和已知可用的回退项。将已结束的手工测试项及不再被任何启动项引用的测试文件移出 ESP，再重试写入。不要直接删除 `EFI/nixos/` 下的文件，也不要为腾空间移走唯一可用的回退项。

需要先检查或手工迁移时，在米 9 的移植仓库目录执行。请先备份 ESP 并核对剩余空间。命令从 Cachix 获取 CI 已验证的 `cepheus-legacy-esp`。

```sh
findmnt -M /boot/efi
df -h /boot/efi
sudo nix run --max-jobs 0 .#cepheus-legacy-esp -- check /boot/efi
```

`nixos-*.conf` 是安装器保留的命名范围，脚本跳过这些项，包括旧的 `nixos-uefi.conf`。不要用该前缀命名手工回退项；新增手工项时直接引用 `EFI/cepheus-legacy/`。

```sh
sudo nix run --max-jobs 0 .#cepheus-legacy-esp -- migrate /boot/efi
sudo nix run --max-jobs 0 .#cepheus-legacy-esp -- check /boot/efi
sudo bootctl --esp-path=/boot/efi list
df -h /boot/efi
```

重建前后检查剩余空间、默认项、旧世代及各项的 `linux`、`initrd`、`devicetree` 和 `init=`。在新世代验证前不要清理旧世代。启动后用 `journalctl -b -u systemd-bless-boot` 检查标记结果。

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
