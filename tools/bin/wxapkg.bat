@echo off
setlocal
set "ROOT=%~dp0..\.."
set "PY=%ROOT%\tools\common\venvs\reverse_py312\Scripts\python.exe"
set "TOOL=%ROOT%\tools\miniprogram\wxapkg-v1mmwx\wxapkg_v1mmwx.py"
if not exist "%PY%" (
  echo ReverseLab Python venv is missing: tools\common\venvs\reverse_py312
  exit /b 1
)
if not exist "%TOOL%" (
  echo wxapkg-v1mmwx is not installed: tools\miniprogram\wxapkg-v1mmwx
  exit /b 1
)
"%PY%" "%TOOL%" %*
exit /b %errorlevel%
