# Đường dẫn chính xác theo cửa sổ đang chạy
$targetPath = "C:\ProgramData\GitHub\HostedComputeAgent\hosted-compute-agent"

# Kill process đang chạy từ đường dẫn này
Get-Process | Where-Object {
    try {
        $_.Path -eq $targetPath
    } catch {
        $false
    }
} | Stop-Process -Force -ErrorAction SilentlyContinue

# Chờ process chết hẳn
Start-Sleep -Seconds 1.5

# Chạy lại ở chế độ ẩn hoàn toàn (không hiện cửa sổ)
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $targetPath
$psi.WorkingDirectory = "C:\ProgramData\GitHub\HostedComputeAgent"
$psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
$psi.CreateNoWindow = $true
$psi.UseShellExecute = $false

[System.Diagnostics.Process]::Start($psi) | Out-Null