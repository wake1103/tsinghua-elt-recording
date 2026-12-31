# PowerShell 7 / Windows. 只读取课程页，-Open 最多展开一次该行的“解析”。
using namespace System.Windows.Automation

function Get-EltView($Handle) {
    $window = [AutomationElement]::FromHandle($Handle)
    $docs = @($window.FindAll([TreeScope]::Descendants,
        [PropertyCondition]::new([AutomationElement]::ControlTypeProperty, [ControlType]::Document)) |
        Where-Object { $_.Current.Name -eq '清华社英语在线' -and !$_.Current.IsOffscreen })
    if ($docs.Count -ne 1) { throw '无法唯一确认可见的课程文档' }
    $index = 0
    $viewport = $docs[0].Current.BoundingRectangle
    foreach ($item in $docs[0].FindAll([TreeScope]::Descendants, [Condition]::TrueCondition)) {
        $info = $item.Current
        $name = ([string]$info.Name).Trim()
        if (!$name) { continue }
        $box = $info.BoundingRectangle
        $expansion = $null
        if ($name -eq '解析') {
            $pattern = $null
            if ($item.TryGetCurrentPattern([ExpandCollapsePattern]::Pattern, [ref]$pattern)) {
                $expansion = $pattern.Current.ExpandCollapseState.ToString()
            }
        }
        [pscustomobject]@{
            Index = $index++
            Viewport = $viewport
            Visible = !$info.IsOffscreen
            Name = $name
            Kind = $info.ControlType.ProgrammaticName.Split('.')[-1]
            Expansion = $expansion
            Box = $box
            Y = $box.Y + $box.Height / 2
            Item = $item
        }
    }
}

function Get-EltKey([string]$Text) {
    ($Text -replace '[^a-zA-Z0-9]', '').ToLowerInvariant()
}

function Get-EltLineParts($Texts, $Mic, $PreviousBottom) {
    # 限定为本行麦克风之前的阅读顺序，排除浮动工具栏和隐藏的登录提示。
    $top = $Mic.Box.Top
    $h = $Mic.Box.Height
    $above = @($Texts | Where-Object {
        $_.Index -lt $Mic.Index -and $_.Visible -and
        $_.Box.Left -ge $Mic.Box.Left - 2*$h -and $_.Y -gt $PreviousBottom -and $_.Y -lt $Mic.Box.Top
    } | Sort-Object Y,Index)
    for ($i = $above.Count - 1; $i -ge 0; $i--) {
        if ($top - $above[$i].Box.Bottom -gt $h) { break }
        $top = [math]::Min($top, $above[$i].Box.Top)
    }
    $above | Where-Object { $_.Box.Top -ge $top -and (Get-EltKey $_.Name) } | Sort-Object Index
}

function Get-EltPhraseKey([string]$Text) {
    # 保留词界，避免把 now here 和 nowhere 识别为同一条。统一弯撇号。
    $plain = $Text.Replace([char]0x2018, [char]39).Replace([char]0x2019, [char]39)
    ([regex]::Matches($plain.ToLowerInvariant(), "[a-z0-9]+(?:'[a-z0-9]+)*").Value -join ' ')
}

function Get-EltReadingRow($View, $Page, $Title, $Lines, $Row) {
    if ($Row -lt 1 -or $Row -gt $Lines.Count -or $View.Name -notcontains $Page -or
        $View.Name -notcontains $Title -or $View.Name -contains 'Retry') { throw '行号、页码、题型或提交状态不符' }
    # 屏外麦克风仍占行号。可见区域以外的文本不能证明当前成绩或评分状态。
    $mics = @($View | Where-Object {
        $_.Kind -eq 'Image' -and $_.Name -in '录音','重新录音','重录','停止' -and
        !$_.Box.IsEmpty -and $_.Box.Height -gt 0
    } | Sort-Object Index)
    if ($mics.Count -ne $Lines.Count) { throw '麦克风与原文行数不符' }
    $mic = $mics[$Row-1]
    $h = $mic.Box.Height
    $prev = if ($Row -gt 1) { $mics[$Row-2] }
    $next = if ($Row -lt $mics.Count) { $mics[$Row] }
    if (($prev -and $prev.Box.Bottom -gt $mic.Box.Top) -or ($next -and $next.Box.Top -lt $mic.Box.Bottom)) {
        throw '录音行顺序不明或互相重叠'
    }
    $prevBottom = if ($prev) { $prev.Box.Bottom } else { [double]::NegativeInfinity }
    $texts = @($View | Where-Object { $_.Visible -and $_.Kind -eq 'Text' -and !$_.Box.IsEmpty -and
        (!$prev -or $_.Index -gt $prev.Index) })
    $parts = @(Get-EltLineParts $texts $mic $prevBottom)
    $expected = Get-EltPhraseKey $Lines[$Row-1]
    $actual = Get-EltPhraseKey ($parts.Name -join ' ')
    $submit = @($View | Where-Object { $_.Kind -eq 'Button' -and $_.Name -eq 'Submit' })
    $limit = if ($next) { $next.Index }
        elseif ($submit.Count -eq 1 -and $submit[0].Index -gt $mic.Index) { $submit[0].Index }
        else { [int]::MaxValue }
    $ordered = @($View | Where-Object {
        $_.Index -gt $mic.Index -and $_.Index -lt $limit
    })
    # 屏外或重排中的分数可能没有坐标。只用它们排除空白或冲突，不作为实分。
    $scoreLabels = @($ordered | Where-Object { $_.Name -match '^\d{1,3}(?:\.\d+)?\s*分$' } |
        ForEach-Object { $_.Name -replace '\s','' } | Select-Object -Unique)
    $controls = @($ordered | Where-Object {
        !$_.Box.IsEmpty -and [math]::Abs($_.Y - $mic.Y) -lt $h/2 -and $_.Box.Left -gt $mic.Box.Right
    })
    $same = @($controls | Where-Object Visible)
    $marks = @($same | Where-Object { $_.Kind -in 'Text','Button' -and $_.Name -match '^\d{1,3}\s*分$' })
    $links = @($same | Where-Object { $_.Kind -in 'Text','Button','Hyperlink' -and $_.Name -eq '解析' })
    $score = if ($marks.Count -eq 1 -and $scoreLabels.Count -eq 1) {[int]($marks[0].Name -replace '\D','')} else {-1}
    # 提示可带“，请稍候”等后缀。排队和上传时禁止启动，不能据此认定同分重录已出分。
    $boundary = '(?:$|[\s.。…，,！!：:])'
    $grade = '^(?:评分中|正在评分|打分中|批改中|评测中|正在评测)' + $boundary
    $busy = $grade + '|^(?:正在上传|上传中|分析中|(?:待|等待)(?:评分|打分|批改|评测|上传|分析))' + $boundary
    $shown = @($View | Where-Object Visible)
    [pscustomobject]@{
        Mic=$mic; Next=$next; Parts=$parts; Texts=$texts; Marks=$marks; Links=$links
        Matched=($mic.Visible -and $expected -and $actual -eq $expected)
        Stops=@($View | Where-Object { $_.Name -eq '停止' -and $_.Kind -in 'Image','Button' }).Count
        Busy=[bool]($shown.Name -match $busy)
        Grading=[bool]($same.Name -match $grade)
        Score=$score
        HasResult=($score -ge 0 -and $score -le 100 -and $links.Count -eq 1 -and
            $links[0].Box.Left -ge $marks[0].Box.Right)
        Blank=($mic.Name -eq '录音' -and !$scoreLabels.Count -and $ordered.Name -notcontains '解析' -and
            !($controls.Name -match '分$|解析|回放|播放|评测|评分|上传'))
        SubmittableLayout=($submit.Count -eq 1 -and $View.Name -notcontains '最后一次作答记录')
    }
}

function Find-EltAnalysis($View, $Page, $Title, $Lines, $Row, $Score) {
    $state = Get-EltReadingRow $View $Page $Title $Lines $Row
    if ($state.Busy -or $state.Stops) { throw '正在评分或有活动录音' }
    if (!$state.Matched) { throw '目标行原文不符或未完整显示' }
    if (!$state.HasResult -or $state.Score -ne $Score) { throw '分数已变或无法唯一定位同行解析' }
    $mic = $state.Mic
    $links = $state.Links
    $parts = $state.Parts
    $h = $mic.Box.Height
    $next = [double]::PositiveInfinity
    $limit = [int]::MaxValue
    if ($state.Next) {
        $next = $state.Next.Box.Top
        $limit = $state.Next.Index
        $following = @(Get-EltLineParts $state.Texts $state.Next $mic.Box.Bottom)
        if ($following.Count -and (Get-EltPhraseKey ($following.Name -join ' ')) -eq (Get-EltPhraseKey $Lines[$Row])) {
            $next = ($following.Box.Top | Measure-Object -Minimum).Minimum
            $limit = $following[0].Index
        }
    }
    $below = @($state.Texts | Where-Object {
        $_.Index -gt $links[0].Index -and $_.Index -lt $limit -and
        $_.Box.Left -ge $mic.Box.Left - 2*$h -and $_.Y -gt $mic.Box.Bottom -and $_.Y -lt $next
    })
    $raw = $below.Name -join ' '
    $fields = [ordered]@{}
    foreach ($label in 'Accuracy','Fluency','Integrity','Pron','Rhythm') {
        $pattern = if ($label -eq 'Rhythm') { 'excellent|good|average|poor' } else { '100|[0-9]{1,2}' }
        $found = [regex]::Matches($raw, "(?i)(?<![a-z])$label(?![a-z])[\s:：\p{IsCJKUnifiedIdeographs}]*($pattern)(?![a-z0-9.])")
        if ($found.Count -eq 1) { $fields[$label] = $found[0].Groups[1].Value.ToLowerInvariant() }
    }
    $counts = [regex]::Matches($raw, '共\s*(\d+)\s*个单词')
    $count = if ($counts.Count -eq 1) { [int]$counts[0].Groups[1].Value }
    $partialCount = ($raw -replace '共\s*\d+\s*个单词','') -match '共|个单词|词数'
    $hasPanel = $counts.Count -or $partialCount -or $raw -match '准确度|流利度|完整度|发音|韵律|(?<![a-z])(Accuracy|Fluency|Integrity|Pron|Rhythm)(?![a-z])'
    $state = $links[0].Expansion
    $status = 'check'
    $reason = if (!$hasPanel -and !$state -and $mic.Viewport -and
        $mic.Box.Bottom + 2*$h -gt $mic.Viewport.Bottom) {
        '解析区域位于视口下方，先滚动至本行下方有足够空间再重读'
    } elseif (!$hasPanel -and $state -notin 'Expanded','PartiallyExpanded') {
        $status = 'closed'
        '本行尚未读到解析'
    } elseif ($state -in 'Collapsed','PartiallyExpanded') {
        '控件状态与面板不一致或仍在展开'
    } elseif ($fields.Count -ne 5) {
        '本行分项缺失、重复或无法识别'
    } elseif (![int]$fields.Accuracy -and ![int]$fields.Fluency -and ![int]$fields.Integrity -and ![int]$fields.Pron) {
        '本行解析全零，先检查评分回执、录音时长和路由'
    } elseif ($partialCount -or $counts.Count -gt 1) {
        '本行词数显示不全或重复'
    } else {
        $status = 'ready'
        if (!$counts.Count) { '本行未显示词数，请按原文和画面核对分词及词序' }
    }
    [pscustomobject]@{
        Link=$links[0]; Status=$status; Reason=$reason; Fields=$fields; WordCount=$count
        Parts=$parts; Mic=$mic; NextTop=$next
    }
}

function Initialize-EltNative {
    if ('EltAnalysisNative' -as [type]) { return }
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class EltAnalysisNative {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f,int x,int y,int d,UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hwnd,IntPtr dc,uint flags);
}
'@
}

function Get-EltOrangeHint($Picture, $Origin, $Parts, $Words) {
    # 只对能逐个对齐、颜色明确的词框给出提示。合并节点、裁切、混色都留给截图复核。
    if ($Parts.Count -ne $Words.Count) { return }
    $orange = @()
    for ($i=0; $i -lt $Words.Count; $i++) {
        if ((Get-EltKey $Parts[$i].Name) -ne (Get-EltKey $Words[$i].Value)) { return }
        $box = $Parts[$i].Box
        $x0 = [int]($box.Left - $Origin.X)
        $y0 = [int]($box.Top - $Origin.Y)
        $x1 = [int]($box.Right - $Origin.X)
        $y1 = [int]($box.Bottom - $Origin.Y)
        if ($x0 -lt 0 -or $y0 -lt 0 -or $x1 -gt $Picture.Width -or $y1 -gt $Picture.Height) { return }
        $warm = $green = 0
        for ($x=$x0; $x -lt $x1; $x++) {
            for ($y=$y0; $y -lt $y1; $y++) {
                $c = $Picture.GetPixel($x,$y)
                # 只采纳接近网页实色的像素，避开黑色问号等标点的抗锯齿彩边。
                if ($c.R -ge 230 -and $c.G -ge 140 -and $c.B -le 55 -and $c.R - $c.G -gt 45) { $warm++ }
                if ($c.R -le 65 -and $c.B -le 110 -and $c.G - $c.R -gt 50 -and $c.G - $c.B -gt 20) { $green++ }
            }
        }
        if ($warm -ge 4 -and !$green) { $orange += $i+1 }
        elseif ($green -lt 4 -or $warm) { return }
    }
    if ($orange.Count) { return $orange -join ' ' }
    return 'none'
}

function Save-EltEvidence($Handle, $Result, $Words, $Path) {
    Initialize-EltNative
    $r = [AutomationElement]::FromHandle($Handle).Current.BoundingRectangle
    $pic = [Drawing.Bitmap]::new([int]$r.Width, [int]$r.Height)
    try {
        $g = [Drawing.Graphics]::FromImage($pic)
        $dc = $g.GetHdc()
        try {
            if (![EltAnalysisNative]::PrintWindow($Handle,$dc,2)) { throw '无法获取课程截图' }
        } finally { $g.ReleaseHdc($dc); $g.Dispose() }
        if ($Result.Link.Item.Current.BoundingRectangle -ne $Result.Link.Box) { throw '截图期间页面已移动' }
        $mic = $Result.Mic.Box
        $top = ($Result.Parts.Box.Top | Measure-Object -Minimum).Minimum
        $bottom = [math]::Min($Result.NextTop, $mic.Bottom + 7*$mic.Height)
        $left = [math]::Max(0, [int]($mic.Left - 2*$mic.Height - $r.X))
        $y = [math]::Max(0, [int]($top - $r.Y - 6))
        $height = [math]::Min($pic.Height, [int]($bottom - $r.Y)) - $y
        if ($Path) {
            if ($height -le 0 -or $left -ge $pic.Width) {throw '截图范围在视口外'}
            $crop = $pic.Clone([Drawing.Rectangle]::new($left,$y,($pic.Width-$left),$height), $pic.PixelFormat)
            try {
                $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew)
                try { $crop.Save($stream,[Drawing.Imaging.ImageFormat]::Png) } finally { $stream.Dispose() }
            } finally { $crop.Dispose() }
        }
        Get-EltOrangeHint $pic $r $Result.Parts $Words
    } finally { $pic.Dispose() }
}

function Invoke-EltAnalysisLink($Link, $Handle) {
    $element = $Link.Item
    $box = $Link.Box
    if ($element.Current.IsOffscreen -or !$element.Current.IsEnabled -or
        $element.Current.Name -ne '解析' -or $element.Current.ControlType -notin
            [ControlType]::Text,[ControlType]::Hyperlink,[ControlType]::Button -or
        $element.Current.BoundingRectangle -ne $box) { throw '解析控件已移动或不可见' }
    $pattern = $null
    if ($element.TryGetCurrentPattern([InvokePattern]::Pattern, [ref]$pattern)) {
        $pattern.Invoke()
        return
    }
    # 网页静态 Text 常无 InvokePattern。仅在前台、鼠标未被移走且再次命中同一元素时单击。
    $point = [System.Windows.Point]::new($box.X + $box.Width/2, $box.Y + $box.Height/2)
    $hit = [AutomationElement]::FromPoint($point)
    if (!$hit -or ![Automation]::Compare($element, $hit)) { throw '解析被遮挡或命中其他控件' }
    Initialize-EltNative
    $x = [int]$point.X
    $y = [int]$point.Y
    if ([EltAnalysisNative]::GetForegroundWindow() -ne $Handle -or
        ![EltAnalysisNative]::SetCursorPos($x,$y)) { throw '课程页不在前台或无法定位鼠标' }
    Start-Sleep -Milliseconds 80
    $cursor = [System.Windows.Forms.Cursor]::Position
    $hit = [AutomationElement]::FromPoint([System.Windows.Point]::new($x, $y))
    if ($cursor.X -ne $x -or $cursor.Y -ne $y -or !$hit -or
        ![Automation]::Compare($element, $hit) -or $hit.Current.Name -ne '解析' -or
        $hit.Current.BoundingRectangle -ne $box -or [EltAnalysisNative]::GetForegroundWindow() -ne $Handle) {
        throw '鼠标或解析控件已移动'
    }
    [EltAnalysisNative]::mouse_event(6,0,0,0,[UIntPtr]::Zero)
}

function Test-EltSamePanel($First, $Second) {
    $First.Status -eq $Second.Status -and $First.Link.Box -eq $Second.Link.Box -and
        $First.Mic.Box -eq $Second.Mic.Box -and
        ($First.Parts.Box -join '|') -eq ($Second.Parts.Box -join '|') -and
        $First.WordCount -eq $Second.WordCount -and
        ($First.Fields.Keys -join ',') -eq ($Second.Fields.Keys -join ',') -and
        ($First.Fields.Values -join ',') -eq ($Second.Fields.Values -join ',')
}

function Get-EltAnalysis {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$Page,
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][ValidateRange(1,10000)][int]$Row,
        [Parameter(Mandatory)][ValidateRange(0,100)][int]$Score,
        [Parameter(Mandatory)][ValidateRange(0,100)][int]$Goal,
        [switch]$Open,
        [switch]$ReadColors,
        [string]$Evidence
    )
    $ErrorActionPreference = 'Stop'
    if (!$Score -or $Score -ge $Goal) {
        return [pscustomobject]@{
            Status=$(if (!$Score) { 'check-zero' } else { 'reached' })
            Page=$Page; Title=$Title; Row=$Row; Text=$null; Score=$Score; Goal=$Goal; Opened=$false
        }
    }
    Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,WindowsBase,System.Windows.Forms,System.Drawing
    if ($Evidence) {
        $Evidence = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Evidence)
        if ([IO.Path]::GetExtension($Evidence) -ne '.png' -or (Test-Path -LiteralPath $Evidence)) {
            throw '请为截图提供未使用的 PNG 文件名'
        }
    }
    $lines = @(Get-Content -LiteralPath (Join-Path $Folder 'text.json') -Raw -Encoding utf8 | ConvertFrom-Json)
    $windows = @(Get-Process -Name msedge | Where-Object {
        $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -match '清华社英语|新世界交互英语'
    })
    if ($windows.Count -ne 1) { throw '无法唯一确认 Edge 课程窗口' }
    $handle = $windows[0].MainWindowHandle
    $words = [regex]::Matches($lines[$Row-1], "(?:January|February|March|April|May|June|July|August|September|October|November|December) +[0-9]{1,2}(?:st|nd|rd|th)\b|(?:[a-zA-Z]\.){2,}|[a-zA-Z0-9]+(?:['’‘-][a-zA-Z0-9]+)*")
    $read = {
        $panel = Find-EltAnalysis @(Get-EltView $handle) $Page $Title $lines $Row $Score
        if ($panel.Status -eq 'ready' -and $null -ne $panel.WordCount -and $panel.WordCount -ne $words.Count) {
            $panel.Status = 'check'
            $panel.Reason = "本行解析显示 $($panel.WordCount) 词，原文识别到 $($words.Count) 词，需按图复核"
        }
        $panel
    }
    $opened = $false
    $result = & $read
    if ($Open) {
        # 动画/加载中的面板可能暂时没有分项。点击前再定位一次，之后只读取，绝不二次切换。
        if ($result.Status -eq 'closed') {
            Start-Sleep -Milliseconds 250
            $result = & $read
            if ($result.Status -eq 'closed') {
                Invoke-EltAnalysisLink $result.Link $handle
                $opened = $true
            }
        }
        $stable = $false
        for ($i = 0; $i -lt 8; $i++) {
            Start-Sleep -Milliseconds 300
            $previous = $result
            $result = & $read
            if ($result.Status -eq 'ready' -and (Test-EltSamePanel $previous $result)) {
                $stable = $true
                break
            }
        }
        if (!$stable) {
            if ($result.Status -ne 'check') { $result.Reason = '未取得稳定的本行解析，请复核实际画面，不要重复点击' }
            $result.Status = 'check'
        }
    }
    $indices = for ($i=0; $i -lt $words.Count; $i++) { "$($i+1)=$($words[$i].Value)" }
    $hint = if ($Evidence -or $ReadColors) {
        $candidate = Save-EltEvidence $handle $result $words $Evidence
        if ($result.Status -eq 'ready') {
            if (Test-EltSamePanel $result (& $read)) { $candidate }
            else {
                $result.Status = 'check'
                $result.Reason = '截图期间解析已变，请重新读取并核对本轮结果'
            }
        }
    }
    [pscustomobject]@{
        Status=$result.Status; Reason=$result.Reason; Opened=$opened
        Page=$Page; Title=$Title; Row=$Row; Text=$lines[$Row-1]; Score=$Score; Goal=$Goal
        Accuracy=$result.Fields.Accuracy; Fluency=$result.Fields.Fluency
        Integrity=$result.Fields.Integrity; Pron=$result.Fields.Pron; Rhythm=$result.Fields.Rhythm
        WordCount=$result.WordCount; Words=$indices -join ' '; OrangeHint=$hint; Evidence=$Evidence
    }
}

Export-ModuleMember -Function Get-EltAnalysis,Get-EltView,Get-EltReadingRow
