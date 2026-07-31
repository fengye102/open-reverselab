# Mobile Frida Tools

Frida 移动端辅助脚本和工具。

## 依赖

- Frida：https://frida.re/docs/installation/
- Frida Server（Android）：https://github.com/frida/frida/releases

## 安装

```powershell
pip install frida-tools
& scripts/android/install_frida_server.ps1 -Arch android-x86_64 -DownloadOnly
& scripts/android/install_frida_server.ps1 -Arch android-arm64 -DownloadOnly
```

Frida Client 与 Server 必须使用相同版本。仓库默认缓存 `android-x86_64` 与
`android-arm64`；其他架构可通过 `-Arch android-arm` 或
`-Arch android-x86` 按需下载。

部署时去掉 `-DownloadOnly`，并通过 `-Serial` 指定已授权设备：

```powershell
& scripts/android/install_frida_server.ps1 -Arch android-arm64 -Serial <device-serial>
```
