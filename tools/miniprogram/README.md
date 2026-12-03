# 小程序（微信）逆向工具

> 本目录二进制/依赖已被 `.gitignore` 忽略，只跟踪本文档；按下面步骤重装即可。

## 为什么需要专用工具

微信 PC 客户端 **4.0 起**改变落盘方式，老工具（wxappUnpacker / unveilr）在 **4.x 包上全部失效**：

1. 包体加密：`__APP__.wxapkg` 不再以 `0xBE` 开头，而是 ASCII `V1MMWX` 开头的加密容器
   （本机实测 `applet/publicLib/1681/publicLib.wxapkg` 头就是 `56 31 4d 4d 57 58` = `V1MMWX`）；
2. 分包拆分：业务代码按 `subPackages` 拆成 `_pages_<模块>_.wxapkg`，**按需下载**，只有真正跳到该分包页面才落盘。

## 已安装

| 工具 | 版本 | 用途 | 许可 |
|---|---|---|---|
| `wxapkg-v1mmwx/` | main (2026-11-16) | `V1MMWX` 容器解密 / 解包 / JS 模块切割，单文件纯 Python，只依赖 pycryptodome | MIT |
| `wedecode/` | 0.10.6 (npm) | 小程序源码还原（wxml/wxss/js/json）、可 `--unpack-only` 只解包，带 Web UI | GPL-3.0 |

两者互不依赖，建议 **先 v1mmwx 解密，再 wedecode 还原**；wedecode 也支持直接吃已解密的包。

## 安装（重装）

```powershell
# 1) V1MMWX 解密/解包（Python）
git clone --depth 1 https://github.com/zzz-zzz0910/wxapkg-v1mmwx tools/miniprogram/wxapkg-v1mmwx

# 2) wedecode（Node，可用仓库自带的便携 Node 24.23.0）
npm install --prefix tools/miniprogram/wedecode --no-audit --no-fund wedecode@0.10.6
```

## 包装脚本

| 命令 | 等价 |
|---|---|
| `tools\bin\wxapkg.bat <info\|decrypt\|unpack\|extract\|batch> ...` | `python tools\miniprogram\wxapkg-v1mmwx\wxapkg_v1mmwx.py ...` |
| `tools\bin\wedecode.bat <包路径> -o <输出目录>` | `node ...\wedecode\dist\wedecode.js ...` |

## 包在哪里

```
# Windows · 微信 4.x（本机实测路径）
%APPDATA%\Tencent\xwechat\radium\users\<userhash>\applet\
    packages\<appid>\<version>\__APP__.wxapkg      ← 主包
    packages\<appid>\<version>\_pages_*.wxapkg      ← 分包（用到才落盘）
    publicLib\<ver>\publicLib.wxapkg                ← 基础库（同样 V1MMWX 加密）
    codecache\<ver>\*.cachedata                     ← V8 字节码缓存（不含源码，仅作旁证）

# Android（需 root / adb）
/data/data/com.tencent.mm/MicroMsg/<hash>/appbrand/pkg/*.wxapkg
```

> `<appid>` = `wx` + 16 位十六进制，通常就是 `packages` 下的目录名，**解密必须要它**。路径里没有 appid（例如 `publicLib`）时两个工具都会拒解，这是设计如此。

## 典型流程

```bat
REM 1) 先看包：文件数 / JS 模块数 / 魔数（判断是不是 V1MMWX）
tools\bin\wxapkg.bat info  __APP__.wxapkg --appid wx0123456789abcdef

REM 2) 解密 + 解包
tools\bin\wxapkg.bat unpack __APP__.wxapkg --appid wx0123456789abcdef -o out\

REM 3) 索引坏掉时改为按 webpack define() 切模块
tools\bin\wxapkg.bat extract __APP__.wxapkg --appid wx0123456789abcdef -o mods\

REM 4) 还原工程目录（wxml/wxss/json）
tools\bin\wedecode.bat out\ --clear
```

拿到 JS 之后再进下一步分析：

- 反混淆 / AST 变换：`jshook` MCP（内含 webcrack、binaryen）
- 加密算法还原：`tools\common\venvs\reverse_py312`（pycryptodome、z3）
- 接口抓包重放：`tools\mitmproxy_capture`、`scripts/ctf-website/http_probe.py`

## 注意

- `publicLib.wxapkg` 是基础库，不是业务包；没有 appid 无法解密，只能当格式样本
- 分包必须**先在小程序里跳到对应页面**才会下载落盘，否则只有主包
- 部分小游戏用 Unity/WASM（`*.wasm` + `wasm.br`），需要走 WASM 反编译路线（jshook binaryen / REA wasm 适配器）
---

# WMPFWorkbench（微信小程序独立宿主 + 46 个 MCP 工具）

> 上游：https://github.com/yiyihuohuo/WMPFWorkbench-go · Apache-2.0 · Windows x64 only
> 本目录 154 MB 的 `wmpfgui.exe`/`wmpf-gui.exe` 不入库，按下面的步骤重装。

## 它补的是哪一环

`wxapkg-v1mmwx` / `wedecode` 只解决**静态**（拿到包 → 解密 → 还原代码）。动态那一环（启动、断点、看运行时值、改请求）原本只能靠 Frida 或抓包；这个工作台把 WMPF 运行时宿主化，让小程序**不启动微信**也能跑起来，并把这些能力开成 MCP。

## 安装

```powershell
# 1) 主程序（约 64 MB 压缩 / 154 MB 解压，不含运行时）
#    https://github.com/yiyihuohuo/WMPFWorkbench-go/releases/latest → WMPFWorkbench-go-<ver>-win-x64.zip
#    解压到 tools/miniprogram/wmpf/

# 2) 运行时（约 386 MB，必需；不随主仓库分发）
#    https://github.com/yiyihuohuo/WMPF-Runtime-5.10.7300.414
#    整目录放到 tools/miniprogram/wmpf/runtime/5.10.7300.414/
```

> 运行时版本**锁死**：`hostruntime/validate.go` 校验 `flue.dll`、`wmpf_host_export_x64.dll`、`libamssdk.dll`、`pcyyb_sdk_dll.dll`、`WeChatAppEx.exe` 五个文件的 SHA-256。实测微信桌面端 4.2.0.52 的这份是 **5/5 不匹配**，只有应用宝 PC 携带的 5.10.7300.414 能过校验。没有它：登录 / 搜索 / 启动 / CDP 全部不可用，但 `decrypt_wxapkg` 这类离线能力仍可试。

## 用法

```bat
:: GUI（扫码登录 → 搜索 → 启动 → DevTools）
tools\bin\wmpf.bat

:: 无界面 MCP（Streamable HTTP）
tools\bin\wmpf.bat -mcp http -mcp-port 18767
```

MCP 端点：`http://127.0.0.1:18767/mcp`（健康检查 `/console/health`），鉴权用
`Authorization: Bearer <tools/miniprogram/wmpf/data/desktop/config.json 里的 mcp_token>`。

## 1.0.7 实测的 46 个工具（默认全开）

| 组 | 工具 |
|---|---|
| CDP | `cdp_connect` `cdp_select` `cdp_evaluate` `cdp_send` `cdp_scripts` `cdp_events` `cdp.breakpoint` `cdp_local_targets` |
| 运行时 | `launch` `close_runtime` `runtime_status` `jump_mini_program` |
| 包 | `decrypt_wxapkg` `package.resolve` `export_mini_program` `export_status` `get_app_detail` `index` |
| 抓包 | `network` `netlog` `fetch` |
| 微信 API | `wxapi.capture` `wxapi.list` `wxapi.replay` `wxapi.delete` |
| 云函数 | `cloud_capture.install` `cloud_capture.list` `cloud_capture.replay` `cloud_capture.delete` |
| 注入 | `userscript.add` `userscript.enable` `userscript.disable` `userscript.reload` `userscript.list` `userscript.remove` |
| 路由/控制台 | `route.list` `route.navigate` `route.guard` `console.eval` `console.list` |
| 扫描 | `scan.run` `scan.rules` `scan.report` `extract_api_surface` |
| 账号 | `login_status` `search_mini_programs` |

## 风险提示（务必先读）

- 需要**扫码登录微信账号**，账号风险自负；登录态只存本机
- `export_mini_program` 走应用宝远端在线下载任意小程序包，属明确灰色地带
- 上游自述「仅供学习研究，腾讯要求即删」；本仓库只做本地归档，不转分发
- GUI 模式不要在自动化检查/无人值守场景里启动（会弹窗、会占单会话锁）
