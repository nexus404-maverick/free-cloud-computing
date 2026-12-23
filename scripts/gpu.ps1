<#
.SYNOPSIS
    Script tự động cài đặt Mesa3D, tạo GPU ảo có tên tùy chỉnh, và giám sát ứng dụng mới.
    Bản sửa: dùng here-string đơn @'...'@ + placeholder để tránh lỗi escape \$ .
#>

# ============================================
# 1. KIỂM TRA QUYỀN ADMINISTRATOR
# ============================================
if (-NOT ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
    Write-Warning "Script này cần được chạy với quyền Administrator."
    Start-Process powershell.exe "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

# ============================================
# 2. NHẬP TÊN GPU ẢO
# ============================================
$VirtualGpuName = Read-Host "AMD Radeon(TM) Graphics"
if ([string]::IsNullOrWhiteSpace($VirtualGpuName)) { $VirtualGpuName = "Mesa Virtual GPU" }
# Loại bỏ ký tự không hợp lệ cho tên file
$SafeGpuName = ($VirtualGpuName -replace '[^\w\- ]', '').Trim()
if ([string]::IsNullOrWhiteSpace($SafeGpuName)) { $SafeGpuName = "MesaVirtualGPU" }

Write-Host "Tên GPU ảo (đã chuẩn hoá): $SafeGpuName" -ForegroundColor Cyan

# ============================================
# 3. CẤU HÌNH ĐƯỜNG DẪN VÀ BIẾN
# ============================================
$MesaVersion = "23.1.9"
$MesaUrl = "https://github.com/pal1000/mesa-dist-win/releases/download/$MesaVersion/mesa3d-$MesaVersion-release-msvc.7z"
$MesaZipPath = "$env:TEMP\mesa3d-$MesaVersion.7z"
$MesaExtractPath = "$env:TEMP\Mesa3D"
$MesaInstallPath = "C:\Mesa3D"
$LogPath = "C:\Mesa3D\virtual-gpu-monitor.log"
$WatcherExeName = "$SafeGpuName Watcher.exe"
$WatcherExePath = Join-Path $MesaInstallPath $WatcherExeName

if (-not (Test-Path $MesaInstallPath)) { New-Item -ItemType Directory -Path $MesaInstallPath -Force | Out-Null }

function Write-Log {
    param([string]$Message)
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$Timestamp - $Message" | Out-File -FilePath $LogPath -Append -Encoding UTF8
    Write-Host "$Timestamp - $Message"
}

Write-Log "=== BẮT ĐẦU THIẾT LẬP GPU ẢO '$VirtualGpuName' ==="

# ============================================
# 4. ĐẢM BẢO CÓ 7-ZIP ĐỂ GIẢI NÉN .7z
# ============================================
$SevenZipExe = $null
$Possible7zPaths = @(
    "$env:ProgramFiles\7-Zip\7z.exe",
    "${env:ProgramFiles(x86)}\7-Zip\7z.exe"
)
foreach ($p in $Possible7zPaths) { if (Test-Path $p) { $SevenZipExe = $p; break } }

if (-not $SevenZipExe) {
    $SevenZipExe = Join-Path $env:TEMP "7zr.exe"
    if (-not (Test-Path $SevenZipExe)) {
        Write-Host "Đang tải 7-Zip (7zr.exe) để giải nén..."
        try {
            Invoke-WebRequest -Uri "https://www.7-zip.org/a/7zr.exe" -OutFile $SevenZipExe -UseBasicParsing
            Write-Log "Đã tải 7zr.exe thành công."
        } catch {
            Write-Log "LỖI: Không thể tải 7zr.exe. Chi tiết: $_"
            exit 1
        }
    }
}

# ============================================
# 5. TẢI VÀ GIẢI NÉN MESA3D BẰNG 7-ZIP
# ============================================
Write-Host "Đang tải Mesa3D phiên bản $MesaVersion..."
try {
    Invoke-WebRequest -Uri $MesaUrl -OutFile $MesaZipPath -UseBasicParsing
    Write-Log "Đã tải thành công Mesa3D."
} catch {
    Write-Log "LỖI: Không thể tải Mesa3D. Chi tiết: $_"
    exit 1
}

Write-Host "Đang giải nén Mesa3D bằng 7-Zip..."
if (Test-Path $MesaExtractPath) { Remove-Item -Path $MesaExtractPath -Recurse -Force }

$ExtractArgs = @("x", "`"$MesaZipPath`"", "-o`"$MesaExtractPath`"", "-y")
$ExtractProcess = Start-Process -FilePath $SevenZipExe -ArgumentList $ExtractArgs -Wait -PassThru -NoNewWindow
if ($ExtractProcess.ExitCode -ne 0) {
    Write-Log "LỖI: 7-Zip không thể giải nén file. ExitCode: $($ExtractProcess.ExitCode)"
    exit 1
}
Write-Log "Đã giải nén Mesa3D thành công."

# ============================================
# 6. CÀI ĐẶT MESA3D SYSTEM-WIDE
# ============================================
$DeployScript = Join-Path $MesaExtractPath "systemwidedeploy.cmd"
if (-not (Test-Path $DeployScript)) {
    Write-Log "LỖI: Không tìm thấy systemwidedeploy.cmd"
    exit 1
}

Write-Host "Đang cài đặt Mesa3D system-wide (Core desktop OpenGL drivers)..."
$Process = Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$DeployScript`" 1" -Wait -PassThru -NoNewWindow
if ($Process.ExitCode -ne 0) {
    Write-Log "CẢNH BÁO: systemwidedeploy.cmd kết thúc với mã $($Process.ExitCode)."
} else {
    Write-Log "Cài đặt system-wide hoàn tất."
}

Copy-Item -Path "$MesaExtractPath\x64\*" -Destination $MesaInstallPath -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item -Path "$MesaExtractPath\x86\*" -Destination $MesaInstallPath -Recurse -Force -ErrorAction SilentlyContinue
Write-Log "Đã sao chép DLL Mesa3D vào $MesaInstallPath."

# ============================================
# 7. THIẾT LẬP BIẾN MÔI TRƯỜNG
# ============================================
[Environment]::SetEnvironmentVariable("GALLIUM_DRIVER", "llvmpipe", "Machine")
[Environment]::SetEnvironmentVariable("MESA_GL_VERSION_OVERRIDE", "4.5", "Machine")
Write-Log "Đã đặt GALLIUM_DRIVER=llvmpipe và MESA_GL_VERSION_OVERRIDE=4.5 (Machine)."

# ============================================
# 8. TẠO TIẾN TRÌNH WATCHER VỚI TÊN TÙY CHỈNH
# ============================================
$SourceExe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
if (Test-Path $WatcherExePath) { Remove-Item $WatcherExePath -Force }
Copy-Item -Path $SourceExe -Destination $WatcherExePath -Force
Write-Log "Đã tạo tiến trình watcher với tên: $WatcherExeName"

# ============================================
# 9. TẠO SCRIPT GIÁM SÁT NỀN (dùng here-string ĐƠN @'...'@)
# ============================================
# Here-string đơn KHÔNG mở rộng biến, nên an toàn tuyệt đối.
# Dùng placeholder %LOG_PATH%, %MESA_PATH%, %GPU_NAME% rồi thay sau.
$WatcherScriptTemplate = @'
# Script giám sát Registry và trạng thái Mesa3D
$LogFile = "%LOG_PATH%"
$MesaInstallPath = "%MESA_PATH%"
$VirtualGpuName = "%GPU_NAME%"

function Write-WatchLog {
    param([string]$Message)
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$Timestamp - [WATCHER] $Message" | Out-File -FilePath $LogFile -Append -Encoding UTF8
}

Write-WatchLog "Tiến trình giám sát cho GPU ảo '$VirtualGpuName' đã khởi động."

function Get-MesaProcesses {
    $MesaProcesses = @()
    Get-Process | ForEach-Object {
        try {
            $modules = $_.Modules | Where-Object { $_.FileName -like "*$MesaInstallPath*" -or $_.ModuleName -match 'opengl32|libgallium|mesadrv' }
            if ($modules) {
                $MesaProcesses += [PSCustomObject]@{ ProcessName = $_.ProcessName; Id = $_.Id; Modules = ($modules.ModuleName -join ', ') }
            }
        } catch { }
    }
    return $MesaProcesses
}

$RegPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
)
$InitialApps = @()
foreach ($Path in $RegPaths) {
    $InitialApps += Get-ItemProperty -Path $Path -ErrorAction SilentlyContinue | Select-Object DisplayName, DisplayVersion, PSPath
}
Write-WatchLog "Đã ghi nhận $($InitialApps.Count) ứng dụng ban đầu."

while ($true) {
    Start-Sleep -Seconds 15

    $CurrentApps = @()
    foreach ($Path in $RegPaths) {
        $CurrentApps += Get-ItemProperty -Path $Path -ErrorAction SilentlyContinue | Select-Object DisplayName, DisplayVersion, PSPath
    }
    $NewApps = $CurrentApps | Where-Object { $_.PSPath -notin $InitialApps.PSPath }

    if ($NewApps) {
        foreach ($App in $NewApps) {
            $AppName = if ($App.DisplayName) { $App.DisplayName } else { "(Không tên)" }
            Write-WatchLog "PHÁT HIỆN ỨNG DỤNG MỚI: $AppName (Phiên bản: $($App.DisplayVersion))"
        }
        $InitialApps = $CurrentApps
    }

    if ((Get-Date).Minute % 5 -eq 0 -and (Get-Date).Second -lt 15) {
        $mesaProcs = Get-MesaProcesses
        if ($mesaProcs.Count -gt 0) {
            Write-WatchLog "TRẠNG THÁI GPU ẢO: $($mesaProcs.Count) tiến trình đang dùng Mesa3D: $($mesaProcs.ProcessName -join ', ')"
        } else {
            Write-WatchLog "TRẠNG THÁI GPU ẢO: Không có tiến trình nào đang tải DLL Mesa3D."
        }
    }
}
'@

# Thay thế placeholder bằng giá trị thực
$WatcherScriptContent = $WatcherScriptTemplate.
    Replace("%LOG_PATH%", $LogPath).
    Replace("%MESA_PATH%", $MesaInstallPath).
    Replace("%GPU_NAME%", $SafeGpuName)

$WatcherScriptPath = Join-Path $MesaInstallPath "Start-VirtualGPUWatcher.ps1"
$WatcherScriptContent | Out-File -FilePath $WatcherScriptPath -Encoding UTF8 -Force
Write-Log "Đã tạo script giám sát."

# ============================================
# 10. KHỞI CHẠY WATCHER NỀN
# ============================================
Write-Host "Đang khởi chạy tiến trình giám sát nền với tên '$WatcherExeName'..."
Start-Process -FilePath $WatcherExePath -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$WatcherScriptPath`"" -WindowStyle Hidden
Write-Log "Đã khởi chạy watcher: $WatcherExeName"

# ============================================
# 11. HOÀN TẤT
# ============================================
Write-Host "`n=== THIẾT LẬP HOÀN TẤT ===" -ForegroundColor Green
Write-Host "GPU ảo: $VirtualGpuName"
Write-Host "Tiến trình giám sát hiển thị trong Task Manager với tên: $WatcherExeName"
Write-Host "Nhật ký: $LogPath"
Write-Host "`nLưu ý: Biến môi trường mới có hiệu lực sau khi khởi động lại ứng dụng hoặc máy."