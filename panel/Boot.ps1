param([ValidateSet('BALANCED','PERFORMANCE','ULTRA_DISTANCE','TUNED')][string]$Mode,[switch]$Local)
$ErrorActionPreference='Stop'
$rootDir=$env:CRAFT_PATH
$trace=Join-Path $rootDir 'logs\panel-launch.log'
try {
    if ([IO.File]::Exists($trace)){[IO.File]::Delete($trace)}
    [IO.File]::WriteAllText($trace,"$Mode   $(Get-Date -Format s)"+[Environment]::NewLine)
    & "$PSScriptRoot\native\Run.ps1" -Mode $Mode -Local:$Local *>&1 | ForEach-Object {
        # A log viewer or a full disk must never disrupt the server controller.
        if ([string]$_ -notmatch '^\[\d\d:\d\d:\d\d\]') {
            try { [IO.File]::AppendAllText($trace,([string]$_+[Environment]::NewLine)) } catch {}
        }
    }
    if ($LASTEXITCODE -eq 1) { exit 1 }
} catch {
    try { [IO.File]::AppendAllText($trace,($_.Exception.Message+[Environment]::NewLine)) } catch {}
    exit 1
}
