param([switch]$Vanilla)
$ErrorActionPreference='Stop'
$w=Split-Path -Parent $PSScriptRoot
$qa="$PSScriptRoot\theme-lab"
$env:LOCALAPPDATA=$qa
$null=[IO.Directory]::CreateDirectory($qa)
. "$w\panel\Library.ps1"
. "$w\panel\Wizard.ps1"
. "$w\panel\Themes.ps1"
$records=Invoke-ThemeOperation @{op='themeList'}
if(@($records.entries|Where-Object kind -ne 'own').Count -ne 45){throw 'catalog size'}
$target=Join-Path $qa ([guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($target)
$properties="max-players=10"
$Server=@{core='Fabric';version='26.4';heap=4}
$id=Invoke-ThemeOperation @{op='themeCreate';name='QA'}
$file=Invoke-ThemeOperation @{op='themeExport';recipe=$id;exportPath=$target}
$copy=Invoke-ThemeOperation @{op='themeImport';themePath="$target\$file"}
if((Find-PanelTheme $copy).cfg.players -ne 10){throw 'bad import'}
foreach($key in $id,$copy){
    try{Invoke-ThemeOperation @{op='themeRemove';recipe=$key};throw 'unconfirmed deletion'}catch{if($_.Exception.Message -eq 'unconfirmed deletion'){throw}}
    $null=Invoke-ThemeOperation @{op='themeRemove';recipe=$key;confirm=$key}
}
$zip=[IO.Compression.ZipFile]::Open("$target\bad.zip",'Create')
try{$null=$zip.CreateEntry('../escape.txt')}finally{$zip.Dispose()}
try{Invoke-ThemeOperation @{op='themeImport';themePath="$target\bad.zip"};throw 'unsafe import'}catch{if($_.Exception.Message -eq 'unsafe import'){throw}}
$pack="$target\world\datapacks\craftpanel_theme"
$r=Find-PanelTheme 'game-bed'
$req=$r.cfg.Clone();$req.theme=@{id=$r.id}
Install-PanelTheme $target $req
$fn="$pack\data\cp_theme\function"
foreach($r in $records.entries){
    if(!$r.generated){continue}
    $files=Get-ThemeFiles $r
    foreach($path in $files.Keys){
        if(!$path.EndsWith('.mcfunction')){continue}
        $n=[IO.Path]::GetFileName($path)
        [IO.File]::WriteAllLines("$fn\$($r.id)-$n",[string[]]$files[$path],$ThemeUtf)
    }
}
Write-Host "45 recipes, custom export + import + removal, unsafe ZIP, $([IO.Directory]::GetFiles($fn).Length) functions ready"
if(!$Vanilla){return}
if((Get-FileHash "$qa\server.jar" -Algorithm SHA1).Hash -ne '59353fb40c36d304f2035d51e7d6e6baa98dc05c'){throw 'Verify Mojang 1.21.1 server.jar'}
$java="$env:USERPROFILE\Desktop\сервер\runtime\jdk-25.0.5.1+2\bin\java.exe"
Copy-Item -LiteralPath "$PSScriptRoot\lab\local1\eula.txt" -Destination $target
[IO.File]::AppendAllLines("$target\server.properties", [string[]]@('server-ip=127.0.0.1','server-port=0','level-type=minecraft\:flat','generate-structures=false','view-distance=3','simulation-distance=3','max-players=1'),$ThemeUtf)
$opts=New-Object Diagnostics.ProcessStartInfo
$opts.WorkingDirectory=$target
$opts.FileName=$java
$opts.Arguments='-Xmx1500m -XX:ActiveProcessorCount=3 -jar ..\server.jar nogui'
$opts.UseShellExecute=$false
$opts.CreateNoWindow=$true
$opts.RedirectStandardInput=$true
$opts.RedirectStandardOutput=$true
$opts.RedirectStandardError=$true
$p=[Diagnostics.Process]::Start($opts)
$stdout=$p.StandardOutput.ReadToEndAsync()
$stderr=$p.StandardError.ReadToEndAsync()
try{
    for($i=0;$i -lt 100 -and !$p.HasExited;$i++){
        Start-Sleep -Milliseconds 500
        if([IO.File]::Exists("$target\logs\latest.log") -and (Get-Content "$target\logs\latest.log" -Tail 10|Select-String 'Done \(')){break}
    }
    if(!$p.HasExited){
        Start-Sleep -Seconds 2
        foreach($cmd in 'data get storage cp_theme:state ready','function cp_theme:begin','execute if block -13 252 0 red_bed run say BED_OK','execute if block 0 300 0 sea_lantern run say SPAWN_OK','function cp_theme:end','stop'){$p.StandardInput.WriteLine($cmd)}
    }
    if(!$p.WaitForExit(30000)){throw 'QA shutdown timeout'}
    $output=$stdout.Result+$stderr.Result
    [IO.File]::WriteAllText("$target\console.txt",$output)
    Write-Host "$target\console.txt"
    $output -split '\r?\n' | Select-String 'ERROR|BED_OK|SPAWN_OK|Exception|has the following|Done \(' | Select-Object -First 45
    if($output -notmatch 'BED_OK' -or $output -notmatch 'SPAWN_OK' -or $output -match 'ERROR'){throw 'Validation failed'}
}finally{$p.Dispose()}
