param(
    [string]$Task = "assembleDebug"
)

$ErrorActionPreference = "Stop"

# Local workaround for this PC:
# - keep Gradle user home / project cache under %TEMP% (deletion is reliable there)
# - build through an ASCII junction so AGP does not reject non-ASCII project paths
# - relocate Gradle build directories into %TEMP%
$proj = $PSScriptRoot
$gh = Join-Path $env:TEMP "gradle-home-qinglan"
$pc = Join-Path $env:TEMP "qinglan-android-project-cache"
$link = Join-Path $env:TEMP "qlandroid-src"
$bdir = (Join-Path $env:TEMP "qinglan-android-build").Replace('\', '/')
$init = Join-Path $env:TEMP "relocate-build.gradle"

New-Item -ItemType Directory -Force -Path $gh, $pc | Out-Null

if (Test-Path -LiteralPath $link) {
    cmd /c rmdir "$link" | Out-Null
}
New-Item -ItemType Junction -Path $link -Target $proj | Out-Null

@"
allprojects {
    layout.buildDirectory.set(file('$bdir/' + project.name))
}
"@ | Set-Content -LiteralPath $init -Encoding UTF8

$env:JAVA_HOME = "C:\Program Files\Java\jdk-21.0.12.1"
$env:ANDROID_HOME = "C:\App"
$env:GRADLE_USER_HOME = $gh

$gradle = "C:\Users\张辰宇\.gradle\tools\gradle-8.13\bin\gradle.bat"
if (-not (Test-Path -LiteralPath $gradle)) {
    $gradle = Join-Path $proj "gradlew.bat"
}

Set-Location -LiteralPath $link
& $gradle $Task --console=plain --no-daemon --project-cache-dir $pc -I $init
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$apkSrc = Join-Path $env:TEMP "qinglan-android-build\app\outputs\apk\debug\app-debug.apk"
$apkDst = Join-Path (Split-Path $proj -Parent) "QinglanChatAndroid-debug.apk"
if (Test-Path -LiteralPath $apkSrc) {
    Copy-Item -LiteralPath $apkSrc -Destination $apkDst -Force
    Write-Host "APK: $apkDst"
}