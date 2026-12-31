# 小米 9 真机验证记录

[返回首页](../README.md) · [刷机教程](flash.md) · [启动与恢复](boot.md) · [设备配置](configuration.md)

记录包含 Linux 7.0 的早期验证和后续 Perpetua 7.3.7 的专项测试。测试机的 RTC 时间异常。2026-12-17 的早期 TTY 系统基于[构建 49858754080](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49858754080)和 UFS 修正，使用当时的整目录持久化配置。以下各节的结果只适用于所述构建和测试条件。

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

Generation 52 的 Linux 7.3.7 在原生 I²C（400 kHz）上绑定了 `2-0049` 的 `stmfts`，保留 GPIO12 硬件复位。驱动在释放复位后等待 ready 中断，超时会使探测失败。移除复位 GPIO 会让驱动在未收到 ready 时继续配置。另一台机器同时更换总线、移除复位 GPIO 并保持 AVDD 上电，无法据此区分总线、复位或供电故障。需要故障镜像的版本、运行 DTB 和探测日志，先区分探测失败与已注册但无坐标事件。

### PN553 NFC

[ARM64 候选](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/52946646374)启用了 I²C9 的 QUPv3 父节点和 GPI DMA。测试机沿用 Generation 52 的内核、initrd 和系统闭包，只替换测试启动项的 DTB（SHA-256：`ccceeeb03797ff359292d6b8274a9c930095e3fd19de4cbb1e15b50acc6ae85f`）。默认启动项未改。

运行设备树中两个节点均为 `okay`，`1-0028` 绑定 `nxp-nci_i2c`，`nfc0` 通过 Linux NFC Generic Netlink 完成上电初始化，协议掩码为 `0xfe`。5 秒轮询未发现目标；尚未读回实体标签的数据，也未验证冷启动或 Android 安全元件。

## 内核集成状态

IPA RX 边界检查、关机 SCM 路径、SPMI 唤醒中断、SMB5、NFC、红外和 Goodix `gfcep` 传输改动已合入 [Perpetua `cepheus`](https://github.com/Murkiness4095/linux-perpetua/tree/cepheus)。各候选的构建与实机结果不能替代合并后内核的回归。`gfcep` 传输尚未在真机验证，也不含录入和解锁。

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
| 音频、传感器 | 扬声器播放可用，内置麦克风受阻（见[音频与 SLIM 采集](#音频与-slim-采集)）。无视频节点，IIO 仅见 PMIC ADC。 |

### Wi-Fi 与重启回归

测试机用 [fork 内核](https://github.com/Murkiness4095/cepheus-linux/tree/f3ef4c677ab8aefbafb350e3f5dffbd530459037) 和本机原厂 `modem` 分区中的 `image/modem.mdt`、`image/wlanmdsp.mbn` 启动无线子系统。首次扫描发现 15 个 2.4 GHz 和 8 个 5 GHz 接入点。两个 5180 MHz 热点均在 802.11 认证阶段超时，其他 5 GHz 信道未测。驱动报告 MAC 地址无效并随机生成地址。

加入[声明式无线配置](configuration.md#wi-fi)后在手机上原生构建第 3 代 tmpfs 系统。独立测试启动项重启后，约第 22 秒 WCN3990 初始化完成，第 25 秒自动关联已保存的 2412 MHz 热点。默认路由经 `wlan0`，`curl --interface wlan0 https://nixos.org` 返回 HTTP 200。USB SSH 恢复，双栈防火墙仅在 `usb0` 放行 TCP 22。已将 `cepheus-wifi2.conf` 设为默认，保留第 2 代 `cepheus-tmpfs.conf` 回退。两次启动中分别观察到 4 个和 0 个残留触点。

2026-12-24 用 Linux 7.0.0-sm8150 #5 在信道 36 复测。连接 160 MHz 接入点时，WMI 返回认证帧发送状态 3，802.11 认证超时。同一台路由器提供 80 MHz 测试接入点后，手机完成 WPA2 关联和 DHCP，经 `wlan0` 连续 12 次 ping 网关均收到回复。驱动对米 9 的 WCN3990 公布最高 80 MHz，供 mac80211 在认证前为接入点选择带宽。[内核修复](https://github.com/Murkiness4095/cepheus-linux/pull/4)

Linux 7.3.7 的 [WCN3990 修复](https://github.com/Murkiness4095/linux-perpetua/pull/1)已在米 9 上用 [CI 构建](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/51969595290)的模块验证。手机两次在信道 36（5180 MHz）以 160 MHz 连接 `ImmortalWrt-5G`，均通过 DHCP 获取地址，网关 ping 均为 3/3。`bak-5G` 同样完成 160 MHz 关联和 WPA 密钥协商，但未获取 DHCP 地址。测试只替换运行中的 ath10k 模块，未验证重启；结束后恢复原模块和 2.4 GHz 连接。

同一系统通过 NetworkManager 在信道 1 和 36 分别启动 20 MHz WPA2 热点。两次测试中，客户端均通过 DHCP 获取地址，可以访问手机并通过手机转发到 USB 对端。

### 关机后自动重启

实机发起关机后曾自行重启。内核 [FastRPC 修复](https://github.com/Murkiness4095/cepheus-linux/commit/ef9299ace0dad3352691c087cc93965b15d8f275) 解决了关机释放缓冲区时的一次空指针异常，但没消除自动重启。诊断构建需要固定到包含该修复的内核版本。

一次强制关机进入了 `kernel_power_off()`，但没记录到从 `kernel_shutdown_prepare()` 返回。另一次持久日志最后写到 UFS 的 `0:0:0:49488`；该实验在逐设备关机路径里同步写盘，可能改变关机行为，不能据此判定是 UFS 回调卡住。

Linux 7.3.7 的日志确认 Denial 请求了 `poweroff`。重启后读取 PM8150：`PS_HOLD_RST_CTL` 为 `0x07`（硬复位），`POFF_REASON1` 为 `0x02`（`PS_HOLD`）。[原厂内核](https://github.com/LineageOS/android_kernel_xiaomi_sm8150/blob/lineage-24.0/drivers/power/reset/msm-poweroff.c)在释放 `PS_HOLD` 前将动作设为 `0x04`（关机）。候选内核在正常设备关机前设置该动作，不改 PSCI 或普通重启路径。需分别验证拔线关机、插电关机和正常重启。

若候选内核仍会重启，保留原启动项，从诊断启动项复测。将 `kernel.hung_task_timeout_secs` 设为 15、`kernel.hung_task_check_interval_secs` 设为 5，保持 `kernel.hung_task_panic=0`。重启后检查 `/sys/fs/pstore` 和 `/var/lib/systemd/pstore` 的 `console-ramoops-*`。没有栈不能排除阻塞：检测器只能在调度器仍工作时报告 D 状态任务，且复位可能清除 ramoops。需要逐设备日志时，在诊断启动项加 `initcall_debug loglevel=7`，不在关机回调里写盘。

### 音频服务注册

`f74b5c3` 上 ADSP 在运行，`apr_audio_svc` 已绑定 `qcom,apr`，但 `/sys/bus/aprbus/devices` 为空。`qcom_pd_mapper` 探测返回 `-16`。原内核中的 `qcom_pdm_add_domain` 已为所有域注册 `tms/servreg`，WLAN 域又显式注册了一次，命中重复检查并返回 `-EBUSY`。[补丁](https://github.com/Murkiness4095/cepheus-linux/commit/8748ee91adecfa801c67d8cb46c04597ae55a174)删除重复项，保留 SM8150 的全部 10 个不同服务与域组合。新内核实测出现 4 个 APR 服务和 `X9` 声卡，`MultiMedia1` 和 `MultiMedia2` 均有播放及录音设备。WCD934x 仍有中断和 efuse 告警。

### 音频与 SLIM 采集

2026-12-23 排查。扬声器正常；内置麦克风打不开。

- **扬声器**：`HiFi` UCM 配置生效时，CS35L41 功放按 UCM 序列配置，`内置音频 Internal Speaker` 播放正常。此前一次“没声音”是手工 drop-in 把 `ALSA_CONFIG_UCM2` 指到 `/tmp/ucm2-fix`，而 /tmp 在重启后清空，WirePlumber 拿不到 UCM，只剩 `pro-audio` profile，功放不再被配置。
- **TX 混音控件名**：q6routing 的 TX 混音器命名为 `<前端> Mixer <后端>`（`MultiMedia1 Mixer SLIMBUS_0_TX`），原 UCM 写成 RX 的命名格式（`SLIMBUS_0_TX Audio Mixer MultiMedia1`），该 cset 从未生效。[UCM 打包](../packages/alsa-ucm-cepheus.nix) 已修正。
- **麦克风受阻**：HiFi profile 探测时先后启动播放和采集，SLIM `TX0` 的 AFE 端口（`0x4001`）启动被 DSP 拒绝（`ADSP_EALREADY`），整个 HiFi profile 被判为不支持，采集 PCM 打不开。
  - 已排除：`hw:0,0`、`hw:0,1` 采集单独可打开；Android 侧没有在录音（`curActiveCount: 0`）；停掉 `droidloom-audio` 无效；重启后依旧；SLIM 总线中断正常计数、两个从设备已注册。
  - 同次启动中 WCD934x 打印了两次芯片 ID，第二次申请同一父 IRQ 返回 `-EBUSY`。测试内核修正了 SLIMbus probe 重复通知 `UP` 的路径，但尚未验证它是否也能恢复采集。验收时应检查多次冷启动的 IRQ 注册，并验证内置麦克风录音确实有信号、录音期间扬声器仍可播放；仅出现 ALSA PCM 节点不算通过。

当前手机上 `~/.config/systemd/user/wireplumber.service.d/ucm.conf` 指向一份去掉了麦克风设备的持久 UCM 副本，只为保住扬声器。采集问题在内核侧解决后应删除这个 drop-in，回到系统 UCM。

## 驱动状态总表

按设备树、内核配置和实机探测（2026-12-23）整理。“可用”指有实测证据，“部分”指能工作但有限制，“未支持”指没有节点或驱动未接通，“未验证”指驱动已编入但没有实机测试。

| 硬件 | 状态 | 说明 |
|---|---|---|
| CPU、内存、UFS 存储 | 可用 | 8 核在线，读写校验一致，首启扩容 |
| 显示屏（EA8076 DSI） | 可用 | 1080×2340，背光可调；Linux 7.3.7 真机当前模式为 60 Hz。LineageOS 米 9 面板配置为 60 Hz；[Android 90 Hz 超频](https://xdaforums.com/t/mod-overclock-your-screen-to-77hz-android-13-android-14.4615791/post-89878516)是社区报告，未在 Linux 上验证 |
| Adreno 640 GPU | 可用 | Mesa 离屏 OpenGL ES 3.2 通过；桌面合成未验证 |
| 触控（FTS521） | 部分 | 有多指事件；偶发残留触点待查 |
| 按键、电源键 | 可用 | 音量键、电源键、resin |
| USB（DWC3/NCM） | 可用 | USB 网络、SSH 多次重连；PD 角色切换未完整验证 |
| Wi-Fi（WCN3990 / ath10k） | 部分 | 2.4 GHz 和 5 GHz 160 MHz（信道 36）均通过 DHCP 与网关 ping；其他 5 GHz 信道未验证。见[无线实测](#wi-fi-与重启回归)。 |
| 蓝牙（WCN3990 / btqca） | 部分 | 当前系统日志显示控制器已加载 `qca/crbtfw21.tlv` 和 `qca/crnv21.bin`。已配对的 UGREEN HiTune T6 连接尝试超时，A2DP 和实际播放/路由仍未验证。 |
| 音频播放（CS35L41 扬声器） | 可用 | 见[音频与 SLIM 采集](#音频与-slim-采集) |
| 耳机/耳麦检测 | 部分 | 耳机插孔输入设备存在；输出通路未验证 |
| 音频采集（WCD9340 麦克风） | 未支持 | SLIM TX AFE 端口启动被 DSP 拒绝 |
| 有线充电（PM8150B） | 部分 | USB 充电时电量上升；Generation 52 的 USB 主机连接为 5 V Type-C。[固定档位 PD 的 SMB5 候选已通过 ARM64 构建](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/52948721590)，未上机验证协商和实际充电功率 |
| 无线充电（IDTP9220） | 未支持 | 旧内核有驱动；Generation 52 的 Linux 7.3.7 枚举了 `0-003b`，但未绑定驱动 |
| 电池电量计（QCOM FG） | 部分 | `qcom-battery` 可读；部分电池节点读取失败 |
| RTC | 部分 | RTC1 可定时唤醒；RTC0 读取失败，年份异常 |
| 休眠（s2idle） | 部分 | 能唤醒；日志有 I²C 超时 |
| 闪光灯（PM8150L） | 可用 | `white:flash` LED 存在 |
| 振动马达 | 未支持 | 没有对应的输入/触觉节点 |
| 姿态传感器（IMU/磁力计） | 未支持 | 设备树未接入；IIO 仅有 PMIC ADC |
| 相机（CAMSS） | 未支持 | 没有 video/media 节点；参见[传感器接入](#相机传感器接入) |
| NFC（NXP NCI） | 部分 | 候选 DTB 上控制器初始化通过，实体标签未验证。见 [PN553 NFC](#pn553-nfc) |
| 指纹（Goodix） | 未支持 | Generation 52 有 `/dev/tee_fp`，但不支持候选的 QSEECOM 传输接口。[TTY 候选已通过 ARM64 构建](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/52949619954)，尚未在真机验证 `gfcep` 传输。候选未接入兼容 `gfcep` 的指纹 worker，不能录入或解锁 |
| 红外发射 | 未验证 | [SPI1 `ir-spi` 候选已通过 ARM64 构建](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/52947644594)；尚未用实体接收器解码 |
| 蜂窝调制解调器（移动数据） | 未支持 | Qualcomm QMI 服务已可通过 QRTR 访问，但 SM8150 IPA 数据网口缺失，ModemManager 无法创建调制解调器 |
| 定位（GPS） | 部分 | 已在真机通过 QMI LOC 启停定位会话；卫星定位和桌面应用尚未验证 |
| 通知 | 可用 | Denial 实现 `org.freedesktop.Notifications`，capabilities 为 `actions body icon-static persistence` |
| 振动、接近传感器等 PMIC 外设 | 未验证 | 视具体节点而定 |

### 相机传感器接入

[LineageOS 设备源码](https://github.com/LineageOS/android_device_xiaomi_cepheus/blob/lineage-24.0/proprietary-files.txt)列出后置 IMX586、IMX481、S5K3M5 和前置 S5K3T1。[板级设备树](https://github.com/LineageOS/android_kernel_xiaomi_sm8150/blob/lineage-24.0/arch/arm64/boot/dts/qcom/xiaomi/overlay/cepheus/cepheus-sm8150-camera-sensor-mtp.dtsi)分别将这四路接到 CSIPHY 1、0、3、2。

[米 9 原厂模组参数](https://github.com/PixelOS-Devices-old/vendor_xiaomi_cepheus/tree/fifteen/proprietary/vendor/lib64/camera)中，三种 IMX481 模组均未覆盖 `sensorSlaveAddress`，默认写地址是 `0x34`，对应 Linux 的 7 位地址 `0x1a`。独立候选把 IMX481 接到 CCI0 master 0 和 CSIPHY0，使用 19.2 MHz MCLK、四路 D-PHY 和 4656×3496 RAW10。Denial Camera 通过系统 D-Bus 按需启动 Phonewave 的 braun 服务。尚未上机；验收须读回 `0x0481`，从 CAMSS 捕获实景帧，并在相机应用中预览及拍摄。IMX586、S5K3M5 和 S5K3T1 未接入此候选。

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
4. [ ] **恢复无线和音频。** 排查 5 GHz 认证超时和随机 MAC，验证更多信道。核实蓝牙固件版本后测配对。扬声器已通过，还需解决麦克风采集（SLIM TX AFE 端口）并测蓝牙音频。
5. [ ] **补齐外设测试。** 姿态传感器、相机、指纹、NFC、蜂窝、定位、OTG、快充、无线充电及续航均待验证。
6. [ ] **TTY 回归后再测 Denial。** 验证 Mobile 会话、触控坐标与手势、硬件合成、锁屏及唤醒。双系统暂缓。
