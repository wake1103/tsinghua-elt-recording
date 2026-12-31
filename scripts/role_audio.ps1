# PowerShell 7。只在 -Live 时创建发声对象，离线预检仅把 WAV 的 PCM 读入内存。
function Read-EltRoleStream($Line) {
    if (![IO.Path]::IsPathFullyQualified($Line.wav) -or [IO.Path]::GetExtension($Line.wav) -ne '.wav') {
        throw "第 $($Line.turn) 轮没有有效 WAV 路径"
    }
    $file = [IO.File]::Open($Line.wav, 'Open', 'Read', 'Read')
    try {
        $hash = (Get-FileHash -InputStream $file -Algorithm SHA256).Hash
        if ($hash -ne $Line.sha256) { throw "第 $($Line.turn) 轮 WAV 已变，请重建计划" }
        $source = New-Object -ComObject SAPI.SpFileStream
        $source.Open($Line.wav, 0, $false)
        try {
            $length = $source.Seek(0,2)
            if ($source.Format.Type -ne 22 -or $length -le 0 -or $length % 2 -ne 0 -or
                [math]::Abs($length / 44.1 - $Line.duration_ms) -gt 1) {
                throw "第 $($Line.turn) 轮须为 22050 Hz 单声道 16 位 PCM，且时长与计划一致"
            }
            [void]$source.Seek(0,0)
            $bytes = $null
            if ($source.Read([ref]$bytes, $length) -ne $length) { throw 'WAV 读取不完整' }
            $memory = New-Object -ComObject SAPI.SpMemoryStream
            $memory.Format.Type = 22
            $memory.SetData($bytes)
            [void]$memory.Seek(0,0)
            return $memory
        } finally { $source.Close() }
    } finally { $file.Dispose() }
}

function Get-EltAudioDevices {
    # 默认设备快照可能已经过期。现场枚举当前已启用的输入及虚拟线输出。
    $root = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio'
    foreach ($flow in 'Capture','Render') {
        $prefix = if ($flow -eq 'Capture') { '{0.0.1.00000000}.' } else { '{0.0.0.00000000}.' }
        foreach ($device in Get-ChildItem -LiteralPath (Join-Path $root $flow)) {
            if ($device.GetValue('DeviceState') -ne 1) { continue }
            $prop = Get-Item -LiteralPath (Join-Path $device.PSPath 'Properties')
            $name = $prop.GetValue('{a45c254e-df1c-4efd-8020-67d146a850e0},2')
            $virtual = $prop.GetValue('{b3f8fa53-0004-438e-9003-51a46e139bfc},6') -eq 'VB-Audio Virtual Cable'
            if ($virtual -or $flow -eq 'Capture') {
                [pscustomobject]@{ Id=$prefix + $device.PSChildName; Flow=$flow; Name=$name; Virtual=$virtual }
            }
        }
    }
}

function New-EltCableVoice([string]$Work) {
    if (!('Mixer' -as [type])) { Add-Type -LiteralPath (Join-Path $Work 'mix.cs') }
    $voice = New-Object -ComObject SAPI.SpVoice
    $tokens = @($voice.GetAudioOutputs() | Where-Object {
        $_.GetDescription() -eq 'CABLE Input (VB-Audio Virtual Cable)'
    })
    if ($tokens.Count -ne 1) { throw '无法唯一确认 CABLE Input' }
    $voice.AudioOutput = $tokens[0]
    return $voice
}

function Assert-EltCable($Voice, $Devices, [switch]$RequireCapture) {
    if ($Voice.AudioOutput.GetDescription() -ne 'CABLE Input (VB-Audio Virtual Cable)') {
        throw '发送端偏离 CABLE Input'
    }
    $capture = @($Devices | Where-Object { $_.Virtual -and $_.Flow -eq 'Capture' -and $_.Name -eq 'CABLE Output' })
    $render = @($Devices | Where-Object { $_.Virtual -and $_.Flow -eq 'Render' -and $_.Name -eq 'CABLE Input' })
    if ($capture.Count -ne 1 -or $render.Count -ne 1) { throw '无法确认 VB-CABLE 两个端点' }
    $pids = @(Get-Process -Name msedge | Select-Object -ExpandProperty Id)
    $receiving = $false
    foreach ($device in $Devices) {
        foreach ($entry in ([Mixer]::Sessions($device.Id) -split '\s+')) {
            if (!$entry) { continue }
            if ($entry -notmatch '^([0-9]+):([0-9]+)$') { throw '音频会话状态未知' }
            if ($Matches[2] -ne '1') { continue }
            $owner = [int]$Matches[1]
            if ($pids -notcontains $owner) {
                if ($device.Id -eq $capture[0].Id) { throw '其他会话正在采集 CABLE Output' }
                if ($device.Id -eq $render[0].Id -and $owner -ne $PID) { throw '其他会话正在向 CABLE Input 发送音频' }
                continue
            }
            if ($device.Id -eq $capture[0].Id) { $receiving = $true }
            elseif ($device.Flow -eq 'Capture') { throw 'Edge 正在使用其他输入设备' }
            else { throw 'Edge 示范音可能被送入虚拟线' }
        }
    }
    if ($RequireCapture -and !$receiving) { throw '未检测到 Edge 正在使用 CABLE Output' }
}
