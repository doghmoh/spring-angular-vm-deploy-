@echo off
rem Windows launcher of deploy.sh: needs Git for Windows.
set "BASH=%ProgramFiles%\Git\bin\bash.exe"
if not exist "%BASH%" (echo Git Bash not found: install Git for Windows & exit /b 1)
cd /d "%~dp0.."
"%BASH%" deploy/deploy.sh %*
if "%~1"=="" pause
