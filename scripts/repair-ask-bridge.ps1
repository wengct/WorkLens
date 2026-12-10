[CmdletBinding()]
param(
    [string]$ExecutablePath = (Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)) '.local\bin\ask-bridge.exe'),
    [string]$BuildDirectory = (Join-Path ([IO.Path]::GetTempPath()) ('worklens-ask-bridge-' + [Guid]::NewGuid().ToString('N'))),
    [switch]$BuildOnly
)

$ErrorActionPreference = 'Stop'
$baseCommit = '7d4731f60f300f7cf3b98a5a92137144a17f98e9'
$patchedVersion = 'ask-bridge 0.4.0+worklens.composer.1'
$patchPath = Join-Path $PSScriptRoot 'patches\ask-bridge-0.4.0-composer.patch'
$BuildDirectory = [IO.Path]::GetFullPath($BuildDirectory)
$ExecutablePath = [IO.Path]::GetFullPath($ExecutablePath)

foreach ($command in @('git', 'cargo', 'node', 'npm')) {
    if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
        throw "找不到 $command。請先安裝 Git、Rust 與 Node.js。"
    }
}
if (Test-Path -LiteralPath $BuildDirectory) {
    throw '建置目錄已存在，請指定新的空白路徑；不會刪除或修改既有 checkout。'
}
if (-not $BuildOnly) {
    if (-not (Test-Path -LiteralPath $ExecutablePath -PathType Leaf)) { throw '找不到要修復的 ask-bridge 執行檔。' }
    $version = & $ExecutablePath --version
    if ($LASTEXITCODE -ne 0) { throw '無法讀取 ask-bridge 版本。' }
    if ($version.Trim() -eq $patchedVersion) { Write-Output '此執行檔已套用修復。'; return }
    if ($version.Trim() -ne 'ask-bridge 0.4.0') { throw '此補丁僅適用於 ask-bridge 0.4.0，不會覆蓋其他版本。' }
}

& git clone --depth 1 --branch v0.4.0 https://github.com/doggy8088/ask-bridge.git $BuildDirectory
if ($LASTEXITCODE -ne 0) { throw '下載 ask-bridge 原始碼失敗。' }
$actualCommit = & git -C $BuildDirectory rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $actualCommit.Trim() -ne $baseCommit) { throw '原始碼版本不符合補丁基準。' }
& git -C $BuildDirectory apply --check $patchPath
if ($LASTEXITCODE -ne 0) { throw '補丁檢查失敗。' }
& git -C $BuildDirectory apply $patchPath
if ($LASTEXITCODE -ne 0) { throw '套用補丁失敗。' }

Push-Location $BuildDirectory
try {
    & cargo fmt --all -- --check
    if ($LASTEXITCODE -ne 0) { throw 'Rust 格式檢查失敗。' }
    & npm install --no-save --package-lock=false --ignore-scripts --no-audit --no-fund playwright-core@1.65.2
    if ($LASTEXITCODE -ne 0) { throw '安裝瀏覽器測試工具失敗。' }
    & node --test tests/composer-browser.test.cjs
    if ($LASTEXITCODE -ne 0) { throw '輸入框瀏覽器回歸測試失敗，未安裝。請確認已安裝 Google Chrome。' }
    & cargo build --locked --release --bin ask-bridge
    if ($LASTEXITCODE -ne 0) { throw '編譯 ask-bridge 失敗，未安裝。' }
} finally { Pop-Location }

$builtExecutable = Join-Path $BuildDirectory 'target\release\ask-bridge.exe'
$version = & $builtExecutable --version
if ($LASTEXITCODE -ne 0 -or $version.Trim() -ne $patchedVersion) { throw '修復版本驗證失敗，未安裝。' }
if ($BuildOnly) { Write-Output "已建置並通過測試：$builtExecutable"; return }

$backupPath = $ExecutablePath + '.before-composer-fix-' + [Guid]::NewGuid().ToString('N') + '.bak'
Copy-Item -LiteralPath $ExecutablePath -Destination $backupPath -ErrorAction Stop
try {
    Copy-Item -LiteralPath $builtExecutable -Destination $ExecutablePath -Force -ErrorAction Stop
    $installedVersion = & $ExecutablePath --version
    if ($LASTEXITCODE -ne 0 -or $installedVersion.Trim() -ne $patchedVersion) { throw '安裝後版本驗證失敗。' }
} catch {
    Copy-Item -LiteralPath $backupPath -Destination $ExecutablePath -Force -ErrorAction Stop
    throw
}
Write-Output "已安裝：$ExecutablePath"
Write-Output "原執行檔備份：$backupPath"
