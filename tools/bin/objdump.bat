@echo off
setlocal
set "TOOL=%~dp0..\common\msys64\ucrt64\bin\objdump.exe"
if not exist "%TOOL%" (
  echo objdump is not installed at common\msys64\ucrt64\bin\objdump.exe.
  exit /b 1
)
"%TOOL%" %*