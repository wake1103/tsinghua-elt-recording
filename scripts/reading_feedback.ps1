# PowerShell 7。处理已核实的逐句成绩。低分按需展开解析，确认词色和重录前检查均不点击。
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Folder,
    [Parameter(Mandatory)][string]$Page,
    [Parameter(Mandatory)][string]$Title,
    [Parameter(Mandatory)][ValidateRange(1,10000)][int]$Row,
    [Parameter(Mandatory)][ValidateRange(0,100)][int]$Score,
    [Parameter(Mandatory)][ValidateRange(0,100)][int]$Goal,
    [Parameter(Mandatory)][string]$Style,
    [string]$Change,
    [string]$Evidence,
    [string[]]$Orange,
    [int]$ReferenceWord,
    [string]$ReferenceNote,
    [string]$CheckNext,
    [string]$Python = 'python',
    [switch]$Save
)
$ErrorActionPreference = 'Stop'
if ($Score -eq 0) { throw '零分，先检查本次回执、设备、录音时长和截断，暂停调音。' }
$review = Join-Path $PSScriptRoot 'review_score.py'
$options = @($Folder, $Row, '--page', $Page, '--title', $Title, '--score', $Score,
             '--goal', $Goal, '--style', $Style)
if ($Change) { $options += @('--change', $Change) }
if ($Save) { $options += '--save' }
if ($ReferenceWord -or $ReferenceNote) {
    if (!$Save -or !$Orange -or $ReferenceWord -lt 1 -or !$ReferenceNote.Trim() -or $Score -ge $Goal) {
        throw '暂停后先重新核对同一解析、连续标橙词及原音对照依据。'
    }
    $options += @('--reference', $ReferenceWord, $ReferenceNote)
}

if ($PSBoundParameters.ContainsKey('CheckNext')) {
    if (Test-Path -LiteralPath (Join-Path $Folder "pending-$Row.json")) {
        throw '上次录音仍待核验，请先核对停止状态与新回执，不可沿用旧复盘。'
    }
    if (!$CheckNext -or $Save -or $Evidence -or $PSBoundParameters.ContainsKey('Orange')) {
        throw '重录前检查只传新候选代号，不同时读写解析。'
    }
    $options += @('--check-next', $CheckNext)
} elseif ($Score -lt $Goal) {
    Import-Module (Join-Path $PSScriptRoot 'reading_analysis.psm1') -Force
    $query = @{
        Folder = $Folder; Page = $Page; Title = $Title; Row = $Row
        Score = $Score; Goal = $Goal
    }
    # 第一次读取时按需展开。确认词色时只重读，面板收起说明需要重新核实。
    $confirm = $PSBoundParameters.ContainsKey('Orange')
    $panel = Get-EltAnalysis @query -Open:(!$confirm) -ReadColors -Evidence $Evidence
    if ($panel.Status -ne 'ready' -or $panel.Page -ne $Page -or $panel.Title -ne $Title -or
        $panel.Row -ne $Row -or $panel.Score -ne $Score -or $panel.Goal -ne $Goal) {
        throw "本轮解析未核实（$($panel.Status)）。$($panel.Reason) 复查同行原文、分数和五项解析，禁止重录。截图 $Evidence"
    }
    if (!$confirm) {
        # 橙词提示可能漏检，不能把空值或旧截图当作确认。
        $panel
        Write-Warning '请对照刚展开的面板核实词色。用同一组参数加 -Orange 确认词序，去掉 -Evidence。尚未完成复盘，不可重录。'
        return
    }
    if (!$Orange -or $Orange -contains '') { throw '橙词位置未知，核实确实无橙词才传 none。' }
    $entered = if ($Orange.Count -eq 1 -and $Orange[0] -eq 'none') {'none'} else {
        ($Orange | ForEach-Object {[int]$_} | Sort-Object) -join ' '
    }
    if ($panel.OrangeHint -and $panel.OrangeHint -ne $entered) {
        throw "词色与刚读取的画面不一致，提示为 $($panel.OrangeHint)，请重新核对本轮词序。"
    }
    $options += @('--metrics', $panel.Accuracy, $panel.Fluency, $panel.Integrity, $panel.Pron,
                  $panel.Rhythm, '--orange') + $Orange
}
& $Python -B -X utf8 $review @options
if ($LASTEXITCODE -eq 1) { throw '本轮没有满足重录条件，请按上面的原因暂停。' }
if ($LASTEXITCODE -ne 0) { throw '本轮复盘失败，暂停重录。' }
