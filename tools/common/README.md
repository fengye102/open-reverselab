# Common Tools

跨平台/跨领域工具。

## 工具列表

| 工具 | 用途 | 安装说明 |
|---|---|---|
| Ghidra | NSA 开源反编译框架 | 见下方 |
| Apache Maven | Java 构建工具（Ghidra 脚本开发需要） | 见下方 |

## Ghidra

- 官网：https://ghidra-sre.org/
- 下载 `ghidra_*_PUBLIC_*.zip`
- 解压到 `tools/common/ghidra_*/`

## Apache Maven

- 官网：https://maven.apache.org/download.cgi
- 下载 `apache-maven-*-bin.zip`
- 解压到 `tools/common/apache-maven-*/`

## Python 虚拟环境

在 `tools/common/venvs/` 下为不同项目创建独立 venv：

```bash
python -m venv tools/common/venvs/android-frida
```

## 本地原生工具目录

- `msys64/`：D 盘便携 MSYS2、QEMU、GDB、binutils、radare2/WABT。
- `cargo/`：Rust 安装的逆向工具，例如 binwalk v3。
- `pwn/`：GEF、libc-database 等 Pwn 辅助仓库。

这些目录由 `scripts/misc/install_native_re_tools.ps1` 生成，只保存于本地，不提交第三方二进制或仓库。
