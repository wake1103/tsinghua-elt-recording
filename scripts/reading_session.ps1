# 单条跟读的状态检查，不连接桌面。用于实录和离线测试。
function Assert-EltReadingStart($State, [int]$Expected, [int]$Goal) {
    if (!$State.SubmittableLayout -or !$State.Matched -or $State.Stops -or $State.Busy -or
        $Expected -lt -1 -or $Expected -eq 0 -or $Expected -ge $Goal -or $State.Score -ne $Expected -or
        ($Expected -eq -1 -and !$State.Blank) -or ($Expected -gt 0 -and !$State.HasResult)) {
        throw "禁止启动，请复核页面、原文和已有成绩。实分 $($State.Score)，预期 $Expected，活动录音 $($State.Stops)，评分中 $($State.Busy)"
    }
}

function Test-EltOwnRecording($State) {
    $State.Matched -and $State.Mic.Name -eq '停止' -and $State.Stops -eq 1
}

function Wait-EltReadingStopped([scriptblock]$Read, [scriptblock]$Stop, [bool]$Observed) {
    # 调用启动时也可能抛错。只对确认属于本次的同一行发送一次停止，不盲点。
    $sent = $false
    $idle = 0
    $detail = ''
    for ($i=0; $i -lt 18; $i++) {
        if ($i) { Start-Sleep -Milliseconds 110 }
        try { $s = & $Read } catch { $detail = $_.Exception.Message; continue }
        if (!$s.Stops -and $s.Matched) {
            $idle++
            if ($Observed -or $sent -or $idle -ge 10) { return $s }
        } elseif (!$sent -and (Test-EltOwnRecording $s)) {
            $sent = $true
            try { & $Stop $s } catch { $detail = $_.Exception.Message }
        } elseif ($s.Stops -and !(Test-EltOwnRecording $s)) {
            $detail = '停止控件归属不明，未点击'
        }
    }
    throw "未能确认本行已停止，请立即检查。$detail"
}

function Get-EltPanelMetrics($Panel) {
    if (!$Panel -or $Panel.Status -ne 'ready') { return }
    @($Panel.Accuracy, $Panel.Fluency, $Panel.Integrity, $Panel.Pron, $Panel.Rhythm) -join '/'
}

function Compare-EltReadingPanel($Before,$After) {
    if (!$Before -or !$After -or $Before.Status -ne 'ready' -or $After.Status -ne 'ready') { return 'unknown' }
    foreach ($key in 'Page','Title','Row','Text','Score','Goal','WordCount') {
        if ($Before.$key -ne $After.$key) { return 'unknown' }
    }
    if ((Get-EltPanelMetrics $Before) -ne (Get-EltPanelMetrics $After)) { return 'metrics' }
    if ($Before.OrangeHint -and $After.OrangeHint -and $Before.OrangeHint -ne $After.OrangeHint) { return 'colors' }
    return 'unknown'
}

function Update-EltReadingProgress($Progress, $State, [int]$Previous) {
    # 只接受同行评分状态，不根据 UIA 节点编号变化、全页提示、空白或时间推断回执。
    if ($State.Matched -and !$State.Stops -and $State.Grading) { $Progress.Grading = $true }
    if ($State.Stops -or $State.Busy -or !$State.Matched -or !$State.HasResult -or
        $State.Score -lt 0 -or $State.Score -gt 100) {
        $Progress.Count = 0
        return
    }
    if ($Progress.Score -ne $State.Score) {
        $Progress.Score = $State.Score
        $Progress.Count = 0
    }
    $Progress.Count++
    if ($Progress.Count -ge 3) {
        if ($State.Score -ne $Previous) { return 'score' }
        if ($Progress.Grading) { return 'grading' }
    }
}
