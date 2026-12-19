$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$lab=Join-Path $PSScriptRoot ('offline-test-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$env:LOCALAPPDATA=$lab
. "$root\panel\Wizard.ps1"
$first=Invoke-WizardOperation @{op='wizardMeta';force=$true}
$proxy=[Net.WebRequest]::DefaultWebProxy
try{
    # No system proxy changes. Only this test process uses the closed local endpoint.
    [Net.WebRequest]::DefaultWebProxy=[Net.WebProxy]::new('http://127.0.0.1:1')
    $fallback=Invoke-WizardOperation @{op='wizardMeta';force=$true}
    if(!$fallback.offline -or ($first.versions -join '|') -cne ($fallback.versions -join '|')){throw 'Wrong cache fallback'}
    $script:NoEngineCache=$true
    $denied=$false
    try{$null=Invoke-WizardOperation @{op='wizardMeta';force=$true}}catch{$denied=$true}
    if(!$denied){throw 'Network failure not propagated'}
    Write-Output "Cached versions $($fallback.versions.Count), unavailable upstream rejected without cache"
}finally{[Net.WebRequest]::DefaultWebProxy=$proxy}
