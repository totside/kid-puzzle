# 本機發布 Android 版：建置正式版 APK、驗證簽章、打 git tag、建立 GitHub Release 並上傳 APK。
# （網頁版仍由 GitHub Actions 的 deploy-web.yml 部署；Android 版從 2026-12 起不走 CI，與童行選一選相同。）
#
# 用法（專案根目錄）：.\tools\release.ps1 [-DryRun]
#   -DryRun：只建置與檢查，不打 tag、不推送、不建立 Release。
#
# 發布前：修改 pubspec.yaml 的 version（x.y.z+build），build 號必須比上一版大。
# 需要：android/key.properties（或對應的環境變數，見 android/app/build.gradle.kts）、Flutter、GitHub CLI（gh，已登入）。

param(
	[switch]$DryRun
)

# 不設成 Stop：Windows PowerShell 5.1 裡，外部程式（git、gradle、flutter）只要寫了任何 stderr（即使是警告或 2>$null），
# 在 Stop 模式下都會變成致命錯誤。外部程式一律以 $LASTEXITCODE 判斷成敗，PowerShell 指令另外加 -ErrorAction Stop。
$ErrorActionPreference = "Continue"
Set-Location (Split-Path $PSScriptRoot -Parent)

# 正式金鑰（TotSide，與童行選一選共用）憑證的 SHA-256 指紋；簽章不符就中止
$ExpectedCert = "a6fc41ba3d912da758e433ffef7ba203c14870074ef9c54629d2679f35bf1e5e"
$AppFileName = "kid-puzzle"
$AppTitle = "童行動動腦"

function Fail($msg) {
	Write-Host "✗ $msg" -ForegroundColor Red
	exit 1
}

# ---- 1. 工作目錄必須乾淨：APK 要對應到確切的 commit ----
$dirty = git status --porcelain
if ($dirty) {
	Fail "工作目錄有尚未提交的變更，請先提交：`n$($dirty -join "`n")"
}
$commit = (git rev-parse --short HEAD).Trim()

# ---- 2. 讀取版本號（pubspec.yaml 的 version: x.y.z+build），檢查 tag 不存在、build 號比上一版大 ----
$pubspec = Get-Content pubspec.yaml -Raw -Encoding UTF8
if ($pubspec -notmatch '(?m)^version:\s*([0-9A-Za-z.\-]+)\+(\d+)') { Fail "讀不到 pubspec.yaml 的 version（格式應為 x.y.z+build）" }
$version = $Matches[1]
$buildNumber = [int]$Matches[2]
$tag = "v$version"

git fetch --tags --quiet 2>$null
if (git tag --list $tag) { Fail "tag $tag 已經存在，請先修改 pubspec.yaml 的 version" }

# 上一個版本 tag（依版本號排序取最大）；沒有任何 tag（第一次發布）時是空的
$prevTag = git tag --list "v*" --sort=-v:refname | Select-Object -First 1
if ($prevTag) {
	$prevPubspec = (git show "${prevTag}:pubspec.yaml") -join "`n"
	if ($prevPubspec -match '(?m)^version:\s*[0-9A-Za-z.\-]+\+(\d+)') {
		$prevBuild = [int]$Matches[1]
		if ($buildNumber -le $prevBuild) { Fail "build 號 $buildNumber 沒有比上一版（$prevTag 的 $prevBuild）大，已安裝的使用者會無法更新" }
	}
	Write-Host "上一版：$prevTag"
}
Write-Host "準備發布 $tag（build $buildNumber，commit $commit）"

# ---- 3. 建置並驗證簽章 ----
flutter build apk --release
if ($LASTEXITCODE -ne 0) { Fail "建置失敗" }
$apk = "build/app/outputs/flutter-apk/app-release.apk"
if (-not (Test-Path $apk)) { Fail "找不到 APK：$apk" }

$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { Join-Path $env:LOCALAPPDATA "Android\Sdk" }
$buildTools = Get-ChildItem (Join-Path $sdk "build-tools") -Directory | Sort-Object { [version]$_.Name } | Select-Object -Last 1
$certs = & (Join-Path $buildTools.FullName "apksigner.bat") verify --print-certs $apk 2>$null
if ($LASTEXITCODE -ne 0) { Fail "apksigner 驗證失敗（APK 可能沒有簽章，請確認 android/key.properties）" }
$digest = ($certs | Select-String "certificate SHA-256 digest: (\w+)").Matches[0].Groups[1].Value
if ($digest -ne $ExpectedCert) { Fail "簽章憑證不符：$digest（預期 $ExpectedCert）。沒有 key.properties 時 Flutter 會退回 debug 金鑰，請確認設定" }
Write-Host "✓ 簽章正確"

$outDir = "build/release"
New-Item -ItemType Directory -Force $outDir -ErrorAction Stop | Out-Null
# 檔名固定（不含版本號）：GitHub 的 releases/latest/download/<檔名> 永遠指向最新版，官網的下載按鈕不必隨版本更新
$outApk = Join-Path $outDir "$AppFileName.apk"
Copy-Item $apk $outApk -Force -ErrorAction Stop
$apkHash = (Get-FileHash $outApk -Algorithm SHA256).Hash.ToLower()
$sizeMB = [math]::Round((Get-Item $outApk).Length / 1MB, 1)
Write-Host "✓ $outApk（$sizeMB MB，SHA-256 $apkHash）"

# ---- 4. 發布說明 ----
$notes = @"
## 安裝

1. 下載下方的 ``$AppFileName.apk``。
2. 在手機或平板上打開下載的檔案；第一次安裝時，系統會要求允許「安裝未知來源的應用程式」，允許後即可安裝。
3. 已經安裝舊版的話，直接安裝新版即可，設定與自訂圖庫會保留。

不想安裝的話，也可以直接在瀏覽器玩網頁版：<https://totside.github.io/kid-puzzle/>

## 確認安裝檔

- APK 的 SHA-256：``$apkHash``
- 簽章憑證的 SHA-256：``$ExpectedCert``
"@
$notesFile = Join-Path $outDir "notes-$tag.md"
# 不用 Out-File -Encoding utf8：Windows PowerShell 5.1 一定會加 BOM，GitHub 會因此認不出第一行的標題
[System.IO.File]::WriteAllText((Join-Path (Get-Location) $notesFile), $notes, (New-Object System.Text.UTF8Encoding $false))

if ($DryRun) {
	Write-Host "（DryRun：不打 tag、不推送、不建立 Release。發布說明在 $notesFile）"
	exit 0
}

# ---- 5. 打 tag、推送、建立 Release ----
git tag -a $tag -m "$AppTitle $version"
git push origin $tag
if ($LASTEXITCODE -ne 0) { Fail "推送 tag 失敗（tag 已在本機建立，可用 git tag -d $tag 刪除後重試）" }
gh release create $tag $outApk --title "$AppTitle $version" --notes-file $notesFile
if ($LASTEXITCODE -ne 0) { Fail "建立 Release 失敗（tag 已推送，可修正後用 gh release create 重試）" }
Write-Host "✓ 已發布 $tag" -ForegroundColor Green
