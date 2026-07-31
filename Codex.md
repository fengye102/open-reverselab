# Codex 工作规则

## 目标

维护可迁移、可验证的本地逆向工程工作台。工具是否可用必须由真实路径或安全探测证明，不能只依据文档声明。

## 规则优先级

1. 本文件定义 Codex 在仓库内的工作规范。
2. `AGENTS.md` 定义逆向分析与安全边界。
3. 各 board 的 `AI-USAGE.md` / `README.md` 定义具体工作流。
4. 若规则冲突，先更新规则文档，再修改实现。

## 目录与命名

- `tools/`：第三方工具、包装器和工具注册表。
- `scripts/`：可审查的自动化脚本；共享逻辑放 Python/PowerShell，包装器只负责定位并转发参数。
- `tests/`：自动测试，命名为 `test_<feature>.py`。
- `samples/`、`cases/`、`exports/`、`reports/`：本地目标、证据和生成物，不得包含在公开提交中。
- 新文件使用小写 `snake_case`；已有第三方工具目录名保持上游命名。

## 工具路径

- `tools/ai-tool-registry.json` 是工具元数据的唯一注册源。
- 仓库内包装器必须从自身位置推导仓库根目录，禁止写死盘符、用户名或绝对仓库路径。
- PATH 只用于系统级工具；仓库内工具必须使用相对仓库根目录的路径。
- GUI 工具只做文件存在性检查，除非用户明确要求，不自动启动。
- 同一工具的 GUI 与 CLI 必须使用不同注册项和包装器；供脚本调用的入口必须标记为 `launch_mode: cli`、`ai_callable: true` 并通过无弹窗命令探测。
- 工具索引是探测结果，不是安装声明；缺失、失败、超时必须如实记录。

## 修改与验证

- 保留用户现有改动和未跟踪文件，不覆盖、不清理。
- 修改注册表或包装器后，必须运行无弹窗工具检查和相关测试。
- 提交前运行 `python scripts/misc/public_release_check.py`，禁止提交用户绝对路径、凭据、样本、case 或日志。
- 临时文件放 `tmp/`；验证结束后只清理由本次任务创建且可确认安全删除的临时文件。

## 清理策略

- `tmp/` 中本任务创建的临时文件在验证完成后清理。
- `exports/`、`reports/`、`cases/` 和第三方工具目录不自动清理。
- 不删除未知来源文件；需要批量迁移或删除时先列出精确目标。
## Applications

- `apps/` contains first-party interactive applications. Every application must define its own `Codex.md` before implementation files are added.
- Application source must call repository wrappers or audited scripts for tool execution. It must not duplicate third-party tool discovery or hard-code machine paths.
- Generated sessions, samples, logs, exports, and credentials stay outside tracked application source and follow the repository cleanup rules.
- `apps/android_reverse_workbench/` is the native Rust desktop workbench for Android APK static analysis, device inspection, Frida sessions, and rebuild/sign/install workflows.
