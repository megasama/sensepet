@echo off
cd /d "%~dp0"
where py >nul 2>nul
if errorlevel 1 (python tools\run_sim.py sync) else (py -3 tools\run_sim.py sync)
if errorlevel 1 goto done
where py >nul 2>nul
if errorlevel 1 (python tools\run_sim.py frame +state=2 +blink=1) else (py -3 tools\run_sim.py frame +state=2 +blink=1)
:done
pause
