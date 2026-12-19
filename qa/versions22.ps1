param([string]$Contact='',[string]$Only='')
$ErrorActionPreference='Stop'
$env:LOCALAPPDATA=Join-Path $PSScriptRoot 'versions22-lab'
. "$PSScriptRoot\..\panel\Wizard.ps1"
$passed=0
$failed=0
$meta=Invoke-WizardOperation @{op='wizardMeta'}
$j=Invoke-WizardOperation @{op='wizardMeta';java=$true}
"Games $($meta.versions.Count) latest $($meta.versions[0]) Java LTS $($j.lts -join ',')"
foreach($core in $meta.cores){
    if(($Only -and $core -notin $Only.Split(',')) -or $core -in 'Magma','Waterfall' -or ($core -in $script:EnginePaper -and !$Contact)){continue}
    try{
        $query=@{core=$core;version='';op='wizardBuilds';catalog=$true;contact=$Contact}
        $r=Invoke-WizardOperation $query
        if(!$r.builds[0].build -or $r.version -notin $r.versions){throw 'Empty catalog'}
        $rq=@{core=$core;version=$r.version;op='wizardCheck';contact=$Contact;pickedBuild=$r.builds[0].build}
        $file=Invoke-WizardOperation $rq
        if($rq.pickedBuild -cne $file.build){throw 'Build mismatch'}
        "$core $($r.versions.Count) versions, $($r.builds.Count) builds, $($r.version) → $($file.build) Java $($file.major) beta $($file.beta)"
        if($core -in 'Fabric','Paper','Purpur','Vanilla','Forge','NeoForge','Quilt','Spigot'){
            $query.version='1.21.1'
            $old=Invoke-WizardOperation $query
            if($old.version -ne $query.version -or $old.versions.Count -lt 2){throw 'Version switch failure'}
            if($core -in 'Fabric','Vanilla','Paper'){
                $query.experimental=$true
                $query.version=if($core -eq 'Paper'){'26.4-rc-2'}else{'26.4.1-rc-4'}
                $pre=Invoke-WizardOperation $query
                if($pre.version -ne $query.version -or !$pre.builds[0].beta){throw 'Missing preview'}
                $rq.version=$pre.version;$rq.pickedBuild=$pre.builds[0].build
                if(!(Invoke-WizardOperation $rq).beta){throw 'Preview was not flagged'}
            }
        }
        $passed++
    }catch{"FAIL $core $($_.Exception.Message) $($_.ScriptStackTrace)";$failed++}
}
"Catalog $passed passed, $failed failed"
if($failed){throw 'Catalog failure'}
