# 镜像构建与 CI 缓存

[返回首页](../README.md) · [实机启动条件](boot.md) · [设备端缓存配置](configuration.md#核对缓存命中)

## 构建和下载

[build 工作流](../.github/workflows/ci.yml) 使用 ARM64 runner。推送到 `main` 默认构建 TTY，仅改 Markdown 或 `examples/` 时跳过。手动运行可选择 `tty` 或 `denial`。两种镜像的并发组独立，`cancel-in-progress` 为 `false`。PR 只做检查。

```sh
gh workflow run ci.yml --ref main -f variant=tty
gh workflow run ci.yml --ref main -f variant=denial
```

从对应运行的 Artifacts 下载 `cepheus-tty` 或 `cepheus-denial`，解压后执行 `sha256sum -c SHA256SUMS`。`rootfs.img` 是 ext4 根文件系统，`esp.img` 包含 systemd-boot、内核、设备树和 initrd，`Image` 是单独留档的内核。请使用同一次构建的配套文件。Mu UEFI 单独取得，见[启动记录](boot.md)。

镜像默认用户名和密码均为 `cepheus`，手动触发时可覆盖。测试账号有免密 sudo。密码可能出现在 Nix store、构建缓存和镜像中，请勿传入个人密码。

## 缓存边界

[TTY 构建 49978286903](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49978286903) 已成功保存三组 GitHub Actions 缓存并发布镜像。新策略下的 Denial 发布步骤仍待远端验证。历史运行使用过全量 Cachix 上传，旧缓存不会因修改工作流而消失。

| 保存位置 | 内容与时机 |
| --- | --- |
| Cachix `nixos-cepheus` | 仅手动构建 Denial 时显式推送 `denial.path` 及必要的运行时依赖，并验证远端签名。只有发布步骤读取 `CACHIX_AUTH_TOKEN`。 |
| GitHub Actions Cache | 分三组保存内核与模块、启动模块与 initrd、NixOS 系统。每组完成后立即保存对应输出和运行时引用。 |
| GitHub Actions Artifacts | `esp.img`、`rootfs.img`、`Image` 和 `SHA256SUMS`。完整磁盘镜像不进入新的缓存。 |

[构建计划](../ci/plan.nix) 在编译前核对 initrd 驱动和内核配置。[缓存脚本](../ci/cache.sh) 用每组的完整输出路径计算键。[分阶段操作](../.github/actions/nix-stage/action.yml) 命中后导入归档并禁止本地重编。当前 TTY 和 Denial 的内核与 initrd 键相同，系统键不同。

失败后可以重跑同一提交的失败任务。未完成、保存失败或已被淘汰的阶段仍需重建，最终镜像每次重新打包。工作流变更后请从新提交启动，重跑旧提交仍会执行原上传规则。

## 本地检查与升级

```sh
nix flake check --no-build --all-systems
nix build --no-link .#checks.x86_64-linux.esp-layout
bash ci/test-cache.sh  # 需要 jq 和启用 nix-command 的 Nix
```

ESP 检查使用临时 FAT 文件系统和占位文件，只验证打包布局。缓存测试将样本导出并导入独立的本地 Nix store。两项都不要求连接手机。

内核补丁和 `cepheus/cepheus.config` 在 [cepheus-linux](https://github.com/Murkiness4095/cepheus-linux) 中维护。升级内核时，先修改 [flake.nix](../flake.nix) 固定的源码提交，再执行 `nix flake update cepheus-linux`。版本号来自源码 Makefile 和 `CONFIG_LOCALVERSION`。核对[固件路径补丁](https://github.com/Murkiness4095/cepheus-linux/commit/fa646601d7a8100dc58624af01d33096b5e1c077)、[早期固件列表](../packages/firmware-cepheus.nix) 和 `ci/plan.nix` 的驱动映射。保留可回退的启动项，再按[实机检查表](port-status.md) 验证。
