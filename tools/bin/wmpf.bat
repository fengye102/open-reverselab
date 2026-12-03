@echo off
setlocal
set "DIR=%~dp0..\miniprogram\wmpf"
set "EXE=%DIR%\wmpf-gui.exe"
if not exist "%EXE%" (
  echo WMPFWorkbench is not installed. See tools\miniprogram\README.md ^(release v1.0.7, about 154 MB^).
  exit /b 1
)
pushd "%DIR%"
"%EXE%" %*
set "RC=%errorlevel%"
popd
exit /b %RC%
