# nixos-cepheus

小米 9（Xiaomi Mi 9，代号 cepheus，Qualcomm SM8150）的标准 NixOS 移植。
启动链走 UEFI + systemd-boot，目标是支持标准 NixOS 世代菜单和滚动更新。

## 当前状态

- 默认构建 TTY 镜像。可手动构建 Denial Mobile 实验镜像，图形加速和触控待真机验证。
- 镜像全部由 GitHub Actions 构建，本地不构建镜像。
- TTY 和 Denial 统一在 ARM64 runner 上构建，共用 `nixos-cepheus` 二进制缓存。x86 交叉构建入口保留给独立测试。
- 硬件支持来自 Mu UEFI 固件和 SM8150 内核；WiFi、蓝牙、音频、摄像头等尚未在 NixOS 下验证。

## 前置条件

1. 解锁 bootloader。
2. 使用支持 Linux 的 cepheus Mu UEFI 固件，确认能进入启动菜单。
3. 分区为 ESP（FAT32）和 Linux 根分区（ext4）。默认按 GPT 分区标签识别：
   - ESP：`mindowsesp`
   - 根分区：`mindowswin`

   实际分区标签不同时，在主机配置中设置 `cepheus.espPartition` 和 `cepheus.rootPartition`，重新生成配套的根文件系统和 ESP。

## 构建

推送到 `main` 或手动触发 GitHub Actions（`workflow_dispatch` 可填镜像用户名和密码，默认都是 `cepheus`）。工作流 `build` 产出：

- `rootfs.img`：NixOS ext4 根文件系统，首次启动自动扩容。
- `esp.img`：FAT32 ESP，含 systemd-boot、内核、配套 DTB 和 initrd。
- `Image`：内核镜像，单独留档。
- `SHA256SUMS`：校验和。

### 单独构建 Denial Mobile

`main` 推送默认构建 `cepheus-tty`，仅修改文档或 `examples/` 时跳过。PR 只做求值和模拟 ESP 测试，不使用缓存写入凭据。手动运行 `build` 时选择 `variant=denial`，使用 ARM64 runner 原生构建 `cepheus-denial`。两种镜像按分支和类型分组，运行中的任务不会被新任务取消。

首次测试时，把包含新工作流的提交推到独立分支，再从该分支手动触发：

```bash
git push origin HEAD:refs/heads/ci/denial
gh workflow run ci.yml --ref ci/denial -f variant=denial
```

工作流合入 `main` 后，可直接运行 `gh workflow run ci.yml --ref main -f variant=denial`。
镜像密码会出现在 Nix store 和公开缓存中，请仅使用测试密码。

### CI 缓存与失败重试

仓库 Secret `CACHIX_AUTH_TOKEN` 需要有目标缓存的写权限。可选变量 `CACHIX_CACHE_NAME` 默认为 `nixos-cepheus`。正式构建通过检查后会生成本次运行独有的小文件，要求 Cachix 守护进程上传，再从远端下载并校验签名。令牌缺失、缓存不可写或读回失败时，在编译内核前停止。

`ci/plan.nix` 先求值本次镜像的全部产物，并核对 initrd 驱动和内核配置。更新驱动时一起检查驱动名到 Kconfig 的映射。`ci/cache.sh` 依次处理内核与模块、模块依赖、initrd、可选 Denial、系统、ESP、根文件系统。后台持续上传已完成的依赖，每阶段结束时检查远端签名，必要时显式推送。Actions Summary 中 `restored` 表示缓存命中，`published` 表示本阶段补齐缓存。

- 临时网络故障或 runner 中断后，在 Actions 里重跑失败任务。若改了代码或工作流，需对新提交发起构建，重跑旧任务仍使用旧提交。
- 重试会重新求值并检查存储路径。命中时禁止本地重编，服务异常时停止，只有明确返回 404 才按缺失处理。尽量保留同一 `flake.lock`、镜像类型和账号参数。
- 缓存单位是完整的 Nix 输出。编译中断的单个包、还没上传的结果、已被清理的路径以及输入变化产生的新路径仍需构建。缓存不保存编译器进度或 runner 工作目录。

### 设备端个人配置

从 [minimal](examples/minimal/) 或 [flake-parts](examples/flake-parts/) 任选一份复制到个人配置仓库。两者都提供 `.#cepheus` 命令行系统，继承相同的内核、设备树和固件。首次使用前确认已有账号和密码。

### 可选的 tmpfs 根目录

默认使用 ext4。已启动过的系统可将 [tmpfs-root.nix](examples/tmpfs-root.nix) 复制到个人配置，在 NixOS 模块中添加 `imports = [ ./tmpfs-root.nix ];`，或直接设置 `cepheus.rootfs.tmpfsRoot.enable = true;`。根目录上限为内存的 25%，按需分配。

原 ext4 分区挂到 `/sysroot-storage`，沿用 `cepheus.rootPartition` 和自动扩容。`/nix`、`/etc`、`/var/lib` 和 `/home` 直接绑定原目录，账号、SSH 密钥和用户文件继续保留。`/boot/efi` 仍单独挂载 ESP。`/root`、`/var/log` 等未持久化目录的新内容会在重启后丢失。设置 `cepheus.rootfs.tmpfsRoot.persistHome = false;` 后，`/home` 也会随重启清空，原文件仍在 `/sysroot-storage/home`。

先确认上述源目录存在。使用 `nixos-rebuild boot --flake .#cepheus` 生成新世代，检查启动项使用适配本机的设备树并保留旧 ext4 启动项，再重启。用 `findmnt -M /` 和 `findmnt -M /nix` 确认分别为 tmpfs 和 ext4。回退时选择旧世代，或关闭选项后重新构建并重启。

### 在设备配置中启用 Denial

将本仓库作为 flake 输入 `cepheus`，在设备的 NixOS 模块中导入：

```nix
{ inputs, ... }:
{
  imports = [ inputs.cepheus.nixosModules.denial ];
  programs.denial.enable = true;
}
```

模块设置 Mobile 模式和 `nixos-cepheus` 缓存，保留设备已有的登录管理器。镜像另用 greetd 启动锁屏会话。首次重建前若尚未启用缓存，先执行 `sudo cachix use nixos-cepheus`。与 CI 使用相同的锁定版本可提高缓存命中率。

### 本地检查

```bash
nix fmt -- $(git ls-files '*.nix')
nix flake check --no-build --all-systems
nix build --no-link .#checks.x86_64-linux.esp-layout
```

最后一项用临时 FAT 文件系统和占位文件测试两条启动项，不构建手机系统。

## 刷入与首次启动

先备份原 ESP 和重要数据，核对 GPT 分区标签及容量。把同一次构建的 `rootfs.img` 和 `esp.img` 分别写入预留的 Linux 根分区和 ESP。镜像会覆盖对应分区的全部内容。不要把 `esp.img` 写入存放 Mu UEFI 的 Android boot 分区。

systemd-boot 的菜单默认显示 3 秒。`kernel DTB` 加载内核自带的小米 9 设备树，`UEFI DTB` 使用固件传入的设备树，供启动异常时手动对照。两项共用同一个内核和 initrd。回退项属于初始镜像，系统更新后请核对可用世代。

首次启动时 ext4 会扩展到根分区边界，GPT 保持原样。`cepheus-register.service` 从 `/nix-path-registration` 导入 Nix store 数据并建立首个系统世代。后续重建需要自己的 NixOS 配置。

## USB 调试

两个测试镜像均启用 `cepheus.usbNetwork.enable`。系统进入用户空间并识别 USB 控制器后，手机通过 NCM 给电脑分配 `172.16.42.0/24` 内的地址，保留电脑原有的默认路由和 DNS。此通道不覆盖内核和 initrd 阶段。

```bash
ssh cepheus@172.16.42.1
```

默认用户名和测试密码均为 `cepheus`。TTY 镜像自动登录，Denial 镜像由 greetd 启动锁屏会话。测试用户有免密 sudo 权限，防火墙仅在 `usb0` 上开放 SSH。请只连接可信电脑，首次登录后修改密码。

### 真机验收

```bash
findmnt -no SOURCE,FSTYPE,SIZE /
lsblk -o NAME,PARTLABEL,SIZE,FSTYPE
systemctl status cepheus-register.service 'cepheus-ncm@*' --no-pager
readlink -f /nix/var/nix/profiles/system
journalctl -b -k | grep -Ei 'firmware|adreno|msm|fts|adsp|ath10k|bluetooth'
ls /dev/dri
nmcli device
```

分别冷启动两个菜单项，记录镜像校验和与日志。Denial 还需实测触摸、硬件渲染、亮度、播放和录音。Ubuntu UCM 的麦克风路由使用 `SLIMBUS_5_TX`，当前内核 DTS 使用 `SLIMBUS_0_TX`，需要根据实际声卡控件核对。蓝牙默认不开机上电。传感器、自动旋转和休眠恢复尚未完成适配。

## 仓库结构

| 路径 | 职责 |
| --- | --- |
| `flake.nix`、`ci/` | 固定输入、组合镜像、测试 ESP |
| `hosts/cepheus/` | 测试账号、网络策略、交叉构建和桌面登录 |
| `modules/cepheus/kernel.nix`、`boot.nix` | 内核配置、设备树、分区和启动参数 |
| `modules/cepheus/images.nix`、`make-esp.sh` | ext4、ESP 和首次启动注册 |
| `modules/cepheus/firmware.nix`、`audio.nix`、`usb-network.nix` | 固件、实验性音频和 USB 调试 |
| `packages/` | 从锁定的 `cepheus-support` 提取设备固件和 ALSA UCM2 配置 |
| `modules/denial.nix` | Mobile 会话和项目缓存 |

外部配置可分别导入 `nixosModules.cepheus` 和 `nixosModules.denial`。硬件模块不创建测试账号。`cepheus.usbNetwork.enable` 和 `cepheus.audio.enable` 默认关闭，仓库测试镜像按需启用。

内核来自 `qianxiao1234/cepheus-linux`。升级时先修改 `flake.nix` 中固定的提交，再运行 `nix flake update cepheus-linux`，版本号和 localversion 从源码推导。核对 `firmware-paths.patch` 是否仍需要，确认设备树引用的固件与 initrd 一致。

## 许可

仓库自有代码使用 MIT 许可，详见 `LICENSE`。内核、设备固件和 UCM 配置保留各自的许可。`cepheus-support` 来自 `Murkiness4095/linux-xiaomi-cepheus-uefi`，公开发布镜像或推送缓存前需核实所含固件的再分发授权。
