@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0push_live_logs_to_server.ps1"
pause
