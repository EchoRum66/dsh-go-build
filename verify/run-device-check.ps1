# 真机（arm64 手机）一键检测：装包 → 启动 → 抓 rootfs 解包进度 → 截图 → 收 logcat。
#
#   powershell -ExecutionPolicy Bypass -File verify/run-device-check.ps1 -Apk D:\path\app-arm64-release.apk
#
# 需要：手机开 USB 调试并授权本机；adb 在 D:\android_sdk\platform-tools\adb.exe。

param(
  [string]$Apk = "",
  [string]$Package = "io.github.echorum66.whalebox.test",
  [int]$UnpackTimeoutMinutes = 15
)

$ErrorActionPreference = "Stop"
$adb = "D:\android_sdk\platform-tools\adb.exe"
$root = Split-Path -Parent $PSScriptRoot
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$out = Join-Path $root "verify\run-$stamp"
New-Item -ItemType Directory -Force -Path $out | Out-Null

if (-not (Test-Path $adb)) { throw "adb 不在 $adb" }

function Devices { (& $adb devices) | Select-Object -Skip 1 | Where-Object { $_ -match "\sdevice$" } }
function Shot($name) {
  & $adb exec-out screencap -p > (Join-Path $out "$name.png")
  Write-Host "截图: $name.png"
}

$list = @(Devices)
if ($list.Count -eq 0) { throw "没有已授权的设备。插 USB、开 USB 调试，然后在手机上点“允许”。" }
if ($list.Count -gt 1) {
  Write-Host "检测到多台设备，用第一台："
  $list | ForEach-Object { Write-Host "  $_" }
}

& $adb shell getprop ro.product.cpu.abi
& $adb shell getprop ro.build.version.release

if (-not $Apk) {
  $candidates = @(
    (Join-Path $root "verify\app-arm64-release.apk"),
    (Join-Path $root "app\build\app\outputs\flutter-apk\app-arm64-release.apk")
  ) | Where-Object { Test-Path $_ }
  if (-not $candidates) { throw "找不到 arm64 包；用 -Apk 指定。" }
  $Apk = $candidates[0]
}
Write-Host "安装: $Apk"
& $adb install -r $Apk

& $adb logcat -c
& $adb shell monkey -p $Package -c android.intent.category.LAUNCHER 1 | Out-Null
Start-Sleep -Seconds 20
Shot "00-first-frame"

# 首启解包 149 MB rootfs：白屏 3–10 分钟是正常的，看解包日志而不是看屏幕。
& $adb logcat -v time > (Join-Path $out "logcat.txt") &
$logcatJob = Get-Job | Select-Object -Last 1
$deadline = (Get-Date).AddMinutes($UnpackTimeoutMinutes)
$ready = $false
while ((Get-Date) -lt $deadline) {
  Start-Sleep -Seconds 30
  & $adb logcat -d -v brief | Select-String -Pattern "rootfs|proot|unpack" | Select-Object -Last 3 |
    ForEach-Object { Write-Host $_.Line }
  $state = & $adb shell dumpsys activity activities 2>$null | Select-String -Pattern "mResumedActivity" | Select-Object -First 1
  if ($state -and $state.Line -match $Package) { $ready = $true; break }
}
Write-Host "主界面已在前台: $ready"
Shot "01-after-unpack"

# 12 项里能自动抓的：桌面图标、底栏、加号面板、设置入口。
& $adb shell input keyevent KEYCODE_HOME; Start-Sleep -Seconds 3; Shot "02-launcher-icon"
& $adb shell monkey -p $Package -c android.intent.category.LAUNCHER 1 | Out-Null; Start-Sleep -Seconds 6
Shot "03-home"

# 12 项清单（逐项人工看截图，失败项附 logcat 片段）：
#  1 首启不报环境不完整      2 桌面图标        3 英文系统下仍中文    4 无日文字形
#  5 底栏四项                6 键盘弹起        7 无胶囊气泡          8 加号分页
#  9 主题包（设置›外观）    10 市场双列排版   11 桥拍照              12 岛屿渲染

& $adb logcat -d -v time | Select-String -Pattern "FATAL|AndroidRuntime|whalebox" |
  Set-Content (Join-Path $out "crash.txt")
Write-Host "产物目录: $out"
