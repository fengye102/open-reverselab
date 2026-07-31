@echo off
call "%~dp0ghidra-headless.bat" %*
exit /b %errorlevel%
