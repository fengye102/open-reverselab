@echo off
setlocal
set "TOOL=%~dp0..\common\radare2\bin\rahash2.exe"
if not exist "%TOOL%" (
  echo rahash2 is not installed under tools\common\radare2\bin.
  exit /b 1
)
"%TOOL%" %*