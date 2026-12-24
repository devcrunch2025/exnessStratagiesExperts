@echo off
setlocal
cd /d "%~dp0"

for /f "delims=" %%N in ('where.exe node.exe 2^>nul') do (
  set "NODE_EXE=%%N"
  goto :run
)
echo Node.js was not found. Install Node.js or add it to PATH.
pause
exit /b 1

:run
"%NODE_EXE%" "%~dp0EA_Log_Viewer_Server.js"
if errorlevel 1 (
  echo The EA log viewer server stopped with an error.
  pause
)
