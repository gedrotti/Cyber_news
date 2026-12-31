#Requires -Version 5.1
<#
.SYNOPSIS
    Executa o Cyber News Daily imediatamente (modo de teste).
    Usa -ForceDia para ignorar verificação de dia útil.
#>

$SCRIPT_PATH = Join-Path $PSScriptRoot "CyberNews.ps1"

Write-Host "`n[Cyber News Daily] Executando em modo de TESTE..." -ForegroundColor Cyan
Write-Host "  Script: $SCRIPT_PATH" -ForegroundColor Gray
Write-Host ""

& $SCRIPT_PATH -ForceDia -Verbose
