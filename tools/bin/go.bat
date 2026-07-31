@echo off
setlocal
set "TOOL=%~dp0..\common\go\bin\go.exe"
if not exist "%TOOL%" (
  echo Go is not installed. Run scripts\misc\install_optional_re_tools.ps1 -Go.
  exit /b 1
)
"%TOOL%" %*
