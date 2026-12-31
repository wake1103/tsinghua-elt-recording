# 只读观察。每次重新取 UIA 快照，绝不按“录音”、蓝色高亮或经过时长自行推断开口。
using namespace System.Windows.Automation

function Get-EltRoleNodes {
    param([switch]$Dialogue)
    if (!('System.Windows.Automation.AutomationElement' -as [type])) {
        Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,WindowsBase
    }
    $edges = @(Get-Process -Name msedge -ErrorAction SilentlyContinue | Where-Object {
        $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -match '清华社英语|新世界交互英语'
    })
    if ($edges.Count -ne 1) { throw '无法唯一确认 Edge 课程窗口' }
    $window = [AutomationElement]::FromHandle($edges[0].MainWindowHandle)
    $docs = @($window.FindAll([TreeScope]::Descendants,
        [PropertyCondition]::new([AutomationElement]::ControlTypeProperty, [ControlType]::Document)) |
        Where-Object { !$_.Current.IsOffscreen -and $_.Current.Name -eq '清华社英语在线' })
    if ($docs.Count -ne 1) { throw '无法唯一确认可见课程文档' }

    # 批量读取属性，避免为对话的每个单词跨进程多次查询。
    $request = [CacheRequest]::new()
    foreach ($field in 'Name','ControlType','BoundingRectangle','IsOffscreen','IsEnabled') {
        $request.Add([AutomationElement]::("${field}Property"))
    }
    $kinds = @([ControlType]::Text,[ControlType]::Image,[ControlType]::Button)
    if ($Dialogue) { $kinds += [ControlType]::RadioButton,[ControlType]::ListItem }
    $types = foreach ($kind in $kinds) {
        [PropertyCondition]::new([AutomationElement]::ControlTypeProperty, $kind)
    }
    $request.Push()
    try {
        $items = $docs[0].FindAll([TreeScope]::Descendants, [OrCondition]::new([Condition[]]$types))
    } finally { $request.Pop() }
    foreach ($item in $items) {
        $v = $item.Cached
        $name = ([string]$v.Name).Trim()
        if (!$name -and !$Dialogue) { continue }
        $box = $v.BoundingRectangle
        [pscustomobject]@{
            Name=$name; Kind=$v.ControlType.ProgrammaticName.Split('.')[-1]; Box=$box; Enabled=$v.IsEnabled
            Visible=(!$v.IsOffscreen -and $box.Width -gt 0 -and $box.Height -gt 0)
        }
    }
}

function New-EltRoleSignal($State, $Turn, $Reason, [bool]$PreStart=$false) {
    [pscustomobject]@{state=$State; turn=[int]$Turn; signal=$Reason; preStart=$PreStart}
}

function Get-EltRoleTextKey([string]$Text) {
    $value = $Text.Normalize([Text.NormalizationForm]::FormKC).Trim().ToLowerInvariant()
    $value = $value -replace '[\u2018\u2019]',"'" -replace '[\u201c\u201d]','"' -replace '\u2013','-'
    $value -replace '\s+',' ' -replace '\s+([,.;:?!])','$1'
}

# 只用本页的标题、右栏位置和字体行高划分署名、台词两列。保留离屏元素，
# 每个署名单独建立一轮，即使相邻两段由同一角色朗读。
function Get-EltRoleBubbles($Texts, $Title, $Head, $Footer=$null) {
    $width = $Head.Left - $Title.Left
    if ($width -le 0 -or $Title.Height -le 0) { throw '无法核对角色扮演版面' }
    $split = $Title.Left + $width * 0.20
    $body = @($Texts | Where-Object {
        $_.Box.Top -ge $Title.Bottom -and $_.Box.Left -ge $Title.Left -and $_.Box.Right -lt $Head.Left -and
        $_.Name -notmatch '^(录音中|正在录音|播放中|正在播放|停止播放)[.…]*$'
    })
    $labels = @($body | Where-Object { $_.Box.Left + $_.Box.Width/2 -lt $split } | Sort-Object { $_.Box.Top })
    $words = @($body | Where-Object { $_.Box.Left + $_.Box.Width/2 -ge $split })
    if (!$labels.Count -or !$words.Count) { throw '未能读取气泡署名和台词' }
    $rows = @()
    $seen = 0
    $previous = $Title.Bottom
    for ($i=0; $i -lt $labels.Count; $i++) {
        $speaker = $labels[$i]
        $h = $speaker.Box.Height
        $y0 = $speaker.Box.Top - 3*$h
        $y1 = if ($i+1 -lt $labels.Count) {
            $labels[$i+1].Box.Top - 3*$labels[$i+1].Box.Height
        } else { [double]::PositiveInfinity }
        $parts = @($words | Where-Object { $_.Box.Top -ge $y0 -and $_.Box.Top -lt $y1 })
        if (!$parts.Count -or $parts[0].Box.Top -gt $speaker.Box.Top -or
            $parts[0].Box.Top - $previous -gt 10*$h) { throw "第 $($i+1) 轮可能缺失或错行" }
        foreach ($part in $parts) {
            if ($part -ne $parts[0] -and $part.Box.Top - $previous -gt 2*$h) { throw '台词断开，可能遗漏署名' }
            $previous = $part.Box.Bottom
            $seen++
        }
        $text = ($parts.Name -join ' ') -replace '\s+',' ' -replace '\s+([,.;:?!])','$1'
        $rows += [pscustomobject]@{ role=$speaker.Name; text=$text }
    }
    if ($seen -ne $words.Count) { throw '部分台词无法与署名对应' }
    if ($Footer -and ($Footer.Top -lt $previous -or $Footer.Top - $previous -gt 12*$h)) {
        throw '末段与页尾的位置异常，需逐屏核对是否缺轮'
    }
    $rows
}

function Get-EltDialogue {
    param([Parameter(Mandatory)][ValidatePattern('^[1-9]\d*/[1-9]\d*$')][string]$Page)
    $ErrorActionPreference = 'Stop'
    $nodes = @(Get-EltRoleNodes -Dialogue)
    $titles = @($nodes | Where-Object { $_.Kind -eq 'Text' -and $_.Name -match '^Role\s+play\.?$' })
    $heads = @($nodes | Where-Object { $_.Kind -eq 'Text' -and $_.Name -match '^Your role is\s*[:：]?$' })
    $footer = @($nodes | Where-Object { $_.Kind -eq 'Button' -and $_.Name -eq 'Submit' })
    if ($nodes.Name -notcontains $Page -or $nodes.Name -contains 'Retry' -or
        $titles.Count -ne 1 -or $heads.Count -ne 1 -or $footer.Count -ne 1) {
        throw '需核对未提交的 Role play 页、页码、角色栏及页尾 Submit，不能只读可见几行'
    }
    # 先按文档顺序隔离弹窗，避免把遮罩下恰好处于相同高度的正文当作选项。
    $prompts = @($nodes | Where-Object { $_.Visible -and $_.Name -match 'Please select your role\.?$' })
    $starts = @($nodes | Where-Object { $_.Visible -and $_.Name -eq 'Start' })
    if ($prompts.Count -ne 1 -or !$starts.Count) { throw '需展开选角弹窗，核对提示与 Start 之间的角色' }
    $a = [array]::IndexOf($nodes,$prompts[0])
    $b = [array]::IndexOf($nodes,$starts[0])
    if ($b -le $a+1) { throw '选角弹窗未提供可核实的角色列表' }
    $begin = [array]::IndexOf($nodes,$titles[0])
    $end = [array]::IndexOf($nodes,$footer[0])
    $texts = @(for ($i=$begin+1; $i -lt $end; $i++) {
        $n = $nodes[$i]
        if (($i -ge $a -and $i -le $b) -or $n.Kind -ne 'Text' -or !$n.Name -or
            $n.Name -match '^Next is the role[ -]play part\.?$') { continue }
        if ($n.Box.Width -le 0 -or $n.Box.Height -le 0) { throw '有离屏文字缺少位置，需逐屏核对完整台词' }
        $n
    })
    $turns = @(Get-EltRoleBubbles $texts $titles[0].Box $heads[0].Box $footer[0].Box)
    if (@($turns.role | Select-Object -Unique).Count -lt 2) { throw '未找到完整多角色对话' }
    $choices = @()
    $disabled = @()
    $options = $nodes[($a+1)..($b-1)]
    foreach ($option in $options) {
        if ($option.Kind -eq 'Image' -and !$option.Name) {
            # 头像可无辅助名称，但必须能对应同一列的唯一署名。
            $below = @($options | Where-Object {
                $_.Name -in $turns.role -and $_.Box.Top -ge $option.Box.Bottom -and
                [math]::Abs(($_.Box.Left + $_.Box.Width/2) - ($option.Box.Left + $option.Box.Width/2)) -lt $option.Box.Width/2
            })
            if (!$option.Visible -or $below.Count -ne 1) { throw '弹窗内有未能核实署名的角色头像' }
            if (!$option.Enabled) { $disabled += $below[0].Name }
            continue
        }
        if (!$option.Visible -or $option.Name -notin $turns.role -or
            $option.Box.Top -lt $prompts[0].Box.Bottom -or $option.Box.Bottom -gt $starts[0].Box.Top) {
            throw '弹窗选项未能与正文署名一一核实，请对照画面检查'
        }
        if (!$option.Enabled) { $disabled += $option.Name }
        elseif ($option.Name -notin $choices) { $choices += $option.Name }
    }
    $choices = @($choices | Where-Object { $_ -notin $disabled })
    if (!$choices.Count) { throw '未识别已启用的可选角色' }
    [pscustomobject]@{page=$Page; turns=$turns; selectable=$choices}
}

function Resolve-EltRoleView($Plan, $Nodes) {
    $titles = @($Nodes | Where-Object { $_.Kind -eq 'Text' -and $_.Name -match '^Role\s+play\.?$' })
    if ($Nodes.Name -notcontains $Plan.page -or $titles.Count -ne 1) { throw '角色扮演页码或题型不符' }
    $visible = @($Nodes | Where-Object Visible)
    if ($Nodes.Name -contains 'Retry' -or $Nodes.Name -contains '最后一次作答记录') { throw '当前为已提交页面，禁止重试' }
    $select = @($visible | Where-Object Name -Match 'Please select your role\.?$')
    if ($select.Count -or $visible.Name -contains 'Start') {
        $before = $select.Count -eq 1 -and $visible.Name -contains 'Start' -and
            !($Nodes.Name -match '^(停止|停止录音|录音中|正在录音|播放中|正在播放|停止播放)[.…]*$')
        return New-EltRoleSignal waiting 0 '等待选择角色并开始' $before
    }
    $texts = @($Nodes | Where-Object { $_.Kind -eq 'Text' -and $_.Box.Width -gt 0 -and $_.Box.Height -gt 0 })
    $heads = @($texts | Where-Object Name -Match '^Your role is\s*[:：]?$')
    if ($heads.Count -ne 1) { return New-EltRoleSignal waiting 0 '无法确定角色栏' }
    $head = $heads[0].Box
    $roles = $Plan.turns.role
    # 右栏的角色名位于标题正下方，不能用左侧重复出现的台词署名代替。
    $chosen = @($texts | Where-Object {
        $_.Name -in $roles -and $_.Box.Top -ge $head.Bottom -and
        [math]::Abs(($_.Box.Left + $_.Box.Width/2) - ($head.Left + $head.Width/2)) -lt $head.Width/2
    })
    if ($chosen.Count -ne 1) { return New-EltRoleSignal waiting 0 '未识别唯一已选角色' }
    if ($chosen[0].Name -ne $Plan.role) { throw "选中的是 $($chosen[0].Name)，与计划不符" }

    $stops = @($Nodes | Where-Object { $_.Kind -eq 'Image' -and $_.Name -in '停止','停止录音' })
    if ($stops.Count -gt 1) { throw '有多个停止控件，不能判断当前录音' }
    $cues = @($visible | Where-Object { $_.Name -match '^(录音中|正在录音|播放中|正在播放|停止播放)[.…]*$' })
    $done = $visible.Name -match '^(角色扮演|对话)(已)?(结束|完成)[。！! ]?$|^Role[ -]play (is )?(complete|finished)[.!]?$'
    if ($done) {
        if ($stops.Count -or $cues.Count) { return New-EltRoleSignal waiting 0 '结束和活动提示冲突' }
        return New-EltRoleSignal ended 0 $done[0]
    }
    if ($stops.Count -eq 1) {
        $marker = $stops[0]
        # 长对话末轮可能在视口下方。必须仍有真实位置，且整篇可逐轮复核。
        if (!$marker.Visible -and (!$marker.Enabled -or $marker.Box.IsEmpty -or
            $marker.Box.Width -le 0 -or $marker.Box.Height -le 0)) {
            return New-EltRoleSignal waiting 0 '停止控件缺少有效位置'
        }
        if ($cues | Where-Object { $_.Name -match '播放' -or [math]::Abs($_.Box.Top - $marker.Box.Top) -gt $marker.Box.Height }) {
            return New-EltRoleSignal waiting 0 '活动提示冲突'
        }
    } elseif ($cues.Count -eq 1) { $marker = $cues[0] }
    else { return New-EltRoleSignal waiting 0 '尚无唯一的录音或播放提示' }

    # 角色头像下方的署名与台词开头保持固定的相对布局。用本帧行高划分气泡，
    # 长段落会把下一行整体下移。仅见部分行时不能拿可见行号当全篇轮次。
    $labels = @($texts | Where-Object {
        $_.Name -in $roles -and $_.Box.Left -ge $titles[0].Box.Left -and $_.Box.Right -lt $marker.Box.Left
    } | Sort-Object { $_.Box.Top })
    for ($i = 0; $i -lt $labels.Count; $i++) {
        $speaker = $labels[$i]
        $h = $speaker.Box.Height
        $start = $speaker.Box.Top - 3*$h
        $end = if ($i+1 -lt $labels.Count) { $labels[$i+1].Box.Top - 3*$h } else { [double]::PositiveInfinity }
        if ($marker.Box.Top -lt $start -or $marker.Box.Top -ge $end) { continue }
        $parts = @($texts | Where-Object {
            $_.Box.Left -gt $speaker.Box.Right -and $_.Box.Right -lt $head.Left -and
            $_.Box.Top -ge $start -and $_.Box.Top -lt $marker.Box.Top -and $_.Box.Top -lt $end
        })
        if (!$parts.Count -or $marker.Box.Top - $parts[-1].Box.Bottom -gt 2*$h -or
            $marker.Box.Left -ge $head.Left) { break }
        $key = Get-EltRoleTextKey ($parts.Name -join ' ')
        $rows = @($Plan.turns | Where-Object {
            $_.role -eq $speaker.Name -and (Get-EltRoleTextKey $_.text) -eq $key
        })
        if (!$rows.Count) { break }
        if ($rows.Count -eq 1 -and $marker.Visible) { $turn = $rows[0].turn }
        else {
            # 重复台词或屏外提示，只有整页角色和台词都与计划完全一致时才用全局序号。
            try { $full = @(Get-EltRoleBubbles $texts $titles[0].Box $head) }
            catch { break }
            if ($full.Count -ne $Plan.turns.Count -or $labels.Count -ne $full.Count) { break }
            for ($j=0; $j -lt $full.Count; $j++) {
                if ($full[$j].role -ne $Plan.turns[$j].role -or
                    (Get-EltRoleTextKey $full[$j].text) -ne (Get-EltRoleTextKey $Plan.turns[$j].text)) {
                    return New-EltRoleSignal waiting 0 '整页内容不一致，无法区分重复台词'
                }
            }
            $turn = $Plan.turns[$i].turn
            if ($turn -notin $rows.turn) { break }
        }
        if ($marker.Name -match '播放') {
            if ($speaker.Name -ne $Plan.role) { return New-EltRoleSignal partner $turn $marker.Name }
            break
        }
        if ($speaker.Name -ne $Plan.role) { throw '录音信号出现在对方台词旁' }
        return New-EltRoleSignal own $turn $marker.Name
    }
    New-EltRoleSignal waiting 0 '未能唯一关联提示、角色及完整台词'
}

function Get-EltRoleView {
    param([Parameter(Mandatory)]$Plan)
    $ErrorActionPreference = 'Stop'
    Resolve-EltRoleView $Plan @(Get-EltRoleNodes)
}
