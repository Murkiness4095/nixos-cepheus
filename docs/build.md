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

`main` 的 `cepheus-linux` 输入跟踪 [linux-perpetua 的 `cepheus` 分支](https://github.com/Murkiness4095/linux-perpetua/tree/cepheus)，实际构建使用 `flake.lock` 中的提交。内核 PR 合并不会自动换掉这个提交。米 9 的配置片段在 `devices/cepheus/kernel.config`，设备树由 systemd-boot 加载。旧配置保留在 [`archive/linux-7.0`](https://github.com/Murkiness4095/nixos-cepheus/tree/archive/linux-7.0) 标签，不再维护。

升级时先推送内核修改，再在移植仓库更新并提交锁文件：

```sh
nix flake update cepheus-linux
git diff -- flake.lock
nix flake check --no-build --all-systems
```

版本号取自内核 `Makefile`，模块目录名还包含 `CONFIG_LOCALVERSION`。修改设备树中的固件名称时，同步检查 initrd 的文件列表。修改内核选项时，核对 [CI 驱动检查](../ci/plan.nix)。升级前保留可回退的启动项，再按[实机检查表](port-status.md)验证。

## Dependency updates

[Update Denial](../.github/workflows/update-denial.yml) polls every 15 minutes
and opens or refreshes one PR on `automation/update-denial` when the numbered
release or official ARM64 app index changes. The release update refreshes the
flake pin, `flake.lock`, and `packages/denial/release.json`; the app update
refreshes `packages/denial/apps.json` independently, including `calls-manager`.
The package repository
can remove old archives, so refresh the manifest before retrying a Denial
image that fails with an app archive HTTP 404. Dispatch a `denial` image build
on the updated ref to verify the full app closure; the default PR image is TTY.
`ci/update-denial.py --check` prints a newer tag without changing files. The
`denial-release` event can start the updater immediately.

Nixpkgs is updated separately every Friday at 10:23 Singapore time (02:23 UTC)
by [Update nixpkgs](../.github/workflows/update-nixpkgs.yml). Each updater
preserves an existing PR on its own branch and supports manual dispatch on the
default branch.

Install the dependency update GitHub App on this repository with write access
to Contents and Pull requests. Set the Actions variable
`CEPHEUS_UPDATE_APP_ID` and secret `CEPHEUS_UPDATE_APP_PRIVATE_KEY`.
PRs opened with the app token trigger native ARM64 CI. The
[build workflow](../.github/workflows/ci.yml) merges them once the required
checks pass. Without the App, the updater only emits a warning.
