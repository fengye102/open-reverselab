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
