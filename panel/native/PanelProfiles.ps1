$ProfileLimits = @{
    View=@(3,32); Sim=@(3,32); Heap=@(2,20); Cpu=@(1,16); Lod=@(32,512)
    Threads=@(1,16); Ratio=@(0.05,1); Rate=@(1,128); Speed=@(10,50000); Total=@(10,200000)
}
function Set-McProfileValues([string]$Name,$Values) {
    if (!$Profiles.ContainsKey($Name)) { throw "Неизвестный профиль $Name" }
    $p=$Profiles[$Name]
    foreach ($pair in $Values.PSObject.Properties) {
        $key=$pair.Name
        $v=[string]$pair.Value
        $range=$ProfileLimits[$key]
        if (!$range -or $v -notmatch '^\d{1,6}(\.\d{1,2})?$' -or ($key -ne 'Ratio' -and $v.Contains('.')) -or
            [double]$v -lt $range[0] -or [double]$v -gt $range[1]) { throw "Недопустимое значение $Name / $key." }
        if ($key -eq 'Ratio') { $p[$key]=([double]$v).ToString('0.00',[cultureinfo]::InvariantCulture) }
        else { $p[$key]=[int]$v }
    }
    if ($p.Total -lt $p.Speed) { throw 'Общий лимит передачи должен быть не меньше лимита на игрока.' }
    if ($p.Sim -gt $p.View) { throw 'Радиус симуляции не должен превышать дальность прорисовки.' }
}
$ProfilePath=Join-Path $Root 'config\panel-profiles.json'
if ([IO.File]::Exists($ProfilePath)) {
    $savedProfiles=[IO.File]::ReadAllText($ProfilePath) | ConvertFrom-Json
    foreach ($entry in $savedProfiles.PSObject.Properties) { Set-McProfileValues $entry.Name $entry.Value }
}
