$ErrorActionPreference = 'SilentlyContinue'
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList $id
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Rode este script como Administrador.' -ForegroundColor Red
    return
}
New-Item -ItemType Directory -Force 'C:\Windows\Logs' | Out-Null
Start-Transcript -Path 'C:\Windows\Logs\SuperliteTrim.log' -Append

function Show-Mem([string]$Title) {
    $totalMB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1MB)
    $availMB = [math]::Round((Get-Counter '\Memory\Available MBytes').CounterSamples.CookedValue)
    Write-Host ''
    Write-Host "=== $Title ==="
    Write-Host ("RAM em uso: {0} MB de {1} MB (disponivel: {2} MB)" -f ($totalMB - $availMB), $totalMB, $availMB)
    Get-Process | Sort-Object WorkingSet64 -Descending |
        Select-Object -First 20 Name, Id, @{ n = 'MB'; e = { [math]::Round($_.WorkingSet64 / 1MB) } } |
        Format-Table -AutoSize | Out-Host
}

Write-Host "PostOOBE log: $(if (Test-Path 'C:\Windows\Logs\SuperlitePostOOBE.log') { 'OK' } else { 'NAO ENCONTRADO' })"
Write-Host "Task PostOOBE: $(if (Get-ScheduledTask -TaskName 'SuperlitePostOOBE') { 'ainda registrada (pode ter falhado)' } else { 'concluida' })"

Show-Mem 'ANTES'

# Servicos que nao sao necessarios para audio/video/USB/rede/impressao/instaladores.
$services = @(
    'WpnService', 'CDPSvc', 'DPS', 'WdiServiceHost', 'WdiSystemHost', 'WbioSrvc',
    'SCardSvr', 'ScDeviceEnum', 'SharedAccess', 'SstpSvc', 'dot3svc', 'icssvc', 'NcaSvc',
    'FDResPub', 'fdPHost', 'upnphost', 'lltdsvc', 'wcncsvc', 'WcnEapAuthProxy',
    'GamingServices', 'GamingServicesNet', 'WalletService'
)
foreach ($s in $services) {
    & sc.exe config $s start= disabled | Out-Null
    & sc.exe stop $s | Out-Null
}

# Servicos por usuario (templates): impede instancias no proximo logon.
$perUser = @(
    'WpnUserService', 'CDPUserSvc', 'OneSyncSvc', 'UnistoreSvc', 'UserDataSvc',
    'PimIndexMaintenanceSvc', 'MessagingService', 'ContactData', 'BcastDVRUserService'
)
foreach ($t in $perUser) {
    & sc.exe config $t start= disabled | Out-Null
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$t" /v Start /t REG_DWORD /d 4 /f | Out-Null
    Get-Service -Name "$t*" | Stop-Service -Force | Out-Null
}

# Tarefas agendadas que ainda acordam o sistema (nao afetam impressao/rede).
$taskPaths = @(
    '\Microsoft\Windows\AppID',
    '\Microsoft\Windows\ApplicationData',
    '\Microsoft\Windows\Autochk',
    '\Microsoft\Windows\CertificateServicesClient',
    '\Microsoft\Windows\Chkdsk',
    '\Microsoft\Windows\CreateObjectTask',
    '\Microsoft\Windows\Device Setup',
    '\Microsoft\Windows\Diagnosis',
    '\Microsoft\Windows\EDP',
    '\Microsoft\Windows\International',
    '\Microsoft\Windows\MemoryDiagnostic',
    '\Microsoft\Windows\Mobile Broadband Accounts',
    '\Microsoft\Windows\Multimedia',
    '\Microsoft\Windows\NetTrace',
    '\Microsoft\Windows\PDC',
    '\Microsoft\Windows\rempl',
    '\Microsoft\Windows\SpacePort',
    '\Microsoft\Windows\Storage Tiers Management',
    '\Microsoft\Windows\Task Manager',
    '\Microsoft\Windows\WDI',
    '\Microsoft\Windows\WindowsBackup'
)
Get-ScheduledTask | Where-Object {
    $p = $_.TaskPath
    $taskPaths | Where-Object { $p -like "$_*" }
} | Disable-ScheduledTask | Out-Null

# Apps em segundo plano: negar para todos os usuarios.
& reg.exe add 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' /v LetAppsRunInBackground /t REG_DWORD /d 2 /f | Out-Null

# Prelaunch de apps UWP (economiza RAM no logon).
Disable-MMAgent -ApplicationPreLaunch

# Limpeza de caches.
Remove-Item 'C:\Windows\SoftwareDistribution\Download\*' -Recurse -Force
Remove-Item 'C:\Windows\Prefetch\*' -Force
Remove-Item 'C:\Windows\Temp\*' -Recurse -Force
Remove-Item "$env:TEMP\*" -Recurse -Force

Show-Mem 'DEPOIS (sem reiniciar)'
Write-Host ''
Write-Host 'Pronto. Reinicie, deixe ~5 min parado e compare com o "Em uso" do Gerenciador de Tarefas.'
Write-Host 'Log completo: C:\Windows\Logs\SuperliteTrim.log'
Stop-Transcript
