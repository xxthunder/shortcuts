@echo off
REM UAT fixture: prints each argument in brackets and exits 0.
:next
if "%~1"=="" goto done
echo [%~1]
shift
goto next
:done
exit /b 0
