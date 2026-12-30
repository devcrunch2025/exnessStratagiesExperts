@echo off
setlocal
set "EXP_DIR=%~dp0"
set "FILES_DIR=%EXP_DIR%..\Files"

echo Syncing local MT4 LIVE/DEMO logs and EA htmlreports into Git folder...
if not exist "%EXP_DIR%EA_Logs\LIVE" mkdir "%EXP_DIR%EA_Logs\LIVE"
if not exist "%EXP_DIR%EA_Logs\DEMO" mkdir "%EXP_DIR%EA_Logs\DEMO"
if not exist "%EXP_DIR%htmlreports\ea_generated" mkdir "%EXP_DIR%htmlreports\ea_generated"

if exist "%FILES_DIR%\EA_Logs\LIVE" (
  robocopy "%FILES_DIR%\EA_Logs\LIVE" "%EXP_DIR%EA_Logs\LIVE" /E /XO /FFT /NFL /NDL /NJH /NJS /NP >nul
)
if exist "%FILES_DIR%\EA_Logs\DEMO" (
  robocopy "%FILES_DIR%\EA_Logs\DEMO" "%EXP_DIR%EA_Logs\DEMO" /E /XO /FFT /NFL /NDL /NJH /NJS /NP >nul
)
if exist "%FILES_DIR%\htmlreports" (
  robocopy "%FILES_DIR%\htmlreports" "%EXP_DIR%htmlreports\ea_generated" /E /XO /FFT /NFL /NDL /NJH /NJS /NP >nul
)

echo.
echo Done! Current git status (TESTER logs stay excluded):
git -C "%EXP_DIR%" status -s EA_Logs htmlreports
echo.
echo To push from this PC:
echo   git add EA_Logs/LIVE EA_Logs/DEMO htmlreports
echo   git commit -m "Sync LIVE/DEMO EA logs"
echo   git push
echo.
echo On the other PC, run:
echo   git pull
pause
