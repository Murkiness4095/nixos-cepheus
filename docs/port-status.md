# 小米 9（cepheus）移植进度与待办

记录于 2026-12-17，按维护电脑时间。真机基于 `771f7ab` 和本次新增的 tmpfs 模块、样板。当前先验收 TTY，Denial 尚未上机。

![米 9 的 tmpfs 根目录与 ext4 存储，实机 TTY 截图横向裁切](cepheus-tmpfs-landscape.png)

## 暂停时的设备状态

米 9 已从 NixOS 执行 `sudo reboot recovery`，ADB 确认停在 OrangeFox R12.1_0。以下记录描述重启前的 NixOS 环境。

- [TTY 构建 49858754080](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49858754080) 和 [Denial 构建 49863924441](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49863924441) 均成功。真机运行 NixOS 27.05、Linux 7.0.0-sm8150，TTY 自动登录，USB SSH 可用。
- 通过 Fastboot 临时启动 Mu UEFI，保留原 boot 和 OrangeFox。普通重启不保证自动回到 NixOS。**当前 ESP 使用修正过的设备树，不能直接用 CI 镜像覆盖。**
- ESP 为 `mindowsesp`（本机 `/dev/sda31`，512 MiB），挂载在 `/boot/efi`。本机按 4096 字节逻辑扇区重封装了原 512 字节扇区的 FAT32 镜像。
- 第 2 代系统用 [tmpfs 样板](../examples/tmpfs-root.nix) 在手机上构建，启动项 `cepheus-tmpfs.conf` 使用 `initrd-tmpfs`。第 1 代 `cepheus-ufs.conf` 使用原始 initrd 和 ext4 根，保留作回退。两个启动项共用 `EFI/nixos/Image` 和 `EFI/nixos/ufs-test.dtb`。手工启动项引用固定系统路径，清理旧世代前先检查引用。
- `mindowswin`（本机 `/dev/sda32`）首启自动扩容至 108.88 GiB。现挂到 `/sysroot-storage`，绑定 `/nix`、`/etc`、`/home`、`/var/lib`。`/` 上限为内存的 25%，截图时用了 16.02 MiB。两次启动验证根目录测试文件消失、家目录文件保留，机器 ID 和 SSH 主机密钥校验一致。`/root` 和 `/var/log` 下的新内容重启会丢失，先导出日志。
- 防火墙只在 `/run` 临时修复，当前 IPv4 和 IPv6 INPUT 均跳转到 `nixos-fw`。**重启后必须复查防火墙**。测试账号仍有免密 sudo，修复前仅使用可信 USB 连接。

## 恢复工作

先用 `adb devices -l` 确认设备状态。若仍在橙狐，先进入下方维护目录执行 `bash return.sh`，等 TTY 启动后再检查网络和挂载。下列命令在原维护电脑运行，脚本和日志位于本机，未随仓库分发。

```sh
cd /mnt/data/cepheus-install
ip route get 172.16.42.1  # 确认直连 USB，源地址为 172.16.42.x
bash phone 'systemctl --failed; findmnt -M /; findmnt -M /sysroot-storage; findmnt -M /boot/efi'
bash phone 'sudo iptables -S INPUT; sudo ip6tables -S INPUT; sudo cat /boot/efi/loader/loader.conf'
```

已实测在手机执行 `sudo reboot bootloader` 可进入 Fastboot，`sudo reboot recovery` 可进入 OrangeFox R12.1_0。从这两种模式返回时，在维护目录运行 `bash return.sh`。脚本检查设备、校验 UEFI 镜像，临时引导并等待 SSH。若 tmpfs 启动失败，在 systemd-boot 菜单选 `NixOS cepheus (UFS fix)`。不要选 UEFI 自带设备树，实测曾白屏并出现竖线。旧测试脚本可能改写默认启动项。

## 真机验证范围

| 功能 | 结果与限制 |
|---|---|
| CPU、存储 | 8 核在线，32 MiB 随机文件落盘、直接读回校验一致。系统 store 路径验证通过。 |
| 显示、按键 | DSI 1080×2340，背光可调，音量加减有事件。 |
| GPU | 普通用户以 Mesa 26.3.2 离屏运行 OpenGL ES 3.2，渲染器 FD640，三色读回和三角形像素校验通过。测试依赖单独导入，未验证桌面合成。 |
| USB 网络 | NCM、DHCP、SSH 多次重连通过，测试期间收发错误计数为零。 |
| 触控 | 有多指事件。唤醒后记录到 24 次按下和 660 条坐标事件。空闲仍约 1900 IRQ/s，`1-0049` 唤醒源持续活跃。 |
| 休眠、时钟 | RTC1 闹钟唤醒 s2idle 成功一次，SSH 恢复。存在 GENI I²C、GPI 超时和无线充电驱动挂起期间访问异常。RTC0 读取失败，RTC1 年份为 1972。 |
| 电源、蓝牙 | USB 充电期间电量上升，部分电池节点读取失败。蓝牙可上电，扫描发现 4 台设备，已关回。仍报缺 `qca/crbtfw01.tlv`。 |
| Wi-Fi | 普通用户有 NetworkManager 管理权限。`ath10k_snoc` 已绑定，无 WLAN 接口，modem 离线。 |
| 音频、传感器 | ADSP 运行中，ALSA 无声卡，日志报 `MultiMedia1: error getting cpu dai name`。无视频节点，IIO 仅见 PMIC ADC。 |

## 后续顺序

1. [ ] **让 CI 镜像能复现当前启动。** 将实测 UFS 修正纳入内核设备树，L10A 最低电压 2950000 µV，L9A 常开，保留原显示配置。解决 ESP 扇区适配，检查生成的启动项，分别回归 ext4 和 tmpfs。保留当前可用 ESP 作为回退。
2. [ ] **持久修复防火墙。** 核对 `CONFIG_NETFILTER_XT_MATCH_PKTTYPE` 和 iptables 规则。当前仅临时绕过失败的 `pkttype` 匹配。重启后确认防火墙自行启动、双栈规则生效、SSH 仅放行 `usb0`。
3. [ ] **排查触控和休眠。** 比对 FTS IRQ 触发、电平与事件清空逻辑，记录空闲中断和唤醒源。修复挂起顺序、RTC 时间，再重复验证休眠、触控、USB 恢复和待机耗电。
4. [ ] **恢复无线和音频。** 核对匹配本机的 modem、wlanmdsp 固件及 rmtfs、pd-mapper、tqftpserv 依赖，验证普通用户扫描、联网和重连。核实蓝牙固件版本后测配对。先修复声卡注册，再测扬声器、麦克风和蓝牙音频。
5. [ ] **补齐外设测试。** 姿态传感器、相机、指纹、蜂窝、定位、OTG、快充、无线充电及续航均待验证。
6. [ ] **TTY 回归后再测 Denial。** 验证 Mobile 会话、触控坐标与手势、硬件合成、锁屏及唤醒。双系统与永久引导暂缓。

本机证据保存在 `/mnt/data/cepheus-install/`，包括 `kernel.dts`、`ufs-test.dts`、`tty-suspend.log`、`gpu-result.log`、`tmpfs-first.log` 和 `tmpfs-second.log`。原 GPT、boot、recovery 备份位于 `/mnt/data/cepheus-backup-Q6oZUdYg/`。
