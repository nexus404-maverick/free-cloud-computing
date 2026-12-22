<#
.SYNOPSIS
    Script tự động cài đặt Mesa3D, tạo GPU ảo có tên tùy chỉnh, và giám sát ứng dụng mới.
.DESCRIPTION
    Script này sẽ:
    1. Yêu cầu quyền Administrator.
    2. Cho phép bạn nhập tên cho GPU ảo (dùng để đặt tên tiến trình watcher).
    3. Tải và giải nén Mesa3D.
    4. Cài đặt Mesa3D system-wide (Core desktop OpenGL drivers).
    5. Thiết lập biến môi trường GALLIUM_DRIVER=llvmpipe và MESA_GL_VERSION_OVERRIDE.
    6. Tạo một bản sao powershell.exe với tên tùy chỉnh làm tiến trình watcher.
    7. Watcher chạy nền, giám sát Registry để phát hiện ứng dụng mới.
    8. Ghi log trạng thái và tự động kiểm tra các tiến trình đang dùng Mesa3D.
.NOTES
    Yêu cầu chạy với quyền Administrator.
    Tên GPU ảo chỉ là tên hiển thị của tiến trình watcher trong Task Manager,
    không phải tên nhà cung cấp OpenGL. Để thay đổi tên renderer OpenGL,
    cần can thiệp sâu vào Registry (script có ghi chú ở cuối).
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
if ([string]::IsNullOrWhiteSpace($VirtualGpuName)) {
    $VirtualGpuName = "AMD Radeon(TM) Graphics"
}
# Loại bỏ các ký tự không hợp lệ cho tên file
$SafeGpuName = $VirtualGpuName -replace '[^\w\- ]', ''
if ([string]::IsNullOrWhiteSpace($SafeGpuName)) {
    $SafeGpuName = "AMD Radeon(TM) Graphics"
}

Write-Host "Tên GPU ảo sẽ dùng cho tiến trình watcher: $SafeGpuName" -ForegroundColor Cyan

# ============================================
# 3. CẤU HÌNH ĐƯỜNG DẪN VÀ BIẾN
# ============================================
$MesaVersion = "23.1.9"
$MesaUrl = "https://github.com/pal1000/mesa-dist-win/releases/download/$MesaVersion/mesa3d-$MesaVersion-release-msvc.7z"
$MesaZipPath = "$env:TEMP\mesa3d-$MesaVersion.7z"
$MesaExtractPath = "$env:TEMP\Mesa3D"
$MesaInstallPath = "C:\Mesa3D"
$LogPath = "C:\Mesa3D\virtual-gpu-monitor.log"
$WatcherExeName = "$SafeGpuName" + "Watcher.exe"
$WatcherExePath = Join-Path $MesaInstallPath $WatcherExeName

if (-not (Test-Path $MesaInstallPath)) {
    New-Item -ItemType Directory -Path $MesaInstallPath -Force | Out-Null
}

function Write-Log {
    param([string]$Message)
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$Timestamp - $Message" | Out-File -FilePath $LogPath -Append -Encoding UTF8
    Write-Host "$Timestamp - $Message"
}

Write-Log "=== BẮT ĐẦU THIẾT LẬP GPU ẢO '$VirtualGpuName' ==="

# ============================================
# 4. TẢI VÀ GIẢI NÉN MESA3D
# ============================================
Write-Host "Đang tải Mesa3D phiên bản $MesaVersion..."
try {
    Invoke-WebRequest -Uri $MesaUrl -OutFile $MesaZipPath -UseBasicParsing
    Write-Log "Đã tải thành công Mesa3D."
} catch {
    Write-Log "LỖI: Không thể tải Mesa3D. Chi tiết: $_"
    exit 1
}

Write-Host "Đang giải nén Mesa3D..."
if (Test-Path $MesaExtractPath) {
    Remove-Item -Path $MesaExtractPath -Recurse -Force
}
Expand-Archive -Path $MesaZipPath -DestinationPath $MesaExtractPath -Force
Write-Log "Đã giải nén Mesa3D."

# ============================================
# 5. CÀI ĐẶT MESA3D SYSTEM-WIDE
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

# Sao chép DLL vào thư mục cài đặt cố định để dễ quản lý
Copy-Item -Path "$MesaExtractPath\x64\*" -Destination $MesaInstallPath -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item -Path "$MesaExtractPath\x86\*" -Destination $MesaInstallPath -Recurse -Force -ErrorAction SilentlyContinue
Write-Log "Đã sao chép DLL Mesa3D vào $MesaInstallPath."

# ============================================
# 6. THIẾT LẬP BIẾN MÔI TRƯỜNG
# ============================================
[Environment]::SetEnvironmentVariable("GALLIUM_DRIVER", "llvmpipe", "Machine")
[Environment]::SetEnvironmentVariable("MESA_GL_VERSION_OVERRIDE", "4.5", "Machine")
Write-Log "Đã đặt GALLIUM_DRIVER=llvmpipe và MESA_GL_VERSION_OVERRIDE=4.5 (Machine)."

# ============================================
# 7. TẠO TIẾN TRÌNH WATCHER VỚI TÊN TÙY CHỈNH
# ============================================
# Sao chép powershell.exe thành một file thực thi mang tên GPU ảo
$SourceExe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
if (Test-Path $WatcherExePath) {
    Remove-Item $WatcherExePath -Force
}
Copy-Item -Path $SourceExe -Destination $WatcherExePath -Force
Write-Log "Đã tạo tiến trình watcher với tên: $WatcherExeName"

# ============================================
# 8. TẠO SCRIPT GIÁM SÁT NỀN
# ============================================
$WatcherScriptContent = @"
# Script giám sát Registry và trạng thái Mesa3D
\$LogFile = "$LogPath"
\$MesaInstallPath = "$MesaInstallPath"
\$VirtualGpuName = "$VirtualGpuName"

function Write-WatchLog {
    param([string]\$Message)
    \$Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "\$Timestamp - [WATCHER] \$Message" | Out-File -FilePath \$LogFile -Append -Encoding UTF8
}

Write-WatchLog "Tiến trình giám sát cho GPU ảo '$VirtualGpuName' đã khởi động."

# Hàm kiểm tra các tiến trình đang tải DLL của Mesa3D
function Get-MesaProcesses {
    \$MesaProcesses = @()
    Get-Process | ForEach-Object {
        try {
            \$modules = \$_.Modules | Where-Object { \$_.FileName -like "*\$MesaInstallPath*" -or \$_.ModuleName -match 'opengl32|libgallium|mesadrv' }
            if (\$modules) {
                \$MesaProcesses += [PSCustomObject]@{
                    ProcessName = \$_.ProcessName
                    Id          = \$_.Id
                    Modules     = (\$modules.ModuleName -join ', ')
                }
            }
        } catch { }
    }
    return \$MesaProcesses
}

# Theo dõi Registry để phát hiện ứng dụng mới
\$RegPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
)

\$InitialApps = @()
foreach (\$Path in \$RegPaths) {
    \$InitialApps += Get-ItemProperty -Path \$Path -ErrorAction SilentlyContinue | Select-Object DisplayName, DisplayVersion, PSPath
}
Write-WatchLog "Đã ghi nhận \$(\$InitialApps.Count) ứng dụng ban đầu."

# Vòng lặp giám sát
while (\$true) {
    Start-Sleep -Seconds 15

    # 1. Phát hiện ứng dụng mới
    \$CurrentApps = @()
    foreach (\$Path in \$RegPaths) {
        \$CurrentApps += Get-ItemProperty -Path \$Path -ErrorAction SilentlyContinue | Select-Object DisplayName, DisplayVersion, PSPath
    }
    \$NewApps = \$CurrentApps | Where-Object { \$_.PSPath -notin \$InitialApps.PSPath }

    if (\$NewApps) {
        foreach (\$App in \$NewApps) {
            \$AppName = if (\$App.DisplayName) { \$App.DisplayName } else { "(Không tên)" }
            Write-WatchLog "PHÁT HIỆN ỨNG DỤNG MỚI: \$AppName (Phiên bản: \$(\$App.DisplayVersion))"
        }
        \$InitialApps = \$CurrentApps
    }

    # 2. Ghi log trạng thái GPU ảo định kỳ (mỗi 5 phút)
    if ((Get-Date).Minute % 5 -eq 0 -and (Get-Date).Second -lt 15) {
        \$mesaProcs = Get-MesaProcesses
        if (\$mesaProcs.Count -gt 0) {
            Write-WatchLog "TRẠNG THÁI GPU ẢO: \$(\$mesaProcs.Count) tiến trình đang dùng Mesa3D: \$(\$mesaProcs.ProcessName -join ', ')"
        } else {
            Write-WatchLog "TRẠNG THÁI GPU ẢO: Không có tiến trình nào đang tải DLL Mesa3D tại thời điểm này."
        }
    }
}
"@

$WatcherScriptPath = Join-Path $MesaInstallPath "Start-VirtualGPUWatcher.ps1"
$WatcherScriptContent | Out-File -FilePath $WatcherScriptPath -Encoding UTF8 -Force
Write-Log "Đã tạo script giám sát."

# ============================================
# 9. KHỞI CHẠY WATCHER NỀN
# ============================================
Write-Host "Đang khởi chạy tiến trình giám sát nền với tên '$WatcherExeName'..."
Start-Process -FilePath $WatcherExePath -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$WatcherScriptPath`"" -WindowStyle Hidden
Write-Log "Đã khởi chạy watcher: $WatcherExeName"

# ============================================
# 10. HOÀN TẤT
# ============================================
Write-Host "`n=== THIẾT LẬP HOÀN TẤT ===" -ForegroundColor Green
Write-Host "GPU ảo: $VirtualGpuName"
Write-Host "Tiến trình giám sát hiển thị trong Task Manager với tên: $WatcherExeName"
Write-Host "Nhật ký: $LogPath"
Write-Host "`nĐể xem GPU ảo có đang được ứng dụng sử dụng hay không:"
Write-Host "1. Mở Task Manager > Details."
Write-Host "2. Chuột phải vào tiến trình ứng dụng > View loaded modules."
Write-Host "3. Tìm các DLL như opengl32.dll, libgallium_wgl.dll từ thư mục $MesaInstallPath."
Write-Host "`nLưu ý: Biến môi trường mới có hiệu lực sau khi khởi động lại ứng dụng hoặc máy."