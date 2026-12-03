@echo off
setlocal
set "ROOT=%~dp0..\.."
set "TOOL=%ROOT%\tools\miniprogram\wedecode\node_modules\wedecode\dist\wedecode.js"
if exist "%ROOT%\.reverselab-local\node\v24.23.0\node.exe" (
  set "NODE=%ROOT%\.reverselab-local\node\v24.23.0\node.exe"
) else (
  set "NODE=node"
)
if not exist "%TOOL%" (
  echo wedecode is not installed: tools\miniprogram\wedecode
  exit /b 1
)
"%NODE%" "%TOOL%" %*
exit /b %errorlevel%
