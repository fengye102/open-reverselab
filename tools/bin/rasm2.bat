@echo off
setlocal
set "TOOL=%~dp0..\common\radare2\bin\rasm2.exe"
if not exist "%TOOL%" (
  echo rasm2 is not installed under tools\common\radare2\bin.
  exit /b 1
)
"%TOOL%" %*