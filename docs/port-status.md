# 小米 9 真机验证记录

[返回首页](../README.md) · [启动与恢复](boot.md) · [设备配置](configuration.md)

2026-12-17，按维护电脑时间记录。测试机的 RTC 时间异常。系统基于 [TTY 构建 49858754080](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49858754080) 和实机 UFS 修正，随后加入 [tmpfs 配置](../examples/tmpfs-root.nix)。[Denial 构建 49863924441](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49863924441) 成功，以下硬件结果均来自 TTY。

下文的构建编号和 `f74b5c3` 等提交属于 `nixos-cepheus`。迁移到[独立内核仓库](https://github.com/Murkiness4095/cepheus-linux) 后，驱动和设备树链接指向对应的内核提交。实测结果以各段记录的构建与启动方式为准。

## 启动与存储

- 使用 Project Aloha 2412.74 的 Mu UEFI，系统为 NixOS 27.05、Linux 7.0.0-sm8150。持久写入 `boot` 后，Fastboot 重启和 NixOS 普通重启均进入 TTY。[分区、设备树和引导校验记录](boot.md)列出了与原始 CI 镜像的差异。
- 第 1 代使用 ext4，首启扩容至 108.88 GiB。第 2 代使用 tmpfs，原分区挂载到 `/sysroot-storage`。重启前在 `/` 和用户家目录写入测试文件，重启后仅家目录文件保留，机器 ID 和 SSH 主机公钥校验通过。
- [实机截图](cepheus-tmpfs-landscape.png)显示 tmpfs 上限 1.79 GiB，当时占用 16.02 MiB。`/nix`、`/etc`、`/var/lib` 和 `/home` 均由 ext4 提供。

## TTY 增量回归

[构建 49978953224](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49978953224)（`f74b5c3`）的压缩包和三份产物均通过 SHA-256 校验。ESP 离线检查确认 FAT32 逻辑扇区和簇均为 4096 字节，只有 `nixos.conf`。测试机沿用原 ESP 和数据分区，导入该构建的内核及模块，在手机上重新生成 tmpfs initrd。使用构建中的 `cepheus.dtb` 启动后，`/sysroot-storage` 挂载自 `/dev/sda32`，USB SSH 恢复。重启后根目录标记消失，家目录标记仍在，机器 ID 和 SSH 主机公钥未变。

### FTS521 触控

同一内核下，原设备树使用 `active` 和 `suspend`，驱动查找 `default` 和 `sleep` 失败。GPIO122 下拉，4 秒内中断从 35,025 增至 42,644。仅[修正状态名称](https://github.com/Murkiness4095/cepheus-linux/commit/25aed098e6bc851e3c4a472a5ed23f282720000b)后，GPIO122 上拉，空闲时为高电平。滑动测试记录到 25 次触点建立、25 次释放和 1,178 条坐标事件。松手后连续 90 秒中断计数停在 332，唤醒源不再持续活跃。

这次测试中所有多点触控槽均已释放，但 `EVIOCGKEY` 仍显示 `BTN_TOUCH` 按下。[驱动补丁](https://github.com/Murkiness4095/cepheus-linux/commit/d9253a2d215d8885ca239570b6f080d3a442487c)按实际接触的触点集合更新按键状态。

[构建 49988238242](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49988238242) 的内核和设备树配合本机 tmpfs initrd 启动后，曾有 8 个触点不释放。I²C 跟踪显示芯片软复位后重新上报了相同位置的触点。手机平放后再次复位，默认扫描模式下双指滑动产生 852 条坐标事件，峰值 2 个触点，松手后 10 个槽均为空，`BTN_TOUCH` 从 1 回到 0。异常触点的成因待查。

## 真机验证范围

| 功能 | 结果与限制 |
|---|---|
| CPU、存储 | 8 核在线，32 MiB 随机文件落盘、直接读回校验一致。系统 store 路径验证通过。 |
| 显示、按键 | DSI 1080×2340，背光可调，音量加减有事件。 |
| GPU | 普通用户以 Mesa 26.3.2 离屏运行 OpenGL ES 3.2，渲染器 FD640，三色读回和三角形像素校验通过。测试依赖单独导入，未验证桌面合成。 |
| USB 网络 | NCM、DHCP、SSH 多次重连通过，测试期间收发错误计数为零。 |
| 触控 | 有多指事件。唤醒后记录到 24 次按下和 660 条坐标事件。引脚修正后的结果见上文。 |
| 休眠、时钟 | RTC1 闹钟唤醒 s2idle 成功一次，SSH 恢复。存在 GENI I²C、GPI 超时和无线充电驱动挂起期间访问异常。RTC0 读取失败，RTC1 年份为 1972。 |
| 电源、蓝牙 | USB 充电期间电量上升，部分电池节点读取失败。蓝牙可上电，扫描发现 4 台设备，已关回。仍报缺 `qca/crbtfw01.tlv`。 |
| Wi-Fi | 普通用户有 NetworkManager 管理权限。启动 modem 后出现 `wlan0`，2.4 GHz 联网通过，5180 MHz 认证超时。 |
| 音频、传感器 | ALSA 已识别 X9，播放和录音未测。无视频节点，IIO 仅见 PMIC ADC。 |

### Wi-Fi 与重启回归

测试机用 [fork 内核](https://github.com/Murkiness4095/cepheus-linux/tree/f3ef4c677ab8aefbafb350e3f5dffbd530459037) 和本机原厂 `modem` 分区中的 `image/modem.mdt`、`image/wlanmdsp.mbn` 启动无线子系统。首次扫描发现 15 个 2.4 GHz 和 8 个 5 GHz 接入点。两个 5180 MHz 热点均在 802.11 认证阶段超时，其他 5 GHz 信道未测。驱动报告 MAC 地址无效并随机生成地址。

加入[声明式无线配置](configuration.md#wi-fi)后在手机上原生构建第 3 代 tmpfs 系统。独立测试启动项重启后，约第 22 秒 WCN3990 初始化完成，第 25 秒自动关联已保存的 2412 MHz 热点。默认路由经 `wlan0`，`curl --interface wlan0 https://nixos.org` 返回 HTTP 200。USB SSH 恢复，双栈防火墙仅在 `usb0` 放行 TCP 22。已将 `cepheus-wifi2.conf` 设为默认，保留第 2 代 `cepheus-tmpfs.conf` 回退。两次启动中分别观察到 4 个和 0 个残留触点。

### 音频服务注册

`f74b5c3` 上 ADSP 在运行，`apr_audio_svc` 已绑定 `qcom,apr`，但 `/sys/bus/aprbus/devices` 为空。`qcom_pd_mapper` 探测返回 `-16`。原内核中的 `qcom_pdm_add_domain` 已为所有域注册 `tms/servreg`，WLAN 域又显式注册了一次，命中重复检查并返回 `-EBUSY`。[补丁](https://github.com/Murkiness4095/cepheus-linux/commit/8748ee91adecfa801c67d8cb46c04597ae55a174)删除重复项，保留 SM8150 的全部 10 个不同服务与域组合。新内核实测出现 4 个 APR 服务和 `X9` 声卡，`MultiMedia1` 和 `MultiMedia2` 均有播放及录音设备。WCD934x 仍有中断和 efuse 告警。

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

`f74b5c3` 的 `xt_pkttype` 已在两次启动中自动加载。`firewall.service` 无临时覆盖，IPv4 和 IPv6 的 INPUT 链均进入 `nixos-fw`，两套规则均只对 `usb0` 放行入站 TCP 22。旧内核缺少该模块。

## 后续验收顺序

1. [ ] **验证整套镜像。** 保留现有 ESP 和系统世代，单独验证新 ESP、ext4 首启、拔线冷启动和进入橙狐。
2. [x] **验证双栈防火墙自动启动。** 已核对模块、规则与 USB SSH。
3. [ ] **复测触控和休眠。** 跟踪启动时的残留触点，复测挂起、唤醒、触控、USB 恢复及待机耗电。
4. [ ] **恢复无线和音频。** 排查 5 GHz 认证超时和随机 MAC，验证更多信道。核实蓝牙固件版本后测配对。核对音频路由后再测扬声器、麦克风和蓝牙音频。
5. [ ] **补齐外设测试。** 姿态传感器、相机、指纹、蜂窝、定位、OTG、快充、无线充电及续航均待验证。
6. [ ] **TTY 回归后再测 Denial。** 验证 Mobile 会话、触控坐标与手势、硬件合成、锁屏及唤醒。双系统暂缓。
