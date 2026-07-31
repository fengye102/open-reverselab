@echo off
setlocal
set "TOOL=%~dp0..\windows\ILSpyCmd\ilspycmd.exe"
if not exist "%TOOL%" (
  echo ilspycmd is not installed. Run scripts\misc\install_optional_re_tools.ps1 -DotNet.
  exit /b 1
)
"%TOOL%" %*
