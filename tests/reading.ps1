# PowerShell 7 离线测试。仅使用模拟节点和会话，不打开 Edge、不触发音频。
$ErrorActionPreference = 'Stop'
$scripts = Join-Path $PSScriptRoot '../scripts'
Import-Module "$scripts/reading_analysis.psm1" -Force
. "$scripts/reading_session.ps1"
. "$scripts/role_audio.ps1"
$count = 0
function Assert-Test($value, $name) {
    if (!$value) { throw "FAIL $name" }
    $script:count++
}
function New-Node($index,$name,$x,$y,$kind='Text',$visible=$true,$width=34,$height=22) {
    [pscustomobject]@{
        Name=$name; Kind=$kind; Index=$index; Visible=$visible; Y=$y+$height/2
        Box=[pscustomobject]@{Left=$x; Right=$x+$width; Top=$y; Bottom=$y+$height; Height=$height; IsEmpty=$false}
        Viewport=[pscustomobject]@{Bottom=1200}
    }
}
$lines = @("That's right.", "Now here.")
$v = @(
    New-Node 1 '1/2' 1500 100
    New-Node 2 'Listen and repeat.' 300 150
    New-Node 3 '下载App' 730 405 Text $false
    New-Node 4 "That’s" 850 415
    New-Node 5 'right' 910 415
    New-Node 6 '原音' 850 465 Image $true 60 60
    New-Node 7 '录音' 930 465 Image $true 60 60
    New-Node 8 '播放' 1010 465 Image $true 60 60
    New-Node 9 '96分' 1095 485
    New-Node 10 '解析' 1168 485
    New-Node 11 'Accuracy 准确度 95' 980 600 Text $false
    New-Node 12 'Fluency 98 Integrity 100' 980 650 Text $false
    New-Node 13 'Pron 95 Rhythm excellent 共2个单词' 980 705 Text $false
    New-Node 14 'Now here.' 850 830
    New-Node 15 '录音' 930 884 Image $true 60 60
    New-Node 16 'Submit' 1805 1700 Button $false
    New-Node 17 'W' 2376 418
    New-Node 18 'A+' 2376 480
    New-Node 19 '正在上传' 1300 489 Text $false
)
function Read-Sample($r=1,$items=$v) { Get-EltReadingRow $items '1/2' 'Listen and repeat.' $lines $r }
function Read-Panel {
    & (Get-Module reading_analysis) {param($items,$text) Find-EltAnalysis $items '1/2' 'Listen and repeat.' $text 1 96} $v $lines
}
function Test-Throws([scriptblock]$action) {try { $null=& $action } catch {return $true}; return $false}
$first = Read-Sample
Assert-Test ($first.Matched -and $first.HasResult -and !$first.Busy -and $first.Score -eq 96) '跳过工具栏、隐藏上传提示并兼容弯撇号'
Assert-Test ((Read-Panel).Status -eq 'closed') '排除已经收起的隐藏分项'
$v[6].Viewport.Bottom=570
Assert-Test ((Read-Panel).Status -eq 'check') '面板区域滚出视口时不能反向点击'
$v[6].Viewport.Bottom=1200
$v[10..12] | ForEach-Object {$_.Visible=$true}
$panel = Read-Panel
Assert-Test ($panel.Status -eq 'ready' -and $panel.Fields.Pron -eq '95' -and $panel.WordCount -eq 2) '只读本行五项和词数'
$v[11].Visible=$false
Assert-Test ((Read-Panel).Status -eq 'check') '分项不全不予放行'
$v[8..9] | ForEach-Object {$_.Visible=$false}
$hidden = Read-Sample
Assert-Test (!$hidden.HasResult -and !$hidden.Blank -and $hidden.Score -eq -1) '隐藏成绩不等于空白'
$v[8..9] | ForEach-Object {$_.Visible=$true}
$v[6].Visible=$false
$second = Read-Sample 2
Assert-Test ($second.Matched -and $second.Blank) '保留屏外麦克风行号'
$lines[1]='Nowhere.'
Assert-Test (!(Read-Sample 2).Matched) '保留词界'
$lines[1]='Now here.'
Assert-EltReadingStart $second -1 97
Assert-Test (Test-Throws {Assert-EltReadingStart $first 96 96}) '达标即停'
Assert-Test (Test-Throws {Assert-EltReadingStart $first -1 97}) '不能覆盖已有分'
Assert-Test (Test-Throws {Assert-EltReadingStart $second 0 97}) '零分与未录分开'
$v[6].Visible=$true
$v[8].Name='97 分'
$reached = Read-Sample
Assert-Test ($reached.HasResult -and $reached.Score -eq 97 -and
    (Test-Throws {Assert-EltReadingStart $reached 97 97})) '目标恰好 97 分时保留'
$v[8].Name='96分'
Assert-EltReadingStart (Read-Sample) 96 97
$retry = New-Node 20 'Retry' 1805 1700 Button $false
Assert-Test (Test-Throws {Read-Sample 2 ($v + $retry)}) '已提交页的 Retry 屏外也必须拦截'
$history = New-Node 20 '最后一次作答记录' 1450 175 Button
Assert-Test (Test-Throws {Assert-EltReadingStart (Read-Sample 2 ($v + $history)) -1 97}) '已有作答记录时不能只凭 Submit 启动'
$history.Visible=$false
Assert-Test (Test-Throws {Assert-EltReadingStart (Read-Sample 2 ($v + $history)) -1 97}) '滚动离开作答记录后仍然保留已完成页面'
$hiddenMark = New-Node 15.1 '98分' 0 0 Text $false 0 0
$hiddenMark.Box.IsEmpty=$true
$unread = Read-Sample 2 ($v + $hiddenMark)
Assert-Test (!$unread.Blank -and !$unread.HasResult -and
    (Test-Throws {Assert-EltReadingStart $unread -1 97})) '空边界的成绩不等于未录'
$shifted = New-Node 15.1 '97.67分' 1100 965
Assert-Test (!(Read-Sample 2 ($v + $shifted)).Blank) '错位的小数成绩不能当成空白或取整'
$conflict = New-Node 10.1 '98分' 1100 600 Text $false
Assert-Test (!(Read-Sample 1 ($v + $conflict)).HasResult) '同一录音行出现冲突的成绩时暂停'
$wrapper = New-Node 8.9 '96 分' 1095 485 Group
Assert-Test ((Read-Sample 1 ($v + $wrapper)).HasResult) '与实分同名的容器不构成冲突'
$other = New-Node 20 '97分' 1300 1800
Assert-Test ((Read-Sample 2 ($v + $other)).Blank) '页尾 Submit 之后的分数不属于最后一行'
foreach ($notice in '待评分','正在评分，请稍候','等待上传…','评测中...') {
    $pendingView = $v + (New-Node 10.1 $notice 1250 485)
    $waiting = Read-Sample 1 $pendingView
    Assert-Test ($waiting.Busy -and (Test-Throws {Assert-EltReadingStart $waiting 96 97})) "等待回执期间保留旧分 $notice"
    $p = @{Count=0;Score=-1;Grading=$false}
    $result = @(foreach($n in 1..3){Update-EltReadingProgress $p $waiting -1})
    Assert-Test (!$result.Count -and !$p.Count) "待评分中的可见分数不作回执 $notice"
    Assert-Test ($p.Grading -eq ($notice -in '正在评分，请稍候','评测中...')) "同分回执只承认同行实际评分阶段 $notice"
}
$progress=@{Count=0;Score=-1;Grading=$false}
$proof=@(foreach($n in 1..5){Update-EltReadingProgress $progress $first 96})
Assert-Test (!$proof.Count) '等待多久都不把旧分计为新回执'
$first.Grading=$true
$first.Busy=$true
$null=Update-EltReadingProgress $progress $first 96
$first.Grading=$first.Busy=$false
$proof=@(foreach($n in 1..3){Update-EltReadingProgress $progress $first 96})
Assert-Test ($proof.Count -eq 1 -and $proof[0] -eq 'grading') '同一行完成评分并连续稳定'
$progress=@{Count=0;Score=-1;Grading=$false}
$proof=@(foreach($n in 1..3){Update-EltReadingProgress $progress $first -1})
Assert-Test ($proof.Count -eq 1 -and $proof[0] -eq 'score') '空白变已出分'
$before=[pscustomobject]@{Status='ready';Page='1/2';Title='Read';Text='One two';Row=1;Score=96;Goal=97;Accuracy=95;Fluency=98;Integrity=100;Pron=95;Rhythm='excellent';WordCount=2;OrangeHint='1 2'}
$after=$before.PSObject.Copy()
$after.OrangeHint='2'
Assert-Test ((Compare-EltReadingPanel $before $after) -eq 'colors') '同分仅词色变化须人工核对'
$after.OrangeHint=$null
Assert-Test ((Compare-EltReadingPanel $before $after) -eq 'unknown') '空提示不等于全绿'
$after.Fluency=99
Assert-Test ((Compare-EltReadingPanel $before $after) -eq 'metrics') '同分可通过更新后的五项核实'
$after.Row=2
Assert-Test ((Compare-EltReadingPanel $before $after) -eq 'unknown') '禁止跨行借用证据'

$running=[pscustomobject]@{Matched=$true;Stops=1;Mic=@{Name='停止'}}
$log=@{reads=0;stops=0}
$stopped = Wait-EltReadingStopped {
    $log.reads++
    if ($log.reads -eq 1) {throw 'UIA transient'}
    if ($log.reads -le 3) {return $running}
    return $first
} { $log.stops++ } $true
Assert-Test ($log.reads -eq 4 -and $log.stops -eq 1 -and $stopped -eq $first) '状态抖动时只点一次停止'
$running.Stops=2
Assert-Test (!(Test-EltOwnRecording $running)) '多个停止时不代点'

# 独立进程执行，禁止使用真实 Mixer。
if ('Mixer' -as [type]) {throw '请在新的 PowerShell 7 进程中运行测试'}
Add-Type 'public static class Mixer {
 public static string C="123:1"; public static string R=""; public static string M="";
 public static string Sessions(string id) { return id=="c"?C:id=="r"?R:M; }
}'
function Get-Process { param($Name) [pscustomobject]@{Id=123} }
$voice=[pscustomobject]@{AudioOutput=[pscustomobject]@{}}
$voice.AudioOutput | Add-Member ScriptMethod GetDescription { 'CABLE Input (VB-Audio Virtual Cable)' }
$devices=@(
    @{Id='c';Virtual=$true;Flow='Capture';Name='CABLE Output'}
    @{Id='r';Virtual=$true;Flow='Render';Name='CABLE Input'}
    @{Id='m';Virtual=$false;Flow='Capture';Name='Mic'}
)
Assert-Test (@(Assert-EltCable $voice $devices -RequireCapture).Count -eq 0) '校验无额外输出'
[Mixer]::M='123:1'
Assert-Test (Test-Throws {Assert-EltCable $voice $devices -RequireCapture}) '实体麦克风冲突'
[Mixer]::M=''
[Mixer]::C='123:1 234:1'
Assert-Test (Test-Throws {Assert-EltCable $voice $devices -RequireCapture}) '其他程序采集虚拟线'
[Mixer]::C='123:1'
[Mixer]::R='345:1'
Assert-Test (Test-Throws {Assert-EltCable $voice $devices -RequireCapture}) '其他程序占用虚拟线播放端'
[Mixer]::R="${PID}:1"
Assert-EltCable $voice $devices -RequireCapture
"PASS $count offline checks"
