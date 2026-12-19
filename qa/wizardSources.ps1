$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\panel\Wizard.ps1"
"Java 25: $(WizardGetJava -Major 25)"
"Java 21: $(WizardGetJava -Major 21)"
foreach ($k in 'Vanilla','Fabric','Forge','NeoForge','Purpur','Spigot') {
    try {
        $r=Get-WizardCore '26.4' $k ''
        Write-Output "$k $($r.build) $($r.major) $($r.algorithm) $($r.argFile)"
    } catch { Write-Output "$k $($_.Exception.Message) $($_.ScriptStackTrace)" }
}
