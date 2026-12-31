#Requires -Version 5.1
<#
.SYNOPSIS
    Instala a tarefa agendada do Cyber News Daily no Windows Task Scheduler.
    Executa de segunda a sexta às 09:00.

.NOTES
    Execute este script UMA VEZ com privilégios de administrador.
    Exemplo: Right-click > "Executar como administrador"
#>

$TASK_NAME   = "CyberNewsDaily"
$TASK_DESC   = "Relatório diário de notícias de Cibersegurança — Seg a Sex 09:00"
$SCRIPT_PATH = Join-Path $PSScriptRoot "CyberNews.ps1"
$PS_EXE      = "powershell.exe"

# Verifica se o script principal existe
if (-not (Test-Path -LiteralPath $SCRIPT_PATH)) {
    Write-Error "Script não encontrado: $SCRIPT_PATH"
    exit 1
}

Write-Host "`n[Cyber News Daily] Instalando tarefa agendada..." -ForegroundColor Cyan

# Remove tarefa anterior se existir
if (Get-ScheduledTask -TaskName $TASK_NAME -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $TASK_NAME -Confirm:$false
    Write-Host "  -> Tarefa anterior removida." -ForegroundColor Yellow
}

# Configuração da ação
$action = New-ScheduledTaskAction `
    -Execute $PS_EXE `
    -Argument "-NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$SCRIPT_PATH`"" `
    -WorkingDirectory $PSScriptRoot

# Gatilho: Seg a Sex às 09:00
$trigger = New-ScheduledTaskTrigger `
    -Weekly `
    -DaysOfWeek Monday, Tuesday, Wednesday, Thursday, Friday `
    -At "09:00"

# Configurações da tarefa
$settings = New-ScheduledTaskSettingsSet `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 30) `
    -StartWhenAvailable `
    -RunOnlyIfNetworkAvailable `
    -WakeToRun $false `
    -MultipleInstances IgnoreNew

# Principal (roda como usuário atual, interativo para abrir navegador)
$principal = New-ScheduledTaskPrincipal `
    -UserId ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name) `
    -LogonType Interactive `
    -RunLevel Limited

# Registra a tarefa
$task = Register-ScheduledTask `
    -TaskName $TASK_NAME `
    -Description $TASK_DESC `
    -Action $action `
    -Trigger $trigger `
    -Settings $settings `
    -Principal $principal `
    -Force

if ($task) {
    Write-Host "`n[OK] Tarefa '$TASK_NAME' instalada com sucesso!" -ForegroundColor Green
    Write-Host "     Agendamento: Segunda a Sexta às 09:00" -ForegroundColor Green
    Write-Host "     Script: $SCRIPT_PATH" -ForegroundColor Green
    Write-Host ""
    Write-Host "Para verificar:" -ForegroundColor Cyan
    Write-Host "  Get-ScheduledTask -TaskName '$TASK_NAME' | Format-List *" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Para executar agora (teste):" -ForegroundColor Cyan
    Write-Host "  Start-ScheduledTask -TaskName '$TASK_NAME'" -ForegroundColor Gray
    Write-Host "  -- ou --" -ForegroundColor Gray
    Write-Host "  powershell -File `"$SCRIPT_PATH`" -ForceDia" -ForegroundColor Gray
} else {
    Write-Error "Falha ao registrar a tarefa agendada."
    exit 1
}
