@echo off
setlocal
for /f "delims=" %%I in ('dir /b /ad /o-n "%~dp0..\android\sdk\build-tools\*" 2^>nul') do if not defined BUILD_TOOLS set "BUILD_TOOLS=%%I"
if not defined BUILD_TOOLS (
  echo Android build-tools not found. Run scripts\android\install_build_tools.ps1.
  exit /b 1
)
call "%~dp0..\android\sdk\build-tools\%BUILD_TOOLS%\apksigner.bat" %*
exit /b %errorlevel%
