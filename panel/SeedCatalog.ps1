function Read-SeedRecords {
    $file=Get-Item -LiteralPath "$PSScriptRoot\SeedCatalog.json" -ErrorAction Stop
    if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -gt 8MB){throw 'Проверьте файл каталога миров.'}
    $stamp="$($file.FullName)|$($file.LastWriteTimeUtc.Ticks)|$($file.Length)"
    if($script:seedStore.stamp -ceq $stamp){return $script:seedStore.rows}
    $data=[IO.File]::ReadAllText($file.FullName,[Text.Encoding]::UTF8) | ConvertFrom-Json
    if($data.schema -ne 2 -or $data.edition -cne 'Java' -or !$data.seeds.Count){throw 'Не удалось прочитать каталог сидов. Проверьте установку CraftPanel.'}
    $seen=@{};$numbers=@{};$titles=@{}
    $allowed='scenic','rare','land','island','peaks','cherry','valley','structure','village','caves','build','hardcore','nostalgia','history','anomaly'
    foreach($row in $data.seeds){
        $n=0L
        foreach($key in 'categories','biomes','points','versions','photos','cameras'){
            if($row.$key -isnot [array]){throw 'Ожидался список в карточке мира.'}
        }
        foreach($value in @($row.title,$row.description,$row.shader)+$row.photos+$row.biomes+$row.versions+$row.categories){
            if($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value)){throw 'Проверьте описания в каталоге миров.'}
        }
        if($row.id -cnotmatch '^[a-z][a-z0-9-]{1,39}\z' -or $seen.ContainsKey($row.id) -or
           $row.seed -isnot [string] -or $row.seed -cnotmatch '^-?[0-9]+\z' -or ![long]::TryParse($row.seed,[ref]$n) -or
           $n.ToString() -cne $row.seed -or $numbers.ContainsKey($row.seed) -or !$row.title -or $titles.ContainsKey($row.title) -or
           !$row.description -or !$row.shader -or !$row.categories.Count -or !$row.biomes.Count -or $row.historical -isnot [bool] -or
           $row.recommended -isnot [bool] -or $row.rare -isnot [bool] -or
           $row.generation -cnotin 'default','amplified' -or !$row.versions.Count -or !$row.points.Count -or
           $row.photos.Count -lt 3 -or $row.photos.Count -gt 6 -or $row.photos.Count -ne $row.cameras.Count){
            throw 'В каталоге есть некорректная запись. Переустановите панель.'
        }
        foreach($tag in $row.categories){if($tag -cnotin $allowed){throw 'Неизвестная категория сида.'}}
        foreach($v in $row.versions){
            if($row.historical){
                if($v -cnotmatch '^[ab]\d+\.\d+(?:\.\d+)?(?:_\d+)?\z'){throw 'Неизвестная архивная версия.'}
            }elseif($v -cnotmatch $script:StableGameId){throw 'Неизвестная версия генератора мира.'}
        }
        foreach($point in $row.points){
            if($null -ne $point.y -and (($point.y -isnot [int] -and $point.y -isnot [long]) -or $point.y -lt -2048 -or $point.y -gt 2048)){
                throw 'Неверная высота в каталоге.'
            }
            if($point.label -isnot [string] -or !$point.label -or ($point.x -isnot [int] -and $point.x -isnot [long]) -or ($point.z -isnot [int] -and $point.z -isnot [long]) -or
               $point.x -lt -30000000 -or $point.x -gt 30000000 -or $point.z -lt -30000000 -or $point.z -gt 30000000){throw 'Неверные координаты в каталоге.'}
        }
        $seen[$row.id]=$true
        $numbers[$row.seed]=$true
        $titles[$row.title]=$true
    }
    $script:seedStore=@{stamp=$stamp;rows=$data.seeds}
    return $data.seeds
}
function Get-SeedRecord([string]$id) {
    $record=Read-SeedRecords | Where-Object {$_.id -ceq $id}
    if(!$record){throw 'Этот сид отсутствует в каталоге.'}
    return $record
}
function Get-SeedCatalog {
    if($Core -in 'Bedrock','PocketMine-MP','PowerNukkitX','Velocity','BungeeCord','Waterfall'){throw 'Нужен сервер Minecraft Java Edition.'}
    $rows=@(foreach($row in Read-SeedRecords){
        $item=$row.PSObject.Copy()
        $item | Add-Member -NotePropertyName compatible -NotePropertyValue (!$row.historical -and $Version -cin $row.versions)
        $item
    })
    return @{version=$Version;level=$LevelName;legacy=[bool]$Server.legacy;seeds=$rows}
}
