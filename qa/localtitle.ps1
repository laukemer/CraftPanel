$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot ('title-fixture-' + [guid]::NewGuid().ToString('N'))
$oldData = $env:APPDATA
function Assert-Title($ok, $message) { if (!$ok) { throw $message } }
function Get-FixtureBytes([string]$nameHex) {
    # Two compounds. The hidden one has the same address as the visible one.
    $hex = @(
        '0a0000090007736572766572730a00000002'
        '0800046e616d6500015808000269700003613a3101000668696464656e0100'
        '08000269700003613a310a0001780800046e616d65000158000800046e616d65'
        $nameHex
        '07000469636f6e0000000300ff010000'
    ) -join ''
    [byte[]]($hex -split '(..)' | Where-Object { $_ } | ForEach-Object { [Convert]::ToByte($_,16) })
}
try {
    $null = New-Item -ItemType Directory -Path $root
    $env:APPDATA = $root
    $game = Join-Path $root '.minecraft'
    $null = New-Item -ItemType Directory -Path $game
    $file = Join-Path $game 'servers.dat'
    $original = [byte[]](Get-FixtureBytes '0008c080eda0bdedb880')
    [IO.File]::WriteAllBytes($file,$original)
    Add-Type -Path "$PSScriptRoot\..\panel\LocalTitle.cs" -ReferencedAssemblies System.Web.Extensions,System.Core,System
    $list = [CraftLocalTitle]::Read('default') | ConvertFrom-Json
    Assert-Title ($list.entries.Count -eq 1 -and $list.entries[0].index -eq 1 -and
        $list.entries[0].address -ceq 'a:1' -and $list.entries[0].name -ceq ([string][char]0 + '😀')) 'Visible list or modified UTF-8'
    function Assert-Denied([scriptblock]$action, $pattern) {
        try { $null = & $action } catch { if ($_.Exception.Message -notmatch $pattern) {throw}; return }
        throw "Expected error matching $pattern"
    }
    Assert-Denied { [CraftLocalTitle]::Read('../default') } 'профиль'
    Assert-Denied { [CraftLocalTitle]::Read('legacy') } 'servers.dat'
    $legacy = Join-Path $root '.tlauncher\legacy\Minecraft\game'
    $null = New-Item -ItemType Directory -Path $legacy -Force
    [IO.File]::WriteAllBytes("$legacy\servers.dat",$original)
    $legacyList = [CraftLocalTitle]::Read('legacy') | ConvertFrom-Json
    Assert-Denied { [CraftLocalTitle]::Rename('default',0,$list.proof,'x') } 'запись'
    Assert-Denied { [CraftLocalTitle]::Rename('default',1,$legacyList.proof,'x') } 'измен'
    Assert-Denied { [CraftLocalTitle]::Rename('default',1,$list.proof,"x`nx") } 'название'
    $busy = [IO.File]::Open($file,'Open','ReadWrite','None')
    try { Assert-Denied { [CraftLocalTitle]::Rename('default',1,$list.proof,'x') } 'занят' }
    finally { $busy.Dispose() }
    Assert-Title (@(Get-ChildItem -LiteralPath $game -Force).Count -eq 1) 'No side effects on rejection'
    $result = [CraftLocalTitle]::Rename('default',1,$list.proof,'Я😀') | ConvertFrom-Json
    $after = [CraftLocalTitle]::Read('default') | ConvertFrom-Json
    $expected = [byte[]](Get-FixtureBytes '0008d0afeda0bdedb880')
    Assert-Title ($result.entries[0].name -ceq 'Я😀' -and $after.proof -ceq $result.proof -and
        [BitConverter]::ToString([IO.File]::ReadAllBytes($file)) -ceq [BitConverter]::ToString($expected)) 'Only name changes'
    Assert-Denied { [CraftLocalTitle]::Rename('default',1,$list.proof,'x') } 'измен'
    $copies = @(Get-ChildItem -LiteralPath $game -Filter 'servers.dat.craftpanel-*.bak')
    Assert-Title ($copies.Count -eq 1 -and [BitConverter]::ToString([IO.File]::ReadAllBytes($copies[0].FullName)) -ceq
        [BitConverter]::ToString($original)) 'Backup must match input'
    $link = Join-Path $root 'hardlink.dat'
    $null = New-Item -ItemType HardLink -Path $link -Target $file
    Assert-Denied { [CraftLocalTitle]::Read('default') } 'ссылки'
    Remove-Item -LiteralPath $link
    foreach ($bad in @([byte[]](0x1f,0x8b), [byte[]]($original + 0),
        [byte[]](Get-FixtureBytes '0004f09f9880'), [byte[]]$original[0..17])) {
        [IO.File]::WriteAllBytes($file,$bad)
        Assert-Denied { [CraftLocalTitle]::Read('default') } 'формат'
    }
    [IO.File]::WriteAllBytes($file,(New-Object byte[] (8MB + 1)))
    Assert-Denied { [CraftLocalTitle]::Read('default') } '8 МиБ'
    [IO.File]::WriteAllBytes($file,$original)
    $mutex = [IO.File]::Open("$file.craftpanel.lock",'CreateNew','Write','None')
    try { Assert-Denied { [CraftLocalTitle]::Rename('default',1,$list.proof,'x') } 'занят' }
    finally { $mutex.Dispose(); Remove-Item -LiteralPath "$file.craftpanel.lock" }
    $long = 'Я' * 64
    $changed = [CraftLocalTitle]::Rename('default',1,$list.proof,$long) | ConvertFrom-Json
    Assert-Title ($changed.entries[0].name -ceq $long) 'Different name length'
    Assert-Denied { [CraftLocalTitle]::Rename('default',1,$changed.proof,($long + 'x')) } '64'
    # Simulate the process name without starting or contacting a game.
    $client = Join-Path $root 'javaw.exe'
    Add-Type -TypeDefinition 'class ClientFixture { static void Main() { System.Threading.Thread.Sleep(10000); } }' -OutputAssembly $client -OutputType WindowsApplication
    $process = Start-Process -FilePath $client -WindowStyle Hidden -PassThru
    try {
        Assert-Denied { [CraftLocalTitle]::Rename('default',1,$changed.proof,'x') } 'Закройте Minecraft'
    } finally {
        if (!$process.HasExited) { $process.Kill(); $process.WaitForExit() }
        $process.Dispose()
    }
    'PASS localtitle'
} finally {
    $env:APPDATA = $oldData
    if ((Test-Path -LiteralPath $root) -and (Resolve-Path -LiteralPath $root).Path -eq $root -and
        (Split-Path -Parent $root) -eq $PSScriptRoot) { Remove-Item -LiteralPath $root -Recurse -Force }
}
