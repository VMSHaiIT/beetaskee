# Triển khai Beetaskee lên IIS

Repo là [VMSHaiIT/beetaskee](https://github.com/VMSHaiIT/beetaskee), nhánh mặc định là main. Build dùng Flutter Web. Bộ SDK đã dùng để kiểm tra bản release là Flutter 3.50.0 và Dart 3.14.0. IIS phục vụ các file trong build/web. Firebase chạy Authentication, Firestore, Storage và Cloud Functions.

## 1. Cài runner sau khi workflow có trên main

Vào **Settings → Actions → Runners → New self-hosted runner**, chọn **Windows x64**. Tải ZIP theo hướng dẫn của GitHub và chạy PowerShell **Run as Administrator**. Đặt Flutter SDK tại thư mục mà LocalSystem truy cập được, chẳng hạn C:\Tools\flutter, và thêm bin vào PATH hệ thống trước khi cài runner. Git for Windows, curl.exe và robocopy.exe cũng cần có trong PATH của service.

~~~powershell
$flutterBin = 'C:\Tools\flutter\bin'
if (-not (Test-Path -LiteralPath (Join-Path $flutterBin 'flutter.bat'))) { throw 'Install Flutter first.' }
$machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
if ($flutterBin -notin ($machinePath -split ';')) {
    [Environment]::SetEnvironmentVariable('Path', "$machinePath;$flutterBin", 'Machine')
}
$env:Path = "$env:Path;$flutterBin"
flutter.bat --version

$runnerPath = 'C:\actions-runner-beetaskee'
if (Test-Path -LiteralPath $runnerPath) { throw "Runner folder already exists: $runnerPath" }
$runnerZip = Read-Host 'Full path to the Windows x64 runner ZIP'
New-Item -ItemType Directory -Path $runnerPath | Out-Null
Expand-Archive -LiteralPath $runnerZip -DestinationPath $runnerPath
Set-Location -LiteralPath $runnerPath
$runnerToken = Read-Host 'One-time registration token from GitHub'
.\config.cmd --url https://github.com/VMSHaiIT/beetaskee --token $runnerToken --name beetaskee-iis --labels beetaskee-iis --work _work --runasservice --windowslogonaccount "NT AUTHORITY\SYSTEM"
$runnerToken = $null
if ($LASTEXITCODE -ne 0) { throw 'Runner registration failed.' }
Get-Service 'actions.runner.*beetaskee*'
~~~

Service đã chạy thì dùng Get-Service hoặc Restart-Service để quản lý. Tránh chạy run.cmd đồng thời vì GitHub sẽ báo trùng phiên. [Hướng dẫn runner của GitHub](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/add-runners)

## 2. Xác định IIS và cấu hình Firebase

1. Chạy **Actions → Test Beetaskee Runner → Run workflow** trên main. Kiểm tra user nt authority\system, bản Flutter, W3SVC và bảng **IIS sites**. Gửi bảng này để chốt cấu hình nếu chưa rõ đường dẫn. Liệt kê đủ **mọi** site, pool và hostname đang dùng chung physical path của Beetaskee.
2. Trong Firebase Console, lấy cấu hình SDK của Web app. Tạo repository variable **BEETASKEE_FIREBASE_WEB_CONFIG** tại **Settings → Secrets and variables → Actions → Variables**. Giá trị là JSON hợp lệ với sáu chuỗi từ cấu hình Web app. Dùng cấu hình SDK phía trình duyệt, không dùng service-account JSON.

~~~json
{
  "apiKey": "<apiKey>",
  "appId": "<appId>",
  "messagingSenderId": "<messagingSenderId>",
  "projectId": "<projectId>",
  "authDomain": "<authDomain>",
  "storageBucket": "<storageBucket>"
}
~~~

Bật Email/Password, Firestore và Storage trên dự án Firebase. Nếu môi trường Firebase chưa có rules, indexes và function, triển khai theo [README của ứng dụng](../README.md#cài-đặt). onJobCompleted chạy trên Firebase khi có cập nhật Firestore. [Thiết lập Firebase Web](https://firebase.google.com/docs/flutter/setup?platform=web)

## 3. Chuẩn bị production

Bảng IIS xác nhận site và app pool beetaskee dùng C:\web\beetaskee, với binding HTTP và HTTPS cho beetaskee.com. Health check dùng https://beetaskee.com/. Chạy lệnh chỉ đọc sau để xác định site đã có bản Flutter Web hay mới tạo thư mục.

~~~powershell
Get-ChildItem -LiteralPath 'C:\web\beetaskee' -Force | Select-Object Name, Mode
Test-Path -LiteralPath 'D:\' -PathType Container
~~~

### Site đã tồn tại

Nếu C:\web\beetaskee còn trống, để BEETASKEE_DEPLOY_MODE ở BackupOnly, chạy **Build Beetaskee** và giải nén artifact **beetaskee-web** vào thư mục tạm. Chỉ chép bản publish lần đầu vào thư mục trống sau khi xác nhận site trỏ đúng đường dẫn. Giữ nguyên site và binding đang có.

~~~powershell
$ErrorActionPreference = 'Stop'
$productionPath = 'C:\web\beetaskee'
if (Get-ChildItem -LiteralPath $productionPath -Force | Select-Object -First 1) {
    throw 'IIS web root already contains files. Review the existing release.'
}
$publishPath = Read-Host 'Extracted beetaskee-web artifact folder'
foreach ($file in @('index.html', 'main.dart.js', 'flutter_bootstrap.js', 'web.config', 'beetaskee-release.json')) {
    Get-Item -LiteralPath (Join-Path $publishPath $file) | Out-Null
}
Copy-Item -Path (Join-Path $publishPath '*') -Destination $productionPath -Recurse
curl.exe --fail --silent --show-error 'https://beetaskee.com/beetaskee-release.json'
~~~

Site Beetaskee hiện đã có bản Flutter Web. Giữ nguyên thư mục production và chuyển sang bước khai báo đích bên dưới. Script lấy SHA-256 của main.dart.js khi site chưa có file nhận diện CI/CD. BackupOnly lưu file nhận diện trong thư mục backup. Nếu phải rollback về bản cũ, health check đối chiếu SHA-256 của bundle do IIS trả về.

### Site chưa tồn tại

1. Để BEETASKEE_DEPLOY_MODE trống hoặc đặt BackupOnly. Chạy **Build Beetaskee**, tải artifact **beetaskee-web** và giải nén vào thư mục tạm. Lần này workflow báo backup đang chờ cấu hình đích.
2. Trên server, kiểm tra IIS đã có **Static Content**, **Default Document** và **Management Scripts and Tools**. Trỏ DNS của tên miền web về IIS và chuẩn bị chứng chỉ TLS trong Local Computer → Personal. Chạy các lệnh sau trong PowerShell admin. Chỉ dùng đoạn lệnh này cho site mới.

~~~powershell
$ErrorActionPreference = 'Stop'
Import-Module WebAdministration
$productionPath = Read-Host 'New, unused Beetaskee IIS folder on D:'
$publishPath = Read-Host 'Extracted beetaskee-web artifact folder'
$siteName = 'Beetaskee'
$poolName = 'Beetaskee'
$siteHost = Read-Host 'Beetaskee web hostname'
$thumbprint = Read-Host 'TLS certificate thumbprint in LocalMachine\My'
if ($productionPath -notmatch '^D:\\[^\\]' -or -not $siteHost) { throw 'Use a dedicated folder on D: and a hostname.' }
if (Test-Path -LiteralPath $productionPath) { throw 'Production folder already exists. Use the existing-site procedure.' }
if ((Test-Path -LiteralPath "IIS:\Sites\$siteName") -or (Test-Path -LiteralPath "IIS:\AppPools\$poolName")) {
    throw 'The IIS site or app pool already exists.'
}
if (Get-WebBinding | Where-Object { $_.bindingInformation -like "*:$siteHost" }) {
    throw 'The hostname already has an IIS binding.'
}
Get-Item -LiteralPath "Cert:\LocalMachine\My\$thumbprint" | Out-Null
foreach ($file in @('index.html', 'main.dart.js', 'flutter_bootstrap.js', 'web.config', 'beetaskee-release.json')) {
    Get-Item -LiteralPath (Join-Path $publishPath $file) | Out-Null
}
New-Item -ItemType Directory -Path $productionPath | Out-Null
Copy-Item -Path (Join-Path $publishPath '*') -Destination $productionPath -Recurse
New-WebAppPool -Name $poolName | Out-Null
Set-ItemProperty -LiteralPath "IIS:\AppPools\$poolName" -Name managedRuntimeVersion -Value ''
$poolAcl = 'IIS AppPool\{0}:(OI)(CI)RX' -f $poolName
icacls.exe $productionPath /grant $poolAcl
if ($LASTEXITCODE -ne 0) { throw 'IIS read permission could not be granted.' }
New-Website -Name $siteName -Port 80 -IPAddress '*' -HostHeader $siteHost -PhysicalPath $productionPath -ApplicationPool $poolName | Out-Null
Set-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Location $siteName -Filter 'system.webServer/security/authentication/anonymousAuthentication' -Name userName -Value ''
New-WebBinding -Name $siteName -IPAddress '*' -Port 443 -Protocol https -HostHeader $siteHost -SslFlags 1
(Get-WebBinding -Name $siteName -Protocol https -Port 443 -HostHeader $siteHost).AddSslCertificate($thumbprint, 'My')
curl.exe --fail --silent --show-error "https://$siteHost/beetaskee-release.json"
~~~

web.config trong artifact cấu hình tài liệu mặc định và MIME cho JSON, WASM. Dự án Flutter Web không có appsettings.json. [Tạo site IIS](https://learn.microsoft.com/en-us/powershell/module/webadministration/new-website) · [Tạo HTTPS binding](https://learn.microsoft.com/en-us/powershell/module/webadministration/new-webbinding)

### Khai báo đích đã xác minh

File [iis-target.example.json](iis-target.example.json) đã điền các giá trị IIS đã xác minh. Trên server, dùng PowerShell admin để tạo D:\Deployments\Beetaskee\iis-target.json. Dùng projectId trong cấu hình SDK của Firebase Web app đã đưa vào biến BEETASKEE_FIREBASE_WEB_CONFIG. Cập nhật danh sách nếu thêm site, pool hoặc hostname trỏ vào cùng physical path.

~~~powershell
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath 'D:\' -PathType Container)) { throw 'Backup drive D: is unavailable.' }
$deployRoot = 'D:\Deployments\Beetaskee'
$firebaseProjectId = (Read-Host 'Project ID from the Beetaskee Firebase Web config').Trim()
if ($firebaseProjectId -notmatch '^[a-z][a-z0-9-]+$') { throw 'Enter the real Firebase project ID.' }
$productionPath = 'C:\web\beetaskee'
$legacyBundleSha256 = ''
if (-not (Test-Path -LiteralPath (Join-Path $productionPath 'beetaskee-release.json'))) {
    $legacyBundleSha256 = (Get-FileHash -LiteralPath (Join-Path $productionPath 'main.dart.js')).Hash
}
$target = @{
    productionPath    = $productionPath
    firebaseProjectId = $firebaseProjectId
    legacyBundleSha256 = $legacyBundleSha256
    sites             = @('beetaskee')
    appPools          = @('beetaskee')
    healthHosts       = @('https://beetaskee.com/')
    protectedDirs     = @()
    protectedFiles    = @()
}
New-Item -ItemType Directory -Path $deployRoot -Force | Out-Null
$targetFile = Join-Path $deployRoot 'iis-target.json'
if (Test-Path -LiteralPath $targetFile) { throw "Edit the existing configuration: $targetFile" }
$target | ConvertTo-Json | Set-Content -LiteralPath $targetFile -Encoding UTF8
~~~

Nếu iis-target.json đã được tạo trước đó và bản đang chạy chưa có marker, bổ sung trường legacyBundleSha256 bằng kết quả của Get-FileHash trên main.dart.js trong thư mục production đã xác minh. Giữ lại giá trị này để có thể rollback về bản cũ.

CI luôn bảo vệ web.config và thư mục logs. Ảnh CCCD và ảnh hồ sơ nằm trên Firebase Storage. Nếu IIS hiện chứa file riêng hoặc thư mục cục bộ như uploads, exports hay Keys, thêm đường dẫn tương đối vào protectedDirs hoặc protectedFiles trước khi bật Deploy. Có thể dùng **Inspect Production Server (read-only)** để xem file chỉ có trên production và file khác nội dung.

## 4. Chạy BackupOnly, rồi bật Deploy

1. Chạy **Build Beetaskee** trên main với BEETASKEE_DEPLOY_MODE trống hoặc BackupOnly. Xác nhận log có **Config check OK**, **Snapshot verified**, số file backup khớp và **RESULT: SUCCESS (BackupOnly)**.
2. Khi ít người dùng, đặt repository variable **BEETASKEE_DEPLOY_MODE** thành **Deploy** và chạy lại **Build Beetaskee**. Kiểm tra log cho từng hostname, bản release đúng và **RESULT: SUCCESS (Deploy)**. Sau đó mở website để thử đăng nhập và luồng chọn ảnh. Mỗi lần push main sẽ deploy chừng nào biến còn là Deploy.
3. Khi health check sau khi copy thất bại, script thử phục hồi backup của lần chạy đó và kiểm tra lại các host. Mỗi lần chạy lưu transcript tại D:\Deployments\Beetaskee\logs và lưu backup tại D:\Deployments\Beetaskee\backup.

## 5. Tạm dừng deploy hoặc rollback

Đổi **BEETASKEE_DEPLOY_MODE** về **BackupOnly** trước để các lần chạy sau chỉ backup. Đợi workflow deploy đang chạy kết thúc trước khi rollback. Mở PowerShell admin trên server.

~~~powershell
$rollback = 'D:\Deployments\Beetaskee\Rollback-Production.ps1'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $rollback -List
$backupName = Read-Host 'Backup name from the list'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $rollback -BackupName $backupName
~~~

Nhập YES sau khi kiểm tra nguồn và đích. Xác nhận health check của từng hostname và **RESULT: SUCCESS**. Bật lại Deploy khi sẵn sàng.
