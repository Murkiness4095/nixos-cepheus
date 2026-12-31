# 米 9 刷机教程

[返回首页](../README.md) · [启动与恢复](boot.md) · [实机验证记录](port-status.md) · [设备配置](configuration.md)

本文整理这台米 9（cepheus）从 Fastboot 到 NixOS 的刷写流程。分区名和扇区大小来自测试机，**不同手机的 GPT 可能不同**，动手前务必核对。

> [!WARNING]
> 刷机会覆盖目标分区并清空数据。请先解锁 bootloader，并备份原 Android 数据、GPT、`boot`、`recovery`、`persist` 和已有 ESP。确认能进入 Fastboot 和 OrangeFox Recovery 再开始。`esp.img` 只对应 ESP 分区，不能写入 `boot`。

## 0. 准备

- 一台已解锁 bootloader 的米 9，能进入 Fastboot（音量下 + 电源）和 OrangeFox Recovery。
- 电脑：`fastboot`/`adb`（`android-tools`）、`unzip`、`sha256sum`。
- 网络：Wi-Fi 在系统启动后才可用；首次配置用 USB 网线（USB NCM，电脑从手机取得 `172.16.42.0/24` 地址）。

通过 OrangeFox 的 Backup 菜单或在 Android 里有 root 时用 `dd` 备份关键分区，例如 `boot`、`recovery`、`persist`、`modem`、`fsc`、`fsg`、`modemst1`、`modemst2`。测试机已把原 `userdata` 空间重新分区，Android 用户数据不再保留。

## 1. 取得镜像

在 [Actions](https://github.com/Murkiness4095/nixos-cepheus/actions) 中找到对应构建（TTY 或 Denial），下载 Artifacts：

| 文件 | 内容 |
| --- | --- |
| `esp.img` | systemd-boot、内核、设备树和 initrd |
| `rootfs.img` | ext4 根文件系统 |
| `Image` | 单独留档的内核 |
| `SHA256SUMS` | 校验和 |

```sh
sha256sum -c SHA256SUMS
```

**务必使用同一次构建的配套文件。**

Mu UEFI 不包含在 `esp.img` 中，需从 [Project Aloha 2412.74](https://github.com/Project-Aloha/mu_aloha_platforms/releases/tag/2412.74) 的 `uefi-images-hana-sm8150.zip` 单独取得：

```sh
unzip -p uefi-images-hana-sm8150.zip xiaomi-cepheus/xiaomi-cepheus_NOSB.img > cepheus-uefi.img
echo 'd21bf57074ebb713b17ba36ca03f61ff3e84d5d19874a9c49d1518686d1bd847  cepheus-uefi.img' | sha256sum -c -
```

## 2. 临时启动 UEFI（不改写分区）

```sh
fastboot getvar product      # 应输出 cepheus
fastboot boot cepheus-uefi.img
```

该命令只临时启动，不会替换原 `boot`。测试机上临时启动通过后，才把同一文件持久写入 `boot`。

## 3. 写入 ESP 和根文件系统

先在手机上核对分区布局（在已启动的 UEFI/OrangeFox 环境或 Linux 中）：

```sh
lsblk -o NAME,PARTLABEL,SIZE,LOG-SEC,FSTYPE
```

测试机上：

- ESP：标签 `mindowsesp`，512 MiB FAT32，挂载于 `/boot/efi`。
- 根目录：标签 `mindowswin`，ext4，使用 tmpfs 根时挂载到 `/sysroot-storage`。

分区标签由 `cepheus.espPartition` 和 `cepheus.rootPartition` 指定。**下面的分区名是占位示例，请换成你手机上实际的分区名：**

```sh
fastboot flash <ESP分区>   esp.img
fastboot flash <rootfs分区> rootfs.img
```

> [!NOTE]
> ESP 必须是 4096 字节逻辑扇区、FAT32。CI 的 `esp.img` 已按此生成。写入会覆盖整个分区。

## 4. 写入 UEFI 到 boot

```sh
fastboot flash boot cepheus-uefi.img
```

`recovery`（OrangeFox）保持不动，作为独立恢复入口。

## 5. 首次启动

```sh
fastboot reboot
```

- 首次启动会注册系统世代并扩展根分区（测试机扩展至 108.88 GiB），可能需要几分钟。
- 默认用户名和密码均为 `cepheus`，sudo 免密，TTY 自动登录。**请立即修改密码。**
- 系统启动后，Wi-Fi（见[移植进度](port-status.md)）或 USB 网络可用。

USB 连接电脑后：

```sh
ip route get 172.16.42.1     # 确认走 USB 网卡
ssh cepheus@172.16.42.1
```

## 6. 更新与回退

已有 NixOS 不用重刷 `boot`、ESP 或 rootfs。在个人配置的 flake 目录更新硬件输入，确认 ESP 已挂载，再写入新世代：

```sh
nix flake update nixos-cepheus
findmnt -M /boot/efi
sudo nixos-rebuild boot --flake .#cepheus
bootctl --esp-path=/boot/efi list
```

将 `cepheus` 换成个人配置中的主机名。直接维护本仓库时，按[内核维护与升级](build.md#内核维护与升级)更新 `cepheus-linux`，再选择 `.#cepheus` 或 `.#cepheus-denial`。确认新旧启动项都在后再重启。

- systemd-boot 保留最近 3 代，启动计数失败会回退到旧世代，详见[启动与恢复](boot.md)。
- 在确认新世代可用前，不要清理旧世代；需要保留的回退系统先建 GC root。

## 7. 进入恢复环境

- Fastboot：关机后按住音量下 + 电源，或运行 `sudo reboot bootloader`。
- OrangeFox：运行 `sudo reboot recovery`，或在关机后按住音量上 + 电源。

## 常见问题

| 现象 | 处理 |
| --- | --- |
| 停在小米 Logo | pstore 为空时无法定位；进入 Fastboot 后临时加载 `fastboot boot cepheus-uefi.img` 恢复 |
| 菜单选择 `UEFI DTB` 后白屏竖线 | 不要选该项；使用加载内核设备树的 `nixos.conf` |
| 能进 systemd-boot，tmpfs 启动失败 | 核对 `devicetree`、`initrd`、`init=` 指向的 store 路径是否存在，或选择 ext4 启动项 |
| USB SSH 连不上 | USB SSH 无法覆盖内核或 initrd 早期故障；先用 TTY 查看 |
| 没有声音 | 见[音频与 SLIM 采集](port-status.md#音频与-slim-采集)：确认 `ALSA_CONFIG_UCM2` 指向有效路径，且没有残留的 drop-in |

## 只读检查

系统起来后可以执行：

```sh
systemctl --failed
findmnt -M /
findmnt -M /boot/efi
lsblk -o NAME,PARTLABEL,SIZE,LOG-SEC,FSTYPE
cat /proc/asound/cards
nmcli device
sudo journalctl -b -k | grep -Ei 'firmware|adreno|msm|fts|adsp|ath10k|bluetooth|timeout'
```
