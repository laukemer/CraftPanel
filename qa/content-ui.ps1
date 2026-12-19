$ErrorActionPreference='Stop'
[Console]::InputEncoding=[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\..\panel\Content.ps1"
$Root=(New-Item -ItemType Directory -Path "$PSScriptRoot\content-$([guid]::NewGuid().ToString('N').Substring(0,7))").FullName
$Version='26.4';$Core='Fabric'
function Enter-McLock {[IO.File]::Open("$Root\qa.lock",'OpenOrCreate','ReadWrite','None')}
while ($null -ne ($line=[Console]::ReadLine())) {
    try {
        $req=ConvertFrom-Json -InputObject $line
        $data=Invoke-ContentOperation $req
        $reply=@{ok=$true;data=$data}
    } catch { $reply=@{ok=$false;error=$_.Exception.Message} }
    [Console]::WriteLine((ConvertTo-Json -InputObject $reply -Depth 10 -Compress))
}
