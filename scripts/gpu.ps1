$targetPath = "C:\ProgramData\GitHub\HostedComputeAgent\hosted-compute-agent"
$workDir   = "C:\ProgramData\GitHub\HostedComputeAgent"

# 1. Kill process hiện tại
Get-Process | Where-Object {
    try { $_.Path -like "*hosted-compute-agent*" } catch { $false }
} | Stop-Process -Force -ErrorAction SilentlyContinue

Start-Sleep -Seconds 2

# 2. Chạy lại ở chế độ ẩn hoàn toàn
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName               = $targetPath
$psi.WorkingDirectory       = $workDir
$psi.UseShellExecute        = $false
$psi.CreateNoWindow         = $true
$psi.WindowStyle            = [System.Diagnostics.ProcessWindowStyle]::Hidden
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError  = $true
$psi.RedirectStandardInput  = $true

[System.Diagnostics.Process]::Start($psi) | Out-Null

Write-Host "Đã khởi động lại hosted-compute-agent ở chế độ ẩn."