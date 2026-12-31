using namespace System.Windows.Automation
# 每次只处理一条。默认只核验，-Live 录音并记录真实出分，不提交。
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Work,
    [Parameter(Mandatory)][string]$Folder,
    [Parameter(Mandatory)][string]$Page,
    [Parameter(Mandatory)][string]$Title,
    [Parameter(Mandatory)][ValidateRange(1,10000)][int]$Row,
    [Parameter(Mandatory)][ValidateRange(1,100)][int]$Goal,
    [Parameter(Mandatory)][ValidateRange(-1,100)][int]$ExpectedScore,
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_-]+$')][string]$Style,
    [string]$PreviousStyle,
    [Parameter(Mandatory)][string]$Change,
    [ValidateRange(200,3000)][int]$WarmupMs=650,
    [switch]$SaveEvidence,
    [switch]$Live
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,WindowsBase,System.Windows.Forms,System.Drawing
Import-Module "$PSScriptRoot/reading_analysis.psm1" -Force
. "$PSScriptRoot/reading_session.ps1"
. "$PSScriptRoot/role_audio.ps1"
$Folder = (Resolve-Path -LiteralPath $Folder).Path
$tag = Split-Path $Folder -Leaf
$lines = @(Get-Content -Raw -LiteralPath "$Folder/text.json" | ConvertFrom-Json)
if ($Row -gt $lines.Count -or $ExpectedScore -eq 0 -or $ExpectedScore -ge $Goal) { throw '行号错误、真实零分待查或已达标' }
$file = Join-Path $Folder ('{0:d2}_{1}.wav' -f $Row,$Style)
if (!(Test-Path -LiteralPath $file -PathType Leaf)) {throw '缺少已核实的音频'}
$pending = Join-Path $Folder "pending-$Row.json"
if (Test-Path -LiteralPath $pending) {throw "该行有待核验录音，先查停止状态及回执。$pending"}
$windows = @(Get-Process msedge | Where-Object { $_.MainWindowHandle -and $_.MainWindowTitle -match '清华社英语在线' })
if ($windows.Count -ne 1) {throw '课程窗口不唯一'}
$handle = $windows[0].MainWindowHandle
$feedback = "$PSScriptRoot/reading_feedback.ps1"
$query = @{ Folder=$Folder; Page=$Page; Title=$Title; Row=$Row; Goal=$Goal }
if ($ExpectedScore -gt 0) {
    if (!$PreviousStyle) { throw '缺少当前已评分样式' }
    & $feedback @query -Score $ExpectedScore -Style $PreviousStyle -CheckNext $Style
}
function Read-RecordingRow {
    Get-EltReadingRow @(Get-EltView $handle) $Page $Title $lines $Row
}

function Invoke-RecordingControl($State) {
    $m = $State.Mic
    $el = $m.Item
    if (!$State.Matched -or $el.Current.IsOffscreen -or !$el.Current.IsEnabled -or
        $el.Current.BoundingRectangle -ne $m.Box -or $el.Current.Name -ne $m.Name) { throw '控件移动、不可见或原文不符' }
    $el.GetCurrentPattern([InvokePattern]::Pattern).Invoke()
}

function Get-CurrentPanel([int]$Value) {
    $panel = Get-EltAnalysis @query -Score $Value -Open -ReadColors
    if ($panel.Status -ne 'ready') { throw "请核对本行解析，$($panel.Reason)" }
    $panel
}

$before = Read-RecordingRow
Assert-EltReadingStart $before $ExpectedScore $Goal
$stream = New-Object -ComObject SAPI.SpFileStream
$stream.Open($file,0,$false)
$guard = $null
try {
    $length = $stream.Seek(0,2)
    if ($stream.Format.Type -ne 22 -or $length -le 0 -or $length % 2) {throw '要求非空 22050 Hz 单声道 16 位 PCM'}
    [void]$stream.Seek(0,0)
    if (!$Live) {
        "只读预检通过，第 $Row 条 $($lines[$Row-1])，WAV 时长 $([math]::Round($length/44100,2)) 秒。未启动录音或播放。"
        return
    }
    $created = $false
    $guard = [Threading.Mutex]::new($false, 'Local\TsinghuaEltRolePlayback', [ref]$created)
    if (!$created) { throw '已有逐句或角色扮演发送进程' }
    $voice = New-EltCableVoice $Work
    $baseline = $null
    if ($ExpectedScore -gt 0) {
        $baseline = Get-CurrentPanel $ExpectedScore
        $saved = Get-Content -LiteralPath "$Folder/feedback.jsonl" -Encoding utf8 | ConvertFrom-Json |
            Where-Object { $_.row -eq $Row -and $_.tag -eq $tag -and $_.page -eq $Page -and
                $_.title -eq $Title -and $_.text -ceq $lines[$Row-1] } | Select-Object -Last 1
        $colors = if ($saved.orange.Count) { $saved.orange -join ' ' } else { 'none' }
        if (!$saved -or $saved.style -ne $PreviousStyle -or $saved.score -ne $ExpectedScore -or
            ($saved.metrics -join '/') -ne (Get-EltPanelMetrics $baseline) -or
            ($baseline.OrangeHint -and $baseline.OrangeHint -ne $colors)) { throw '当前分项或词色与复盘不一致，先复核' }
    }
    $attempt = [ordered]@{
        page=$Page; title=$Title; row=$Row; text=$lines[$Row-1]; goal=$Goal
        style=$Style; change=$Change; previous=$ExpectedScore; previousStyle=$PreviousStyle
        sha256=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
        started=(Get-Date -Format o); priorMetrics=(Get-EltPanelMetrics $baseline); priorColors=$baseline.OrangeHint
    }
    Assert-EltCable $voice @(Get-EltAudioDevices) -RequireCapture
    $before = Read-RecordingRow
    Assert-EltReadingStart $before $ExpectedScore $Goal
    # 进程被强制终止时 finally 可能来不及运行。先标待核验，阻止再发一次。
    $out = [IO.File]::Open($pending, 'CreateNew', 'Write', 'None')
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes(($attempt | ConvertTo-Json -Compress))
        $out.Write($bytes,0,$bytes.Length)
    } finally { $out.Dispose() }
    $started = $false
    $stopState = $null
    try {
        Invoke-RecordingControl $before
        for ($i=0; $i -lt 15; $i++) {
            Start-Sleep -Milliseconds 90
            $state = Read-RecordingRow
            if (Test-EltOwnRecording $state) { $started=$true; break }
        }
        if (!$started) {throw '未核实本行启动'}
        # Edge 显示“停止”时采集可能还没就绪。留出首词缓冲，再检查归属和路由。
        Start-Sleep -Milliseconds $WarmupMs
        if (!(Test-EltOwnRecording (Read-RecordingRow))) {throw '发声前状态改变'}
        Assert-EltCable $voice @(Get-EltAudioDevices) -RequireCapture
        [void]$voice.SpeakStream($stream,0)
    } finally {
        $stopState = Wait-EltReadingStopped {Read-RecordingRow} {param($s) Invoke-RecordingControl $s} $started
    }

    $progress = @{Grading=[bool]$stopState.Grading; Count=0; Score=-1}
    $receipt = $null
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt 22) {
        $now = Read-RecordingRow
        if ($now.Stops) {throw '又出现活动录音，请立即核实'}
        $receipt = Update-EltReadingProgress $progress $now $ExpectedScore
        if ($receipt) {break}
        if ($progress.Count -ge 3 -and $timer.Elapsed.TotalSeconds -ge 5 -and $baseline) {
            $current = Get-CurrentPanel $ExpectedScore
            $delta = Compare-EltReadingPanel $baseline $current
            if ($delta -eq 'metrics') { $receipt='metrics'; break }
            if ($delta -eq 'colors') {
                Write-Warning "同分且分项相同，词色提示由 $($baseline.OrangeHint) 变为 $($current.OrangeHint)。请对照两轮画面人工复核，未计入日志。"
                break
            }
        }
        Start-Sleep -Milliseconds 120
    }
    if (!$receipt) { throw "未取得本轮独立回执，已保留 $pending 。核对本行解析和录音状态，不重发。" }
    $last = $progress.Score
    $final = Read-RecordingRow
    if ($final.Stops -or $final.Busy -or !$final.Matched -or !$final.HasResult -or $final.Score -ne $last) {
        throw '记录前该行状态改变，请核对待核验文件'
    }
    Add-Content -LiteralPath "$Folder/attempts.txt" -Value "$tag $Row $Style $last" -Encoding utf8
    $receiptName = "receipt-$Row-$(Get-Date -Format yyyyMMddHHmmssfff)-$receipt-$last.json"
    Rename-Item -LiteralPath $pending -NewName $receiptName -ErrorAction Stop
    "RESULT $Row $Style $last ($receipt)"
    if ($last -ge $Goal) {
        & $feedback @query -Score $last -Style $Style -Change $Change -Save
    } elseif ($last -gt 0) {
        $png = if ($SaveEvidence) { Join-Path $Folder "review-$Row-$Style-$(Get-Date -Format yyyyMMddHHmmssfff).png" }
        & $feedback @query -Score $last -Style $Style -Change $Change -Evidence $png
    } else {throw '真实零分，请先检查录音质量和时序'}
} finally {
    try {$stream.Close()} finally {if ($guard) {$guard.Dispose()}}
}
