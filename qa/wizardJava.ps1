$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\panel\Wizard.ps1"
$script:WizardBase=Join-Path $PSScriptRoot ('wizard-jdk-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$p=WizardGetJava -Major 21 -Install -Jdk
if (!$p -or !(Test-Path -LiteralPath $p)) { throw 'Java 21 unavailable' }
Write-Output "JDK verified at $p"
