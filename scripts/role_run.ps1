# 默认只核验和预加载。-Replay 按离线提示演练。-Observe 只读。仅 -Live 可发声。
[CmdletBinding(DefaultParameterSetName='Check')]
param(
    [Parameter(Mandatory)][string]$PlanPath,
    [Parameter(Mandatory,ParameterSetName='Replay')][string]$Replay,
    [Parameter(Mandatory,ParameterSetName='Observe')][switch]$Observe,
    [Parameter(Mandatory,ParameterSetName='Live')][switch]$Live,
    [Parameter(Mandatory,ParameterSetName='Live')][string]$Work,
    [ValidateRange(10,3600)][int]$TimeoutSec=240,
    [ValidateRange(20,500)][int]$PollMs=60,
    [string]$LogPath
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\role_audio.ps1"
. "$PSScriptRoot\role_view.ps1"
$mode = $PSCmdlet.ParameterSetName.ToLowerInvariant()
$planFile = (Resolve-Path -LiteralPath $PlanPath).ProviderPath
$folder = Split-Path $planFile -Parent
$plan = Get-Content -LiteralPath $planFile -Encoding utf8 -Raw | ConvertFrom-Json
$original = Get-Content -LiteralPath (Join-Path $folder 'dialogue.json') -Encoding utf8 -Raw | ConvertFrom-Json
if ($plan.ready -isnot [bool] -or !$plan.ready -or !$plan.role -or !$plan.page -or
    $plan.page -ne $original.page -or $plan.turns.Count -ne $original.turns.Count -or
    !$original.selectable -or $plan.role -cnotin $original.selectable) {
    throw '计划未就绪或与当前对话不符，请重建计划'
}
$clips = @{}
$own = @()
for ($i=0; $i -lt $plan.turns.Count; $i++) {
    $t = $plan.turns[$i]
    $ref = $original.turns[$i]
    if ($t.turn -ne ($i+1) -or $t.role -cne $ref.role.Trim() -or $t.text -cne $ref.text.Trim()) {
        throw "第 $($i+1) 轮与当前对话不符"
    }
    if ($t.role -ceq $plan.role) {
        $own += $i+1
        $clips[($i+1)] = Read-EltRoleStream $t
    } elseif ($t.wav) { throw '对方轮次不得绑定发送文件' }
}
if (!$own.Count -or $own.Count -eq $plan.turns.Count) { throw '角色轮次不完整' }
Write-Output "$($plan.page) 角色 $($plan.role)，已预加载全局轮次 $($own -join ', ')"
if ($mode -eq 'check') { return }
if (($mode -eq 'live' -and !$Live) -or ($mode -eq 'observe' -and !$Observe)) { throw '请明确运行模式' }

function Write-EltRunEvent([string]$Action, [long]$At, [int]$Turn=0, [string]$Note='') {
    $item = [ordered]@{event=$Action; ms=$At; turn=$Turn}
    if ($Action -eq 'plan') {
        $item.mode = $mode
        $item.run_id = $runId
        $item.plan = $plan
    }
    if ($Note) { $item.signal = $Note }
    $log.WriteLine(($item | ConvertTo-Json -Depth 10 -Compress))
}

if ($mode -eq 'replay') {
    $frames = @(Get-Content -LiteralPath $Replay -Raw -Encoding utf8 | ConvertFrom-Json)
    if (!$frames.Count) { throw '演练需要按时间排列的 JSON 提示数组' }
}
if ($mode -eq 'live') {
    # 必须先审阅 work/mix.cs。这里只调用 Mixer.Sessions，不改默认设备。
    $voice = New-EltCableVoice $Work
    $devices = @(Get-EltAudioDevices)
    Assert-EltCable $voice $devices
    $initial = Get-EltRoleView -Plan $plan
    if (!$initial.preStart) { throw '未确认开场前的选角弹窗和 Start，不从中间接入' }
}
$runId = [guid]::NewGuid().ToString('N')
if (!$LogPath) { $LogPath = Join-Path $folder "role-$mode-$runId.jsonl" }
$LogPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LogPath)
$log = [IO.StreamWriter]::new([IO.File]::Open($LogPath,'CreateNew','Write','Read'),[Text.UTF8Encoding]::new($false))
$log.AutoFlush = $true
$clock = [Diagnostics.Stopwatch]::StartNew()
$index = $pos = $playing = $lastTurn = $lastTime = $now = $simDone = 0
$seen = ''
$terminal = $false
$guard = $null
try {
    Write-EltRunEvent plan 0
    if ($Live) {
        $created = $false
        $guard = [Threading.Mutex]::new($false, 'Local\TsinghuaEltRolePlayback', [ref]$created)
        if (!$created) { throw '已有角色扮演发送进程，不能重复启动' }
    }
    Write-Output "模式 $mode，日志 $LogPath"
    if ($Live) { Write-Output '音频已备好，等候当前页的本人录音信号。脚本不会点击 Start 或 Submit。' }
    while (!$terminal) {
        if ($mode -eq 'replay') {
            if ($index -ge $frames.Count) { break }
            $view = $frames[$index++]
            if ($null -eq $view.ms -or [long]$view.ms -lt $lastTime) { throw '演练时间须单调递增' }
            $now = [long]$view.ms
        } else {
            if ($index++) { Start-Sleep -Milliseconds $PollMs }
            $view = Get-EltRoleView -Plan $plan
            $now = $clock.ElapsedMilliseconds
        }
        $lastTime = $now
        if ($playing -and $now -ge $TimeoutSec*1000 -and ($Live -or $simDone -gt $TimeoutSec*1000)) {
            throw '对话超时，未能在截止前确认播放完成'
        }
        $n = [int]$view.turn
        $state = $view.state
        if ($playing) {
            $finished = if ($Live) { $voice.WaitUntilDone(0) } else { $now -ge $simDone }
            if ($finished) {
                $done = if ($Live) { $now } else { $simDone }
                Write-EltRunEvent done $done $playing
                $playing = 0
            } elseif ($Live) {
                Assert-EltCable $voice $devices -RequireCapture
            }
        }
        if ($now -ge $TimeoutSec*1000) { break }
        if ($state -notin 'waiting','own','partner','ended') { throw '提示状态无法识别' }
        if ($state -in 'own','partner') {
            if ($n -lt 1 -or $n -gt $plan.turns.Count -or
                (($state -eq 'own') -ne ($plan.turns[$n-1].role -ceq $plan.role))) {
                throw '检测到的发言方与计划不一致'
            }
        }
        if ($Observe) {
            if ("$state/$n/$($view.signal)" -ne $seen) {
                $seen = "$state/$n/$($view.signal)"
                Write-EltRunEvent $state $now $n $view.signal
            }
            if ($state -eq 'ended') { $terminal=$true }
            continue
        }
        if ($state -eq 'waiting') { continue }
        if ($state -eq 'ended') {
            if ($playing -or $pos -lt $own.Count) { throw '对话结束早于本人全部台词完成' }
            Write-EltRunEvent end $now 0 $view.signal
            $terminal=$true
            continue
        }
        if ($n -eq $lastTurn) { continue }   # 同一提示多帧只发送一次
        if ($n -lt $lastTurn -or $playing) { throw "轮次倒退或上一段未播完就切到第 $n 轮" }
        if ($pos -lt $own.Count -and $n -gt $own[$pos]) { throw "漏接第 $($own[$pos]) 轮，不能补播" }
        $lastTurn = $n
        if ($state -eq 'partner') {
            Write-EltRunEvent partner $now $n $view.signal
            continue
        }
        if ($pos -ge $own.Count -or $n -ne $own[$pos]) { throw '本人轮次错位' }
        Write-EltRunEvent cue $now $n $view.signal
        if ($Live) {
            $devices = @(Get-EltAudioDevices)
            Assert-EltCable $voice $devices -RequireCapture
            $checked = Get-EltRoleView -Plan $plan
            if ($checked.state -ne 'own' -or $checked.turn -ne $n) { throw '发送前录音提示已变化' }
            $now = $clock.ElapsedMilliseconds
            if ($now -ge $TimeoutSec*1000) { throw '发送前对话已超时' }
            $playing = $n
            [void]$voice.SpeakStream($clips[$n],1)
        } else {
            $playing = $n
            $simDone = $now + $plan.turns[$n-1].duration_ms
        }
        Write-EltRunEvent play $now $n
        $pos++
    }
    if (!$terminal) {
        if ($Observe) { Write-EltRunEvent timeout $now }
        elseif ($pos -eq $own.Count -and !$playing) {
            Write-EltRunEvent await-end $now
            Write-Output '本人台词已发送完，仍须核验整篇结束和本轮成绩。'
        } else { throw '超时或演练提示提前结束，本人轮次未完整发送' }
    }
} catch {
    if ($Live -or $Observe) { $now = $clock.ElapsedMilliseconds }
    Write-EltRunEvent abort $now $lastTurn $_.Exception.Message
    throw
} finally {
    try {
        if ($Live -and $playing) { [void]$voice.Speak('',3) }  # 清空本次未播完的队列
    } finally {
        if ($Live -and $guard) { $guard.Dispose() }
        $log.Dispose()
    }
}
