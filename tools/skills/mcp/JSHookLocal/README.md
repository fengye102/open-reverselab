# JSHookMCP

项目使用审计 manifest 固定的 `@jshookmcp/jshook@0.3.4`，不再克隆旧的
`wuji1/jshook-reverse-tool`。

```powershell
# 仅查看计划
.\scripts\misc\install_optional_re_tools.ps1 -JavaScript -Plan

# 安装固定版本到 .reverselab-local/jshook，并填充项目 npm cache
.\scripts\misc\install_optional_re_tools.ps1 -JavaScript
```

`.mcp.json` 使用 `node` 直接启动仓库本地的 `dist/index.mjs`，避免每次启动
Codex 时由 `npx` 重建临时安装或隐式联网。
上游说明：[vmoranv/jshookmcp](https://github.com/vmoranv/jshookmcp)。
