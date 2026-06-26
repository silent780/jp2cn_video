# ============================================================
# run_pipeline.ps1 - Run jp2zh pipeline in WSL from PowerShell
# Examples:
#   .\run_pipeline.ps1 -Video "D:\Videos\episode01.mkv"
#   .\run_pipeline.ps1 -Video "D:\Videos\" -Recursive
# ============================================================
param(
    [Parameter(Mandatory = $true, HelpMessage = "Input Windows video file or folder path")]
    [string]$Video,

    [switch]$Recursive,

    [ValidateSet("galtransl", "sakura", "hymt")]
    [string]$Translator = "galtransl",

    [ValidateSet("qwen", "whisper")]
    [string]$Asr = "qwen",

    [string]$ExtraArgs = ""
)

$ErrorActionPreference = "Stop"

$RepoRoot = $PSScriptRoot

function ConvertTo-WslPath {
    param([string]$WinPath)
    $resolved = (Resolve-Path -LiteralPath $WinPath).Path
    if ($resolved -match '^([A-Za-z]):\\(.*)$') {
        $drive = $Matches[1].ToLower()
        $rest = $Matches[2] -replace '\\', '/'
        return "/mnt/$drive/$rest"
    }
    throw "Path is not a local Windows path: $WinPath"
}

try {
    $null = wsl --status 2>&1
}
catch {
    Write-Error "WSL is not available. Please install/enable WSL2 with Ubuntu-22.04"
    exit 1
}

$WslVideo = ConvertTo-WslPath $Video
$WslRepo = ConvertTo-WslPath $RepoRoot

$PythonCmd = "source .venv/bin/activate && python scripts/video_to_zh_srt.py"
$PythonCmd += " `"$WslVideo`""
$PythonCmd += " --translator $Translator --asr $Asr"
if ($Recursive) { $PythonCmd += " --recursive" }
if ($ExtraArgs) { $PythonCmd += " $ExtraArgs" }

$FullCmd = "cd `"$WslRepo`" && $PythonCmd"

Write-Host ""
Write-Host "=== jp2zh-video-subs ===" -ForegroundColor Cyan
Write-Host "Input: $Video"
Write-Host "ASR: $Asr  Translator: $Translator"
Write-Host ""

$startTime = Get-Date
Write-Host ("Start: " + $startTime.ToString("yyyy-MM-dd HH:mm:ss")) -ForegroundColor DarkGray

wsl -d Ubuntu-22.04 -- bash -lc $FullCmd
$wslExitCode = $LASTEXITCODE

$endTime = Get-Date
$elapsed = New-TimeSpan -Start $startTime -End $endTime
$elapsedText = "{0:00}:{1:00}:{2:00}" -f [int]$elapsed.TotalHours, $elapsed.Minutes, $elapsed.Seconds

Write-Host ""
Write-Host ("End:   " + $endTime.ToString("yyyy-MM-dd HH:mm:ss")) -ForegroundColor DarkGray
Write-Host ("Elapsed: " + $elapsedText) -ForegroundColor Yellow

if ($wslExitCode -eq 0) {
    Write-Host "Done. Output subtitles are in outputs/." -ForegroundColor Green
}
else {
    Write-Error "Pipeline failed with exit code $wslExitCode"
    exit $wslExitCode
}
