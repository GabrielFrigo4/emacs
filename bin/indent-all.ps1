<#
# ----------------------------------------------------------------
# Utility: Emacs Configuration Auto-Indenter
# ----------------------------------------------------------------
#>
$ErrorActionPreference = 'Stop'
$DIR = $PSScriptRoot
if (-not (Get-Command emacs -ErrorAction SilentlyContinue)) {
    Write-Error 'Erro: emacs nao encontrado no PATH.'
    exit 1
}
& emacs -Q --batch -l (Join-Path $DIR 'indent-all.el')
