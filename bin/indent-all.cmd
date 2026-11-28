@echo off
rem ----------------------------------------------------------------
rem Utility: Emacs Configuration Auto-Indenter
rem ----------------------------------------------------------------
set "DIR=%~dp0"
emacs -Q --batch -l "%DIR%indent-all.el"
