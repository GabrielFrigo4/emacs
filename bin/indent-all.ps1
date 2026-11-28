<#
# ----------------------------------------------------------------
# Utility: Emacs Configuration Auto-Indenter
# ----------------------------------------------------------------
#>
$DIR = $PSScriptRoot
emacs -Q --batch -l "$DIR\indent-all.el"
