# Đăng nhập tự động vào RDP_USER (chạy SAU khi đã cài đặt xong)
if (-not $env:RDP_USER -or -not $env:RDP_PASSWORD) { throw 'Thiếu RDP_USER hoặc RDP_PASSWORD.' }

# Nhả hive Default trước khi Windows cần đọc nó
[GC]::Collect()
reg unload HKU\XyRDP_Def 2>&1 | Out-Null

$k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-ItemProperty $k AutoAdminLogon '1'
Set-ItemProperty $k DefaultUserName $env:RDP_USER
Set-ItemProperty $k DefaultPassword $env:RDP_PASSWORD
Set-ItemProperty $k AutoLogonCount 1 -Type DWord

Write-Host "Đang chuyển sang user $env:RDP_USER..."
Start-Sleep -Seconds 2
tsdiscon.exe
exit 0
