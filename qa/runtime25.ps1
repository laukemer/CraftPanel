# Windows PowerShell 5.1. Compare compiled and fallback readers on the same fixtures.
$ErrorActionPreference='Stop'
$panel=[IO.Path]::GetFullPath("$PSScriptRoot\..\panel")
$Utf=[Text.UTF8Encoding]::new($false)
$base=Join-Path ([IO.Path]::GetTempPath()) ('cp-tail-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($base)
$old=$env:LOCALAPPDATA,$env:CRAFT_PATH,$env:CRAFT_MODE
$env:LOCALAPPDATA=$base
$checks=0
function Confirm-Case([bool]$ok,[string]$name){
    if(!$ok){ throw "FAIL $name" }
    $script:checks++
}
try {
    . "$panel\Read.ps1"
    $path=Join-Path $base 'latest.log'
    [IO.File]::WriteAllText($path,'test',$Utf)
    $null=Read-PanelTail $path
    $fast=$script:LogReader
    Confirm-Case ($fast -is [type]) 'Build CraftPanel.exe first'
    $sample="a`rb`r`n`r`n"+[char]27+"[31mТест 😀`nSecret = no-print`nPassword: a1`ntoken=x accessKey=q"
    foreach($value in @('',"a`n","`n`n",$sample,('X'*2501),("line`n"*20),("Слово🌿`n"*12000),("`r"*65001),('a'*2MB),('A'*2MB+$sample),("Тест`r`n"*212000))){
        [IO.File]::WriteAllText($path,$value,$Utf)
        foreach($count in 5,500){
            $script:LogReader=$false
            $expected=@(Read-PanelTail $path $count)
            $script:LogReader=$fast
            $got=@(Read-PanelTail $path $count)
            Confirm-Case ($got.Count -eq $expected.Count -and ($got -join "|") -ceq ($expected -join "|")) "tail $count length $($value.Length)"
        }
    }
    [IO.File]::WriteAllText($path,$sample,[Text.Encoding]::UTF8)
    $clean=@(Read-PanelTail $path 3500)
    Confirm-Case (($clean -join ' ') -cnotmatch 'no-print|a1|=x|=q|\x1b' -and $clean[-1] -ceq 'token=*** accessKey=***') 'masking'
    $out=[IO.Compression.GZipStream]::new([IO.File]::Create("$path.gz"),[IO.Compression.CompressionMode]::Compress)
    try{$bytes=$Utf.GetBytes($sample);$out.Write($bytes,0,$bytes.Length)}finally{$out.Dispose()}
    Confirm-Case ((@(Read-PanelTail "$path.gz" 3500) -join '|') -ceq ($clean -join '|')) 'gzip'
    foreach($enc in [Text.Encoding]::Unicode,[Text.Encoding]::BigEndianUnicode,[Text.Encoding]::UTF32) {
        [IO.File]::WriteAllText($path,("Secret = no-print"+('X'*80)+"`n")*14000,$enc)
        $masked=@(Read-PanelTail $path 500)
        Confirm-Case ($masked.Count -eq 500 -and !($masked -cne 'Secret = ***')) "encoded $($enc.WebName)"
    }
    [IO.File]::WriteAllText($path,$sample,$Utf)
    $open=[IO.File]::Open($path,'Open','Read','ReadWrite,Delete')
    try{
        [IO.File]::Move($path,"$path.old")
        [IO.File]::WriteAllText($path,'after rotation',$Utf)
        Confirm-Case ((Read-PanelTail $path) -ceq 'after rotation' -and $fast::Read($open,5)[-1] -ceq $clean[-1]) 'rotation'
    }finally{$open.Dispose()}
    $method=$fast.Assembly.GetType('CraftPanel').GetMethod('NeedsTick',[Reflection.BindingFlags]'NonPublic,Static')
    $policy=Join-Path $base 'policy.json'
    $settings=@{backupAt='';commandAt='';startAt='';restart=$false}
    foreach($flag in 'none','backupAt','commandAt','startAt','restart','malformed','unknown'){
        $copy=$settings.Clone()
        if($flag -eq 'restart'){$copy.restart=$true}
        if($flag -like '*At'){$copy[$flag]='00:01'}
        if($flag -eq 'unknown'){$copy.Remove('startAt')}
        $body=if($flag -eq 'malformed'){'{'}else{$copy|ConvertTo-Json -Compress}
        [IO.File]::WriteAllText($policy,$body,$Utf)
        Confirm-Case ($method.Invoke($null,@([string]$policy)) -eq ($flag -ne 'none')) "scheduler $flag"
    }
    . "$panel\Library.ps1"
    . "$panel\Options.ps1"
    . "$panel\native\Diagnostics.ps1" -DeferredContext
    foreach($legacy in $false,$true,$false){
        $Server=@{legacy=$legacy;java='test-java'}
        $Version=if($legacy){'26.4'}else{'1.12.2'}
        $env:CRAFT_PATH=Join-Path $base "profile-$legacy"
        $env:CRAFT_MODE=if($legacy){'original'}else{'managed'}
        $null=[IO.Directory]::CreateDirectory($env:CRAFT_PATH)
        $Schema=New-PanelSchema
        . Initialize-McContext
        Confirm-Case (($Java -eq 'test-java') -ne $legacy -and $Schema.Contains('spawn-animals') -ne $legacy -and $Latest -eq "$env:CRAFT_PATH\logs\latest.log" -and ($ProfileLimits.Count -gt 0) -eq $legacy) "context $legacy"
    }
    "runtime25 passed $checks checks"
} finally {
    $env:LOCALAPPDATA,$env:CRAFT_PATH,$env:CRAFT_MODE=$old
    if([IO.Path]::GetDirectoryName($base) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and [IO.Path]::GetFileName($base) -match '^cp-tail-[a-f0-9]{32}$'){
        Remove-Item -LiteralPath $base -Recurse -Force
    }
}
