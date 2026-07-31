# GhidraMCP

第三方源码安装到 `upstream/`，避免覆盖本仓库的安装说明：

```powershell
git clone https://github.com/LaurieWired/GhidraMCP.git tools/skills/mcp/GhidraMCP/upstream
git -C tools/skills/mcp/GhidraMCP/upstream checkout 27f316f80139e2d5dec882519a1bdf4aa46ac04c
git -C tools/skills/mcp/GhidraMCP/upstream apply ../patches/0001-ghidra-12.1.2-loopback.patch
git -C tools/skills/mcp/GhidraMCP/upstream apply ../patches/0002-bridge-stdlib-http.patch
```

安装前必须审计 Python bridge、Java plugin 和依赖。Java HTTP server 必须只绑定
loopback，不能使用无地址限制的 `new InetSocketAddress(port)`。

当前 Ghidra 是 12.1.2，插件必须使用该版本的 Ghidra JAR 重新构建。构建后将
`GhidraMCP/` 扩展目录放入当前 Ghidra 的 `Ghidra/Extensions/`，然后在 GUI 的
`File -> Configure -> Developer` 中启用插件。MCP bridge 默认连接
`http://127.0.0.1:8080/`。

补丁同时清空旧格式的 `Module.manifest`。Ghidra 12.1.2 不接受其中的
`GHIDRA_MODULE_NAME=...` 和 `GHIDRA_MODULE_DESC=...` 字段；名称和描述由
`extension.properties` 提供。

第二个补丁使用 Python 标准库 `urllib` 替代 `requests`，使 MCP bridge 可以直接
复用 ReverseLabToolsMCP 的现有环境，不需要在每次启动时解析额外依赖。

构建前必须将当前 Ghidra 12.1.2 的 8 个编译期 JAR 复制到 `upstream/lib/`：

```powershell
$ghidra = "tools/common/ghidra_12.1.2_PUBLIC_20260605/ghidra_12.1.2_PUBLIC/Ghidra"
$lib = "tools/skills/mcp/GhidraMCP/upstream/lib"
New-Item -ItemType Directory -Force -Path $lib | Out-Null
Copy-Item "$ghidra/Features/Base/lib/Base.jar" $lib
Copy-Item "$ghidra/Features/Decompiler/lib/Decompiler.jar" $lib
Copy-Item "$ghidra/Framework/Docking/lib/Docking.jar" $lib
Copy-Item "$ghidra/Framework/Generic/lib/Generic.jar" $lib
Copy-Item "$ghidra/Framework/Project/lib/Project.jar" $lib
Copy-Item "$ghidra/Framework/SoftwareModeling/lib/SoftwareModeling.jar" $lib
Copy-Item "$ghidra/Framework/Utility/lib/Utility.jar" $lib
Copy-Item "$ghidra/Framework/Gui/lib/Gui.jar" $lib
```

```powershell
mvn -f tools/skills/mcp/GhidraMCP/upstream/pom.xml clean package
Expand-Archive `
  -LiteralPath tools/skills/mcp/GhidraMCP/upstream/target/GhidraMCP-1.0-SNAPSHOT.zip `
  -DestinationPath tools/common/ghidra_12.1.2_PUBLIC_20260605/ghidra_12.1.2_PUBLIC/Ghidra/Extensions `
  -Force
```

上游来源：[LaurieWired/GhidraMCP](https://github.com/LaurieWired/GhidraMCP)
