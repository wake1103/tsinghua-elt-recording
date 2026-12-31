# 纯离线构造长页，测试末段移出视口时的处理。
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName WindowsBase
. "$PSScriptRoot/../scripts/role_view.ps1"
function New-TestNode($name,$kind,$x,$y,$w,$h,[bool]$visible=$true) {
    [pscustomobject]@{ Name=$name; Kind=$kind; Box=[Windows.Rect]::new($x,$y,$w,$h); Visible=$visible; Enabled=$true }
}
$plan = [pscustomobject]@{page='3/20';role='A';turns=@(
    [pscustomobject]@{turn=1;role='B';text='Hello.'}
    [pscustomobject]@{turn=2;role='A';text='Good morning.'}
)}
$view = @(
    New-TestNode '3/20' Text 500 10 60 25
    New-TestNode 'Role play.' Text 100 80 120 30
    New-TestNode 'Your role is' Text 900 140 160 30
    New-TestNode 'A' Text 970 220 20 30
    New-TestNode 'B' Text 160 250 20 30
    New-TestNode 'Hello.' Text 280 185 120 30
    New-TestNode 'A' Text 160 450 20 30 $false
    New-TestNode 'Good morning.' Text 280 385 250 30 $false
    New-TestNode '停止' Image 280 442 60 60 $false
)
$signal = Resolve-EltRoleView $plan $view
if($signal.state -ne 'own' -or $signal.turn -ne 2){throw '未认出末轮'}
$view[5].Name = 'Wrong text.'
if((Resolve-EltRoleView $plan $view).state -ne 'waiting'){throw '全文不符时仍发送'}
$view[5].Name = 'Hello.'
$view[-1].Enabled = $false
if((Resolve-EltRoleView $plan $view).state -ne 'waiting'){throw '不应采纳禁用的屏外提示'}
$view[-1].Enabled = $true
$view += New-TestNode 'Retry' Button 800 700 140 60 $false
$blocked = $false
try { Resolve-EltRoleView $plan $view } catch { $blocked = $_.Exception.Message -match '已提交' }
if(!$blocked){throw '未拦截屏外 Retry'}
'Role view checks passed.'
