param([string]$Version='26.4',[string]$Core='Fabric',[string]$Root="$env:USERPROFILE\Desktop\сервер")
$ErrorActionPreference='Stop'
$panel=Join-Path (Split-Path -Parent $PSScriptRoot) 'panel'
. "$panel\Items.ps1"
$req=[pscustomobject]@{op='itemsCatalog'}
$index=Invoke-ItemOperation $req
[IO.File]::WriteAllText("$PSScriptRoot\items\payload.json",(ConvertTo-Json -InputObject $index -Compress))
