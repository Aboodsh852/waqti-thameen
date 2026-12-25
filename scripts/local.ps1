# The Android build ON THIS LAPTOP (8 GB RAM), kept very light: one Gradle worker, one small test JVM, no daemon, idle priority.
# Run it under the lock the app sessions share (D:/public-builds/RULES.md).
#   powershell -File scripts/local.ps1 -Tasks ':app:testReleaseUnitTest'
#   powershell -File scripts/local.ps1 -Walks '*.WalkTest'          the walk through every screen, pictures in .ci/shots
#   powershell -File scripts/local.ps1 -Tasks ':app:assembleRelease' the release APK, unsigned, in .ci/build
param([string]$Tasks = '', [string]$Walks = '', [switch]$Online, [double]$Need = 1.3)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot; $android = Join-Path $root 'android'; $ci = Join-Path $root '.ci'
New-Item -ItemType Directory -Force $ci, (Join-Path $ci 'shots'), (Join-Path $ci 'build') | Out-Null
if (-not $env:JAVA_HOME) { $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr' }
if (-not $env:ANDROID_HOME) { $env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk" }
for ($i = 0; $i -lt 60; $i++) { $free = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1); if ($free -ge $Need) { break }; Start-Sleep 10 }
Write-Host "Free memory: $free GB"; if ($free -lt $Need) { Write-Host "Under $Need GB free"; exit 2 }
[string[]]$list = @($Tasks -split ',' | Where-Object { $_ } | ForEach-Object { $_.Trim() })
if ($Walks) { $list += ':app:testDebugUnitTest'; foreach ($w in $Walks -split ',') { $list += @('--tests', $w.Trim()) } }
$list += @('--no-daemon', '--max-workers=1', '--console=plain', '"-Dorg.gradle.jvmargs=-Xmx1400m -XX:MaxMetaspaceSize=512m -XX:+UseSerialGC -Dfile.encoding=UTF-8"', '-Pkotlin.compiler.execution.strategy=in-process', '-PlightBuild')
if (-not $Online) { $list += '--offline' }
$log = Join-Path $ci 'local-build.txt'; $start = Get-Date
$p = Start-Process -FilePath (Join-Path $android 'gradlew.bat') -ArgumentList $list -WorkingDirectory $android -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle; try { $p.PriorityClass = 'Idle' } catch {}
while (-not $p.HasExited) {
  Get-CimInstance Win32_Process -Filter "Name='java.exe'" | Where-Object { $_.CommandLine -like '*gradle*' } | ForEach-Object { try { $j = Get-Process -Id $_.ProcessId; if ($j.PriorityClass -ne 'Idle') { $j.PriorityClass = 'Idle' } } catch {} }
  Start-Sleep -Seconds 4
}
$p.WaitForExit()
if ($Walks) {
  $out = Join-Path $ci 'shots'
  foreach ($d in 'walk', 'reader-qa') { $s = Join-Path $android "app\build\$d"; if (Test-Path $s) { Copy-Item (Join-Path $s '*') $out -Recurse -Force } }
  Copy-Item (Join-Path $android 'app\build\test-results\testDebugUnitTest\*.xml') $out -Force -ErrorAction SilentlyContinue
}
$apk = Join-Path $android 'app\build\outputs\apk\release\app-release-unsigned.apk'
if ($Tasks -like '*assembleRelease*' -and $p.ExitCode -eq 0) { Copy-Item $apk (Join-Path $ci 'build\app-release-unsigned.apk') -Force }
Write-Host ("exit $($p.ExitCode) after " + [math]::Round(((Get-Date) - $start).TotalMinutes, 1) + ' min')
Get-Content $log | Select-String -Pattern '^e: |FAILED|BUILD |went wrong|tests completed' | Select-Object -First 40 | ForEach-Object { $_.Line }
if ($p.ExitCode -ne 0) { Get-Content "$log.err" -Tail 30 }
exit $p.ExitCode
