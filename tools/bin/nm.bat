@echo off
setlocal
set "TOOL=%~dp0..\common\msys64\ucrt64\bin\nm.exe"
if not exist "%TOOL%" (
  echo nm is not installed at common\msys64\ucrt64\bin\nm.exe.
  exit /b 1
)
"%TOOL%" %*