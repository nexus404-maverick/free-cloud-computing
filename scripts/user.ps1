# ============================================================
# Tạo user local "AMD" + tự động chuyển sang user này
# Yêu cầu: Chạy PowerShell bằng quyền Administrator
# ============================================================

# 1. Khai báo thông tin tài khoản
$username = "AMD"
$plainPassword = "P@ssw0rd!"
$password = ConvertTo-SecureString $plainPassword -AsPlainText -Force

# 2. Tạo tài khoản local (nếu chưa tồn tại)
if (-not (Get-LocalUser -Name $username -ErrorAction SilentlyContinue)) {
    New-LocalUser -Name $username `
                  -Password $password `
                  -FullName "AMD" `
                  -Description "Tài khoản tự động tạo bởi script" `
                  -PasswordNeverExpires `
                  -AccountNeverExpires
    Write-Host "✅ Đã tạo tài khoản local '$username'." -ForegroundColor Green
} else {
    Write-Host "ℹ️ Tài khoản '$username' đã tồn tại. Bỏ qua bước tạo." -ForegroundColor Yellow
}

# 3. (Tùy chọn) Thêm vào nhóm Administrators để có toàn quyền
# Nếu không muốn user này có quyền admin, hãy xóa hoặc comment dòng dưới.
Add-LocalGroupMember -Group "Administrators" -Member $username -ErrorAction SilentlyContinue
Write-Host "✅ Đã thêm '$username' vào nhóm Administrators (nếu chưa có)." -ForegroundColor Green

# 4. Cấu hình Auto-Logon MỘT LẦN vào user AMD
$regPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"

Set-ItemProperty -Path $regPath -Name "AutoAdminLogon"   -Value "1"          -Type String
Set-ItemProperty -Path $regPath -Name "DefaultUserName"  -Value $username     -Type String
Set-ItemProperty -Path $regPath -Name "DefaultPassword"  -Value $plainPassword -Type String
Set-ItemProperty -Path $regPath -Name "AutoLogonCount"   -Value "1"          -Type String

Write-Host "✅ Đã cấu hình tự động đăng nhập MỘT LẦN vào '$username'." -ForegroundColor Green
Write-Host "   (Sau lần đăng nhập này, Windows sẽ tự xóa thông tin auto-logon để bảo mật.)" -ForegroundColor Gray

# 5. (Tùy chọn) Đặt script khởi chạy màn hình chính sau khi user AMD đăng nhập
#    Bạn có thể thay đường dẫn bên dưới bằng ứng dụng/script bạn muốn tự chạy.
#    Ví dụ dưới đây mở Notepad – hãy sửa lại theo nhu cầu thực tế.
$runOncePath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce"
Set-ItemProperty -Path $runOncePath -Name "AMD_Startup" -Value "notepad.exe" -Type String
Write-Host "✅ Đã đặt lệnh khởi chạy màn hình chính (RunOnce) cho user '$username'." -ForegroundColor Green

# 6. Ngắt phiên hiện tại để Windows tự động đăng nhập vào user AMD
Write-Host "🔄 Đang chuyển sang user '$username'..." -ForegroundColor Cyan
Start-Sleep -Seconds 2
tsdiscon.exe