@echo off
setlocal
set "TOOL=%~dp0..\common\radare2\bin\r2pm.exe"
if not exist "%TOOL%" (
  echo r2pm is not installed under tools\common\radare2\bin.
  exit /b 1
)
"%TOOL%" %*