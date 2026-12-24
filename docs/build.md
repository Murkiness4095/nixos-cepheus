# 镜像构建与 CI 缓存

[返回首页](../README.md) · [实机启动条件](boot.md) · [设备端缓存配置](configuration.md#核对缓存命中)

## 构建和下载

[build 工作流](../.github/workflows/ci.yml) 使用 ARM64 runner。同仓库的非草稿 PR 通过 `images` 检查后，工作流按已检查的分支 SHA 请求 squash 合并，GitHub 执行分支保护检查。合并任务为该提交触发 `main` 的 TTY 构建，并在 Summary 记录链接。合并分支仍指向已检查的提交且没有其他 PR 以它为基底时会被清理。发布验证任务等待对应 SHA 的构建成功，并检查 TTY 镜像产物。重跑合并任务会复用对应提交已有的构建，在该构建失败或取消时重跑。

直接推送到 `main` 默认构建 TTY，仅改 Markdown 或 `examples/` 时跳过。手动运行可选择 `tty` 或 `denial`。构建 `denial` 时需通过 `[droidloom] 带 GApps`（`with_gapps`）或 `[droidloom] 不带 GApps`（`without_gapps`，默认）指定 Droidloom 是否包含 GApps。同一分支和镜像变体的构建依次运行。

```sh
gh workflow run ci.yml --ref main -f variant=tty
gh workflow run ci.yml --ref main -f variant=denial
gh workflow run ci.yml --ref main -f variant=denial -f with_gapps=true -f without_gapps=false
```

从对应运行的 Artifacts 下载 `cepheus-tty`、`cepheus-denial` 或 `cepheus-denial-gapps`，解压后执行 `sha256sum -c SHA256SUMS`。`rootfs.img` 是 ext4 根文件系统，`esp.img` 包含 systemd-boot、内核、设备树和 initrd，`Image` 是单独留档的内核。请使用同一次构建的配套文件。Mu UEFI 单独取得，见[启动记录](boot.md)。

镜像默认用户名和密码均为 `cepheus`，手动触发时可覆盖。测试账号有免密 sudo。密码可能出现在 Nix store、构建缓存和镜像中，请勿传入个人密码。

## 缓存边界

[TTY 构建 49978286903](https://github.com/Murkiness4095/nixos-cepheus/actions/runs/49978286903) 已成功保存三组 GitHub Actions 缓存并发布镜像。新策略下的 Denial 发布步骤仍待远端验证。历史运行使用过全量 Cachix 上传，旧缓存不会因修改工作流而消失；2026-12-21 起工作流不再上传系统闭包。

| 保存位置 | 内容与时机 |
| --- | --- |
| Cachix `nixos-cepheus` | `main` 构建发布内核、模块和 `cepheus-legacy-esp`，并验证远端签名。手动构建 Denial 时另发布 Denial 及所需服务。只给发布步骤提供 `CACHIX_AUTH_TOKEN`。 |
| GitHub Actions Cache | 分三组保存内核与模块、启动模块与 initrd、NixOS 系统。每组完成后立即保存对应输出和运行时引用。 |
| GitHub Actions Artifacts | `esp.img`、`rootfs.img`、`Image` 和 `SHA256SUMS`。完整磁盘镜像不进入新的缓存。 |

Cachix 保留已上传的旧路径，直到执行垃圾回收。回收前用 `cachix pin nixos-cepheus <path>` 固定在用的内核、模块、ESP 迁移工具和 Denial 路径。操作需要 `CACHIX_AUTH_TOKEN`。

[构建计划](../ci/plan.nix) 在编译前核对 initrd 驱动和内核配置。[缓存脚本](../ci/cache.sh) 用每组的完整输出路径计算键。[分阶段操作](../.github/actions/nix-stage/action.yml) 命中后导入归档并禁止本地重编。当前 TTY 和 Denial 的内核与 initrd 键相同，系统键不同。

失败后可以重跑同一提交的失败任务。未完成、保存失败或已被淘汰的阶段仍需重建，最终镜像每次重新打包。工作流变更后请从新提交启动，重跑旧提交仍会执行原上传规则。

## 本地检查

```sh
nix flake check --no-build --all-systems
nix build --no-link .#checks.x86_64-linux.esp-layout
bash ci/test-cache.sh  # 需要 jq 和启用 nix-command 的 Nix
```

ESP 检查使用临时 FAT 文件系统和占位文件，验证 ext4、tmpfs 启动项及旧版启动文件的迁移与冲突处理。缓存测试将样本导出并导入独立的本地 Nix store。两项都不要求连接手机。

## 内核维护与升级

[Murkiness4095/cepheus-linux](https://github.com/Murkiness4095/cepheus-linux) 从 [qianxiao1234/cepheus-linux 的 c64a93a](https://github.com/qianxiao1234/cepheus-linux/tree/c64a93adf665b1e66d33e7cca5dd458c563c9487) 分出。当前 [flake.nix](../flake.nix) 固定到 [f3ef4c6](https://github.com/Murkiness4095/cepheus-linux/tree/f3ef4c677ab8aefbafb350e3f5dffbd530459037)。向内核仓库推送提交不会自动改变镜像使用的源码。

| 修改内容 | 维护位置 |
| --- | --- |
| UFS 供电、触控引脚、GPU 和 ADSP 固件路径 | [米 9 设备树](https://github.com/Murkiness4095/cepheus-linux/blob/f3ef4c677ab8aefbafb350e3f5dffbd530459037/arch/arm64/boot/dts/qcom/sm8150-xiaomi-cepheus.dts) |
| 触点释放、服务域注册 | [FTS521](https://github.com/Murkiness4095/cepheus-linux/blob/f3ef4c677ab8aefbafb350e3f5dffbd530459037/drivers/input/touchscreen/fts521/fts.c)、[Qualcomm PD Mapper](https://github.com/Murkiness4095/cepheus-linux/blob/f3ef4c677ab8aefbafb350e3f5dffbd530459037/drivers/soc/qcom/qcom_pd_mapper.c) |
| 内核选项、模块和版本后缀 | [cepheus.config](https://github.com/Murkiness4095/cepheus-linux/blob/f3ef4c677ab8aefbafb350e3f5dffbd530459037/cepheus/cepheus.config) |
| 版本推导、内核构建、initrd 固件 | [kernel.nix](../modules/cepheus/kernel.nix)、[firmware-cepheus.nix](../packages/firmware-cepheus.nix) |

升级时先在内核仓库提交并推送修改。将 `flake.nix` 中 `cepheus-linux.url` 的归档地址改为新提交的完整 SHA，然后在本仓库执行以下命令。

```sh
nix flake update cepheus-linux
git diff -- flake.nix flake.lock
nix flake check --no-build --all-systems
```

版本号取自内核 `Makefile`，模块目录名还包含 `CONFIG_LOCALVERSION`。修改设备树中的固件名称时，同步检查 initrd 的文件列表。修改内核选项时，核对 [CI 驱动检查](../ci/plan.nix)。升级前保留可回退的启动项，再按[实机检查表](port-status.md)验证。

## Dependency updates

[Update Denial](../.github/workflows/update-denial.yml) polls every 15 minutes
and opens or refreshes one PR on `automation/update-denial` as soon as a new
numbered Denial release exists. A quiet poll only reads the release feed.
The PR updates the flake pin, `flake.lock`, and `packages/denial/release.json`,
and native ARM64 CI builds the Denial package on it. `ci/update-denial.py
--check` prints a newer tag without changing files; run it without arguments to
apply the update locally. If a relay already hears about releases, dispatch the
`denial-release` event to start the run immediately instead.

Nixpkgs is updated separately every Friday at 10:23 Singapore time (02:23 UTC)
by [Update nixpkgs](../.github/workflows/update-nixpkgs.yml). Each updater
preserves an existing PR on its own branch and supports manual dispatch on the
default branch.

Install the dependency update GitHub App on this repository with write access
to Contents and Pull requests. Set the Actions variable
`CEPHEUS_UPDATE_APP_CLIENT_ID` and secret `CEPHEUS_UPDATE_APP_PRIVATE_KEY`.
PRs opened with the app token trigger native ARM64 CI. The
[build workflow](../.github/workflows/ci.yml) merges them once the required
checks pass. Without the App, the updater only emits a warning.
