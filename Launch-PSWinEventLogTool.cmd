@echo off
rem PowerShell Windows Event Log Export And Compression Tool Script Launcher
rem https://github.com/ageagainstthemachine/PSWinEventLogTool

rem Asks for administrative privileges if needed, then runs the script.
rem Any arguments are passed on, and the script's exit code is returned.
rem Please note this file must be run from a local drive, not a UNC path or network drive.

rem Credit for checking if the script is being run from a UNC path or network drive goes to: https://stackoverflow.com/questions/57703876/windows-10-how-can-i-determine-whether-a-batch-file-is-being-run-from-network-m

setlocal
set "LAUNCHER=%~f0"
set LAUNCHER_ARGS=%*
set "RESULT=1"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

rem Check if we're running this from a UNC path (network share) or mapped network drive
if "%~d0" == "\\" goto network
%SystemRoot%\System32\net.exe use | %SystemRoot%\System32\findstr.exe /I /L /C:" %~d0 " >nul
if not errorlevel 1 goto network

rem fltmc only works with administrative privileges
%SystemRoot%\System32\fltmc.exe >nul 2>&1
if not errorlevel 1 goto elevated

echo Requesting administrative privileges...
"%PS%" -NoProfile -ExecutionPolicy Bypass -Command "try { $p = Start-Process $env:ComSpec -ArgumentList ('/c \"\"' + $env:LAUNCHER + '\" ' + $env:LAUNCHER_ARGS + '\"') -Verb RunAs -Wait -PassThru -ErrorAction Stop; exit $p.ExitCode } catch { Write-Host ('ERROR: ' + $_.Exception.Message); exit 1 }"
exit /b %errorlevel%

:elevated
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0PSWinEventLogTool.ps1" %*
set "RESULT=%errorlevel%"
goto done

:network
echo ERROR: this file was started from a network location. Please copy it to a local drive.

:done
rem Keep the window open for people, but never make an automated run wait
if not defined LAUNCHER_ARGS pause
exit /b %RESULT%
