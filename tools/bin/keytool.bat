@echo off
setlocal
set "TOOL="
for /f "delims=" %%I in ('where keytool.exe 2^>nul') do if not defined TOOL set "TOOL=%%I"
if not defined TOOL (
  echo keytool.exe was not found on PATH. Install a JDK and expose its bin directory.
  exit /b 1
)
"%TOOL%" %*
