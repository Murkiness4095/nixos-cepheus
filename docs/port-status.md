# 小米 9 真机验证记录

[返回首页](../README.md) · [启动与恢复](boot.md) · [设备配置](configuration.md)

2026-12-17，按维护电脑时间记录。测试机的 RTC 时间异常。系统基于 [TTY 构建 49858754080](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49858754080) 和实机 UFS 修正，随后加入 [tmpfs 配置](../examples/tmpfs-root.nix)。[Denial 构建 49863924441](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49863924441) 成功，以下硬件结果均来自 TTY。

## 启动与存储

- 使用 Project Aloha 2412.74 的 Mu UEFI，系统为 NixOS 27.05、Linux 7.0.0-sm8150。持久写入 `boot` 后，Fastboot 重启和 NixOS 普通重启均进入 TTY。[分区、设备树和引导校验记录](boot.md)列出了与原始 CI 镜像的差异。
- 第 1 代使用 ext4，首启扩容至 108.88 GiB。第 2 代使用 tmpfs，原分区挂载到 `/sysroot-storage`。重启前在 `/` 和用户家目录写入测试文件，重启后仅家目录文件保留，机器 ID 和 SSH 主机公钥校验通过。
- [实机截图](cepheus-tmpfs-landscape.png)显示 tmpfs 上限 1.79 GiB，当时占用 16.02 MiB。`/nix`、`/etc`、`/var/lib` 和 `/home` 均由 ext4 提供。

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

## 通过 USB 复查

测试镜像进入用户空间后启动 USB NCM 和 DHCP。电脑应从手机取得 `172.16.42.0/24` 内的地址。运行 `ip route get 172.16.42.1` 确认流量走 USB 网卡，再用 `ssh cepheus@172.16.42.1` 连接。默认测试密码为 `cepheus`，TTY 自动登录，sudo 免密。请只接入可信设备并及时更换密码。

在手机执行以下只读检查。USB SSH 无法覆盖内核和 initrd 早期故障。

```sh
systemctl --failed
findmnt -M /
findmnt -M /boot/efi
lsblk -o NAME,PARTLABEL,SIZE,LOG-SEC,FSTYPE
readlink -f /nix/var/nix/profiles/system
sudo iptables -S INPUT
sudo ip6tables -S INPUT
nmcli device
cat /proc/asound/cards
sudo journalctl -b -k | grep -Ei 'firmware|adreno|msm|fts|adsp|ath10k|bluetooth|timeout'
```

**防火墙仍有已知故障。** 配置希望只在 `usb0` 放行 SSH，但原始 `firewall.service` 会因缺少 `pkttype` 支持失败。测试时仅在 `/run` 临时绕过失败规则，确认 IPv4、IPv6 的 INPUT 链均跳转到 `nixos-fw`。重启后临时修复消失，需要重新检查。

## 后续验收顺序

1. [ ] **让 CI 镜像能复现当前启动。** 将实测 UFS 修正纳入内核设备树，L10A 最低电压 2950000 µV，L9A 常开，保留原显示配置。解决 ESP 扇区适配，检查生成的启动项，分别回归 ext4 和 tmpfs。保留当前可用 ESP 作为回退。复测拔线冷启动与进入橙狐。
2. [ ] **持久修复防火墙。** 核对 `CONFIG_NETFILTER_XT_MATCH_PKTTYPE` 和 iptables 规则。当前仅临时绕过失败的 `pkttype` 匹配。重启后确认防火墙自行启动、双栈规则生效、SSH 仅放行 `usb0`。
3. [ ] **排查触控和休眠。** 比对 FTS IRQ 触发、电平与事件清空逻辑，记录空闲中断和唤醒源。修复挂起顺序、RTC 时间，再重复验证休眠、触控、USB 恢复和待机耗电。
4. [ ] **恢复无线和音频。** 核对匹配本机的 modem、wlanmdsp 固件及 rmtfs、pd-mapper、tqftpserv 依赖，验证普通用户扫描、联网和重连。核实蓝牙固件版本后测配对。先修复声卡注册，再测扬声器、麦克风和蓝牙音频。
5. [ ] **补齐外设测试。** 姿态传感器、相机、指纹、蜂窝、定位、OTG、快充、无线充电及续航均待验证。
6. [ ] **TTY 回归后再测 Denial。** 验证 Mobile 会话、触控坐标与手势、硬件合成、锁屏及唤醒。双系统暂缓。
