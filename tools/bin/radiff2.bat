@echo off
setlocal
set "TOOL=%~dp0..\common\radare2\bin\radiff2.exe"
if not exist "%TOOL%" (
  echo radiff2 is not installed under tools\common\radare2\bin.
  exit /b 1
)
"%TOOL%" %*