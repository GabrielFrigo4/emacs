@echo off
setlocal
rem ----------------------------------------------------------------
rem Utility: Emacs Configuration Auto-Indenter
rem ----------------------------------------------------------------
set "DIR=%~dp0"
where emacs >nul 2>nul || (echo Erro: emacs nao encontrado no PATH. >&2 & exit /b 1)
emacs -Q --batch -l "%DIR%indent-all.el"
endlocal
