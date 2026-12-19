# Windows PowerShell 5.1. The portable format is data only. No shell, NBT,
# datapack commands, file names or download targets come from the archive.
$ThemeUtf=[Text.UTF8Encoding]::new($false)
$ThemeFolder=Join-Path $ServiceHome 'templates'
$ThemeCores='Vanilla','Fabric','Forge','NeoForge','Quilt','Paper','Purpur','Spigot','Folia'
function Get-PanelThemes {
    $rows=@'
surv-classic|Классическое выживание|Деревни, шахты и дракон. Обычный спавн без надстроек.|classic|3
surv-plus|Vanilla+|Исследуйте новые строения с Fabric API и Structory.|plus|4
surv-smp|SMP|Общий мир, защищённый спавн и личные точки дома с Homes.|smp|5
surv-trade|Золотая биржа|Продайте слиток через /trigger cp_sell. За 3 монеты получите алмаз через /trigger cp_buy.||4
surv-claims|Частные владения|Защищайте участки золотой лопатой. Серверный мод Flan и Fabric API.||4
surv-hard|Хардкор|Высокая сложность и одна жизнь. Берегите свой мир.|hard|4
surv-chaos|Анархия|Открытый мир без защиты спавна, PvP и сложные противники.|chaos|5
surv-one|OneBlock|Ломайте центральный блок для получения новых ресурсов в пустоте.|one|3
surv-sky|SkyBlock|Парящий остров с деревом, лавой, льдом и семенами.|sky|3
surv-earth|Меридиан · Earth SMP|Экспедиции с компасом по крупным биомам. Для точной карты Земли импортируйте свой мир.||5
game-bed|BedWars|Защитите кровать своей команды. Без неё после гибели придётся наблюдать за раундом.||4
game-sky|SkyWars|Соберите оружие на островах и сбросьте соперников в пустоту.||4
game-mystery|Murder Mystery|Один случайный игрок получает меч. Вычислите его и защитите остальных до конца раунда.||4
game-build|Build Battle|Стройте на своей половине по случайной теме. На показ работ отведено 30 секунд.||4
game-run|TNT Run|Песок под ногами осыпается. Удержитесь на площадке дольше остальных.||4
game-spleef|Spleef|Проламывайте снег под соперниками алмазной лопатой.||4
game-parkour|Паркур|Доберитесь по уступам до золотой платформы. Падение возвращает к старту.||3
game-hide|Прятки · Hide and Seek|Пока искатель ослеплён, спрячьтесь за укрытиями. Продержитесь три минуты.||4
game-kit|KitPvP|Бой до пяти побед над соперниками с мечом, луком и возрождением.||4
game-duel|Дуэли|Два игрока, равные комплекты оружия и одна жизнь.||3
game-sg|Survival Games|Найдите снаряжение в сундуках. Последний оставшийся игрок побеждает.||4
game-bridge|The Bridge|Прорвитесь через мост на противоположную изумрудную площадку.||4
world-rpg|Средневековый RPG|Каменные бастионы и развитие навыков с AuraSkills.|rpg|5
world-dream|Фэнтези|Храм из аметиста, крылья и фейерверки для первых полётов.||4
world-fall|После катастрофы|Ночи без рассвета и естественной регенерации. Берегите золотые яблоки.||4
world-zombie|Зомби-выживание|Постоянная ночь и новая волна зомби вне спавна каждую минуту.||4
world-tech|Технический сервер|Собирайте и проверяйте механизмы с Carpet, Fabric API и Lithium.|tech|5
world-magic|Алхимия|Башня чар, варочные стойки, пузырьки и ингредиенты для зельеварения.||4
world-beasts|Ловцы зверей|Приручайте животных с помощью стартового набора. Рейтинг учитывает рождение детёнышей.||4
world-city|Городской RolePlay|Кварталы из кварца и кирпича. Выбор роли через /trigger cp_red или /trigger cp_blue.||4
world-prison|Prison|Добывайте уголь в обновляемом карьере. Обменивайте его на очки через /trigger cp_sell.||4
world-factions|Фракции|Вступите в один из двух кланов через /trigger cp_red или /trigger cp_blue. Урон союзникам отключён.||5
world-creative|Творческий сервер|Плоский мир и инструменты WorldEdit для операторов.|build|4
world-friends|С друзьями|8 мест без PvP. После запуска добавьте друзей в белый список.|friends|3
hub-castle|Средневековый замок|Зубчатые башни, медные навершия и освещённые ворота.||3
hub-modern|Современный город|Панорама из стекла и белого бетона с фонарями.||3
hub-future|Футуристический спавн|Тёмные колонны с бирюзовыми маяками.||3
hub-islands|Летающие острова|Сады на четырёх островках соединены мостами.||3
hub-japan|Японский сад|Вишни и алые ворота над каменными дорожками.||3
hub-pirate|Пиратская пристань|Дубовые настилы и мачты с полосатыми парусами.||3
hub-winter|Зимний спавн|Ледяная площадь и ели в снегу.||3
hub-fantasy|Фэнтези · Аметист|Парящие кристаллы и башни над облаками.||3
hub-underground|Подземный город|Закрытый каменный зал с потолком из глубинного сланца.||3
hub-space|Космическая станция|Ночное небо, стеклянный пол и светящиеся шлюзы.||3
hub-minimal|Минималистичное лобби|Открытая светлая площадка с низкими стенами.||3
'@
    $i=0
    foreach($line in $rows.Trim() -split '\r?\n'){
        $id,$name,$desc,$base,$heap=$line.Split('|')
        if(!$base){$base='custom'}
        $kind=$id.Split('-')[0]
        $cfg=@{name=$name;version='1.21.1';template=$base;heap=[int]$heap;core='Vanilla';spawn=16;game='survival';players=20;structures=$true;world='normal';pvp=$true;diff='normal'}
        if($base -in 'smp','rpg','build'){$cfg.core='Purpur'}
        if($base -in 'plus','tech' -or $id -eq 'surv-claims'){$cfg.core='Fabric'}
        if($base -eq 'hard'){$cfg.hardcore=$true;$cfg.diff='hard'}
        if($base -eq 'chaos'){$cfg.spawn=0;$cfg.diff='hard'}
        if($base -eq 'friends'){$cfg.whitelist=$true;$cfg.pvp=$false;$cfg.players=8}
        if($base -eq 'smp'){$cfg.spawn=32}
        if($base -in 'sky','one'){$cfg.world='flat';$cfg.spawn=0;$cfg.structures=$false}
        if($base -eq 'build'){$cfg.world='flat';$cfg.game='creative';$cfg.pvp=$false}
        if($id -eq 'surv-earth'){$cfg.world='large_biomes'}
        if($id -in 'world-zombie','world-fall'){$cfg.diff='hard'}
        if($kind -eq 'hub'){$cfg.pvp=$false;$cfg.game='adventure';$cfg.diff='peaceful'}
        if($id -eq 'world-prison'){$cfg.spawn=0;$cfg.world='flat'}
        if($kind -eq 'game'){
            $cfg.world='flat';$cfg.spawn=0;$cfg.structures=$false;$cfg.forceMode=$true
            $cfg.game='adventure';$cfg.diff='peaceful';$cfg.players=12
            if($id -eq 'game-duel'){$cfg.players=2}
            if($id -in 'game-build','game-parkour','game-spleef','game-run'){$cfg.pvp=$false}
        }
        @{id=$id;kind=$kind;desc=$desc;cfg=$cfg;index=$i;generated=($base -notin 'one','sky','classic','chaos','hard')}
        $i++
    }
}
function Get-ThemeFolder {
    $null=[IO.Directory]::CreateDirectory($ThemeFolder)
    foreach($dir in $ServiceHome,$ThemeFolder){if([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint){throw 'Папка шаблонов не должна быть ссылкой.'}}
    return $ThemeFolder
}
function ConvertTo-ThemeConfig($v) {
    $cfg=@{template='custom'}
    if($v.name -isnot [string] -or $v.name -notmatch '^[^\x00-\x1f]{1,60}$' -or !$v.name.Trim()){throw 'Задайте название до 60 символов.'}
    if($v.core -isnot [string] -or $v.core -cnotin $ThemeCores -or $v.version -isnot [string] -or $v.version -notmatch '^(1\.(?:18\.2|19|2[0-9])|2[6-9]\.\d{1,2})(?:\.\d{1,2})?$'){throw 'Шаблон требует поддерживаемый сервер Minecraft Java.'}
    if($v.game -isnot [string] -or $v.game -cnotin 'survival','adventure','creative','spectator' -or $v.diff -isnot [string] -or $v.diff -cnotin 'easy','peaceful','normal','hard'){throw 'Проверьте режим игры и сложность.'}
    foreach($k in 'name','version','core','game','diff'){$cfg[$k]=$v.$k}
    foreach($k in 'whitelist','pvp','hardcore','structures'){
        if($v.$k -isnot [bool]){throw 'Неверный формат правил.'}
        $cfg[$k]=$v.$k
    }
    foreach($range in @('heap',2,128),@('players',1,500),@('view',3,32),@('sim',3,32),@('spawn',0,10000)){
        $k=$range[0]
        if([string]$v.$k -notmatch '^\d{1,5}$' -or [int]$v.$k -lt $range[1] -or [int]$v.$k -gt $range[2]){throw "Параметр $k вне диапазона."}
        $cfg[$k]=[int]$v.$k
    }
    return $cfg
}
function New-ThemeRecord($Manifest) {
    if($Manifest.format -cne 'craftpanel.theme/1'){throw 'Неизвестный формат шаблона.'}
    if($Manifest.recipe){
        if($Manifest.recipe -isnot [string]){throw 'Неверный идентификатор.'}
        $record=Get-PanelThemes | Where-Object id -CEQ $Manifest.recipe | Select-Object -First 1
        if(!$record){throw 'Обновите каталог CraftPanel.'}
        return $record
    }
    $cfg=ConvertTo-ThemeConfig $Manifest.cfg
    return @{kind='own';cfg=$cfg;index=0;desc='Сохранённые параметры игры. Создаётся новый мир без модов и данных игроков.'}
}
function Get-ThemeManifest($record) {
    $m=@{format='craftpanel.theme/1'}
    if($record.kind -eq 'own'){$m.cfg=$record.cfg}else{$m.recipe=$record.id}
    return ConvertTo-Json $m -Compress -Depth 3
}
function Save-ThemeRecord($record){
    if($record.kind -ne 'own'){return $record.id}
    $dir=Get-ThemeFolder
    $id='own-'+[guid]::NewGuid().ToString('N')
    $stream=[IO.File]::Open("$dir\$id.json",'CreateNew','Write','None')
    try{$bytes=$ThemeUtf.GetBytes((Get-ThemeManifest $record));$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
    return $id
}
function Find-PanelTheme([string]$Id){
    if($Id -cmatch '^own-[0-9a-f]{32}$'){
        $row=New-ThemeRecord ((Read-MetaText "$(Get-ThemeFolder)\$Id.json" 8192)|ConvertFrom-Json)
        if($row.kind -ne 'own'){throw 'Неверный пользовательский шаблон.'}
        $row.id=$Id
        return $row
    }
    $row=Get-PanelThemes | Where-Object id -CEQ $Id | Select-Object -First 1
    if(!$row){throw 'Шаблон не найден.'}
    return $row
}

function Invoke-ThemeOperation($req){
    switch($req.op){
        'themeList'{
            $rows=@(Get-PanelThemes);$errors=0
            foreach($f in [IO.Directory]::GetFiles((Get-ThemeFolder),'own-*.json')){
                try{$rows+=Find-PanelTheme ([IO.Path]::GetFileNameWithoutExtension($f))}catch{$errors++}
            }
            foreach($r in $rows){
                $r.bytes=$ThemeUtf.GetByteCount((Get-ThemeManifest $r))
                if($r.generated){
                    $r.plan=@(Get-ThemePlan $r)
                    $r.bytes=0
                    $files=Get-ThemeFiles $r
                    foreach($v in $files.Values){$r.bytes+=$ThemeUtf.GetByteCount(($v -join [Environment]::NewLine)+[Environment]::NewLine)}
                }
            }
            return @{entries=$rows;invalid=$errors;cores=$ThemeCores}
        }
        'themeCreate'{
            $v=@{name=$req.name;core=$Server.core;version=$Server.version;heap=$Server.heap}
            foreach($p in @('game','gamemode','survival'),@('diff','difficulty','normal'),@('view','view-distance',10),@('sim','simulation-distance',10),@('spawn','spawn-protection',16),@('players','max-players',20)){
                $v[$p[0]]=Get-ServerProperty $properties $p[1] $p[2]
            }
            foreach($b in @('whitelist','white-list','false'),@('pvp','pvp','true'),@('hardcore','hardcore','false'),@('structures','generate-structures','true')){
                $v[$b[0]]=(Get-ServerProperty $properties $b[1] $b[2]) -eq 'true'
            }
            return Save-ThemeRecord (New-ThemeRecord @{format='craftpanel.theme/1';cfg=$v})
        }
        'themeImport'{
            $f=[IO.FileInfo]::new($req.themePath)
            if($f.Extension -ne '.zip' -or !$f.Exists -or $f.Length -gt 65536 -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Выберите ZIP шаблона CraftPanel до 64 КБ.'}
            $null=Assert-PlainPath $f.DirectoryName
            $z=[IO.Compression.ZipFile]::OpenRead($f.FullName)
            try{
                $e=$z.GetEntry('craftpanel-theme.json')
                if(!$e -or $z.Entries.Count -ne 1 -or $e.Length -gt 8192){throw 'Ожидается ZIP с единственным файлом craftpanel-theme.json до 8 КБ.'}
                $s=$e.Open()
                try{
                    $bytes=New-Object 'byte[]' 8193;$count=0
                    while(($n=$s.Read($bytes,$count,$bytes.Length-$count)) -gt 0){$count+=$n}
                    if($count -ne $e.Length){throw 'Повреждён манифест шаблона.'}
                    $item=New-ThemeRecord ($ThemeUtf.GetString($bytes,0,$count)|ConvertFrom-Json)
                }finally{$s.Dispose()}
            }finally{$z.Dispose()}
            return Save-ThemeRecord $item
        }
        'themeExport'{
            $dir=Assert-PlainPath $req.exportPath
            $row=Find-PanelTheme $req.recipe
            $file="CraftPanel-$($row.id).zip"
            if([IO.File]::Exists("$dir\$file")){throw 'Такой ZIP уже существует. Выберите другую папку.'}
            $z=[IO.Compression.ZipFile]::Open("$dir\$file",'Create')
            try{
                $s=$z.CreateEntry('craftpanel-theme.json').Open()
                try{$bytes=$ThemeUtf.GetBytes((Get-ThemeManifest $row));$s.Write($bytes,0,$bytes.Length)}finally{$s.Dispose()}
            }finally{$z.Dispose()}
            return $file
        }
        'themeRemove'{
            $row=Find-PanelTheme $req.recipe
            if($row.kind -ne 'own' -or $req.confirm -cne $row.id){throw 'Подтвердите удаление своего шаблона.'}
            [IO.File]::Delete("$(Get-ThemeFolder)\$($row.id).json")
            return 'Шаблон удалён. Серверы сохранены.'
        }
    }
}

# The preview and the actual lobby are generated from the same cuboids.
function Get-ThemePlan($r){
    $id=$r.id
    $palettes=@(
        'stone_bricks mossy_stone_bricks cut_copper','white_concrete light_blue_stained_glass sea_lantern',
        'deepslate_tiles cyan_concrete ochre_froglight','grass_block oak_log oak_leaves',
        'polished_andesite red_concrete cherry_leaves','spruce_planks dark_oak_log white_wool',
        'snow_block packed_ice spruce_leaves','purpur_block quartz_block amethyst_block',
        'deepslate_bricks tuff_bricks glowstone','tinted_glass iron_block blue_stained_glass',
        'smooth_quartz sandstone sea_lantern'
    )
    $i=[int]$r.index%11
    if($r.kind -eq 'hub'){$i=[int]$r.index-34}
    if($id -eq 'world-rpg'){$i=0}
    if($id -eq 'world-city'){$i=1}
    if($id -in 'world-dream','world-magic'){$i=7}
    $floor,$wall,$trim=$palettes[$i].Split(' ')
    $radius=if($i -eq 3){5}else{10}
    "-$radius 299 -$radius $radius 300 $radius $floor"
    '-1 300 -10 1 300 10 smooth_stone'
    '-10 300 -1 10 300 1 smooth_stone'
    '-1 300 -1 1 300 1 sea_lantern'
    foreach($x in -8,8){
        foreach($z in -8,8){
            $a=$x-1;$b=$x+1;$c=$z-1;$d=$z+1
            if($i -eq 3){
                "$( $x-3 ) 299 $( $z-3 ) $( $x+3 ) 300 $( $z+3 ) grass_block"
                "$a 300 $([math]::Min(0,$z)) $b 300 $([math]::Max(0,$z)) oak_planks"
            }
            if($i -in 3,4,6){
                "$x 301 $z $x 306 $z spruce_log"
                "$($x-2) 304 $($z-2) $($x+2) 305 $($z+2) $trim"
                "$a 306 $c $b 307 $d $trim"
                if($i -eq 6){"$x 308 $z $x 308 $z snow_block"}
            }elseif($i -eq 5){
                "$x 301 $z $x 309 $z $wall"
                "$b 303 $z $($b+3) 307 $z $trim"
                "$b 306 $z $($b+3) 306 $z red_wool"
            }else{
                $h=if($i -eq 10){302}elseif($i -eq 1){308+[int]($x -gt 0)*3+[int]($z -lt 0)*2}else{308}
                "$a 301 $c $b $h $d $wall"
                for($y=302;$y -lt $h;$y+=2){"$a $y $c $b $y $d $floor"}
                "$($x-2) $h $($z-2) $($x+2) $h $($z+2) $trim"
                "$x $($h+1) $z $x $($h+1) $z sea_lantern"
                if(!$i){foreach($dx in $a,$b){foreach($dz in $c,$d){"$dx 309 $dz $dx 309 $dz stone_bricks"}}}
            }
        }
    }
    foreach($z in -5,5){
        foreach($x in -3,3){"$x 301 $z $x 305 $z $wall";"$x 306 $z $x 306 $z sea_lantern"}
        "-4 305 $z 4 305 $z $wall"
        if($i -eq 4){"-5 307 $z 5 307 $z blackstone"}
    }
    if($i -eq 8){
        '-10 309 -10 10 309 10 deepslate_tiles'
        foreach($x in -10,10){"$x 301 -10 $x 308 10 stone"}
        foreach($z in -10,10){"-10 301 $z 10 308 $z stone"}
    }
    if($id -eq 'world-prison'){'-5 299 6 5 300 9 coal_ore';'-5 298 6 5 298 9 bedrock'}
    if($id -eq 'world-magic'){'-4 301 1 -4 301 1 brewing_stand';'4 301 1 4 301 1 enchanting_table'}
}

function Get-ThemeFiles($r){
    $id=$r.id
    $arena=$r.kind -eq 'game'
    $hint=if($arena){'Войти в раунд → /trigger cp_join'}elseif($id -eq 'world-prison'){'Продать уголь → /trigger cp_sell'}else{'В мир → /trigger cp_go'}
    $files=@{
        'pack.mcmeta'='{"pack":{"pack_format":48,"description":"CraftPanel · Java 1.21.1"}}'
        'data\minecraft\tags\function\load.json'='{"values":["cp_theme:load"]}'
        'data\minecraft\tags\function\tick.json'='{"values":["cp_theme:tick"]}'
    }
    $f=@{
        load=@('execute unless data storage cp_theme:state ready run forceload add -16 -16 15 15')
        tick=@(
            'execute unless data storage cp_theme:state ready if loaded -16 300 -16 if loaded 15 300 -16 if loaded -16 300 15 if loaded 15 300 15 run function cp_theme:setup',
            'execute if data storage cp_theme:state ready if entity @a run function cp_theme:loop'
        )
        setup=@('gamerule spawnRadius 0','setworldspawn 0 301 0','scoreboard objectives add cp_menu trigger','scoreboard objectives add cp_clock dummy','scoreboard objectives add cp_days minecraft.custom:minecraft.play_time','scoreboard objectives setdisplay list cp_days','scoreboard players set #time cp_clock 0')
        loop=@('scoreboard players add #time cp_clock 1','execute if score #time cp_clock matches 20.. run function cp_theme:second')
        second=@('scoreboard players set #time cp_clock 0','execute as @a[tag=!cp_visitor] run function cp_theme:welcome','scoreboard players enable @a cp_menu','execute as @a[scores={cp_menu=1..}] run function cp_theme:menu')
        welcome=@('tag @s add cp_visitor','execute in minecraft:overworld run tp @s 0 301 0','function cp_theme:menu')
        menu=@('scoreboard players reset @s cp_menu',('tellraw @s {"text":"'+$r.cfg.name+' • '+$r.desc+'","color":"aqua"}'))
    }
    foreach($part in $r.plan){$f.setup+="fill $part"}
    $f.setup+=@('summon villager 2 301 2 {NoAI:1b,Invulnerable:1b,Silent:1b,PersistenceRequired:1b,CustomNameVisible:1b,CustomName:''{"text":"Проводник"}'',VillagerData:{profession:"minecraft:cartographer",level:1,type:"minecraft:plains"}}',
        ('summon text_display 0 303 3 {billboard:"center",alignment:"center",text:''{"text":"'+$hint+'","color":"gold"}''}'),
        'data modify storage cp_theme:state ready set value 1b')
    $cmd=if($arena){'cp_join'}elseif($id -eq 'world-prison'){'cp_sell'}else{'cp_go'}
    $f.menu+=('tellraw @s {"text":"['+$hint+']    /trigger cp_menu","clickEvent":{"action":"run_command","value":"/trigger '+$cmd+'"},"color":"gold"}')
    if($r.kind -eq 'hub' -or $arena){
        $f.setup+=@('gamerule doDaylightCycle false','gamerule doWeatherCycle false','time set noon')
        if($id -eq 'hub-space'){$f.setup+='time set midnight'}
        $f.loop+='execute as @a[gamemode=!spectator,tag=!cp_active,tag=!cp_left] at @s if entity @s[y=-64,dy=359] in minecraft:overworld run tp @s 0 301 0'
    }
    if($arena){Add-ThemeArena $f $id}
    else{
        $f.setup+='forceload remove -16 -16 15 15'
        if($id -ne 'world-prison'){
            $f.setup+='scoreboard objectives add cp_go trigger'
            $f.second+=@('scoreboard players enable @a cp_go','execute as @a[scores={cp_go=1..}] at @s run function cp_theme:travel')
            $f.travel=@('scoreboard players reset @s cp_go','execute unless entity @s[x=0,y=301,z=0,distance=..16] run return 0')
            if($r.kind -eq 'hub'){$f.travel+=@('tag @s add cp_left','gamemode survival @s')}
            $f.travel+=@('spreadplayers 0 0 64 420 false @s','execute at @s run spawnpoint @s ~ ~ ~')
            if($id -eq 'world-fall'){$f.travel+='give @s golden_apple 2'}
        }
        if($id -in 'world-prison','surv-trade'){
            $token=if($id -eq 'world-prison'){'coal'}else{'gold_ingot'}
            $f.setup+=@('scoreboard objectives add cp_money dummy "Монеты"','scoreboard objectives setdisplay sidebar cp_money','scoreboard objectives add cp_sell trigger','scoreboard objectives add cp_buy trigger')
            $f.second+=@('scoreboard players enable @a cp_sell','scoreboard players enable @a cp_buy','execute as @a[scores={cp_sell=1..}] run function cp_theme:sell','execute as @a[scores={cp_buy=1..}] run function cp_theme:buy')
            $f.sell=@('scoreboard players reset @s cp_sell',"execute if items entity @s inventory.* $token run return run function cp_theme:pay","execute if items entity @s hotbar.* $token run function cp_theme:pay")
            $f.pay=@("execute if entity @s[gamemode=!creative] store success score @s cp_clock run clear @s $token 1",'execute if score @s cp_clock matches 1 run scoreboard players add @s cp_money 1','scoreboard players set @s cp_clock 0')
            $f.buy=@('scoreboard players reset @s cp_buy','execute if score @s cp_money matches 3.. run give @s diamond','execute if score @s cp_money matches 3.. run scoreboard players remove @s cp_money 3')
            if($id -eq 'world-prison'){
                $f.second+=@('scoreboard players add #quarry cp_clock 1','execute if score #quarry cp_clock matches 60.. run fill -5 299 6 5 300 9 coal_ore replace air','execute if score #quarry cp_clock matches 60.. run scoreboard players set #quarry cp_clock 0','execute as @a unless items entity @s hotbar.* iron_pickaxe unless items entity @s inventory.* iron_pickaxe run give @s iron_pickaxe')
            }
        }else{
            $stat=if($id -eq 'world-beasts'){'minecraft.custom:minecraft.animals_bred "Потомство"'}else{'minecraft.custom:minecraft.mob_kills "Мобы"'}
            $f.setup+=@("scoreboard objectives add cp_mobs $stat",'scoreboard objectives setdisplay sidebar cp_mobs')
        }
        if($id -in 'world-factions','world-city'){
            foreach($color in 'red','blue'){
                $role=if($id -eq 'world-city'){if($color -eq 'red'){'Стража'}else{'Торговцы'}}else{if($color -eq 'red'){'Рубин'}else{'Лазурит'}}
                $f.setup+=@(('team add cp_'+$color+' "'+$role+'"'),"team modify cp_$color color $color","team modify cp_$color friendlyFire false","scoreboard objectives add cp_$color trigger")
                $f.second+=@("scoreboard players enable @a[team=] cp_$color","execute as @a[team=,scores={cp_$color=1..}] run team join cp_$color @s","scoreboard players reset @a[scores={cp_$color=1..}] cp_$color")
            }
        }
        switch($id){
            'world-magic' {$f.welcome+=@('give @s glass_bottle 12','give @s nether_wart 4','give @s blaze_powder 5','give @s sugar 4')}
            'world-beasts' {$f.welcome+=@('give @s bone 16','give @s cod 16','give @s wheat 32','give @s lead 4')}
            'world-dream' {$f.welcome+=@('give @s elytra','give @s firework_rocket 16')}
            'surv-earth' {$f.welcome+='give @s compass'}
            'world-fall' {$f.setup+=@('gamerule doDaylightCycle false','time set midnight','gamerule naturalRegeneration false')}
            'world-zombie' {
                $f.setup+=@('gamerule doDaylightCycle false','time set midnight')
                $f.second+=@('scoreboard players add #wave cp_clock 1','execute if score #wave cp_clock matches 60.. as @a[gamemode=survival] at @s if entity @s[y=-64,dy=340] positioned ~8 ~ ~ if block ~ ~ ~ air run summon zombie','execute if score #wave cp_clock matches 60.. run scoreboard players set #wave cp_clock 0')
            }
        }
    }
    foreach($key in $f.Keys){$files["data\cp_theme\function\$key.mcfunction"]=$f[$key]}
    return $files
}

function Add-ThemeArena($f,$id){
    # All match commands are scoped to a new, dedicated flat world. Only players
    # who enqueue via the trigger become participants. No temporary OP grants.
    $single=$id -in 'game-build','game-parkour'
    $team=$id -in 'game-bed','game-bridge'
    $min=if($single){1}else{2}
    $f.setup+=@('gamerule doMobSpawning false','gamerule doImmediateRespawn true','gamerule doTileDrops false','gamerule keepInventory true','gamerule doEntityDrops false','gamerule fallDamage false','gamerule doFireTick false','gamerule mobGriefing false','scoreboard objectives add cp_join trigger','scoreboard objectives add cp_out deathCount','scoreboard objectives add cp_kill playerKillCount','scoreboard objectives add cp_wins dummy "Победы"','scoreboard objectives setdisplay sidebar cp_wins','scoreboard players set #round cp_clock 0','scoreboard players set #pause cp_clock 0')
    $f.setup+='scoreboard players set #match cp_clock 0'
    $f.cleanup=@('tag @s remove cp_active','tag @s remove cp_hunter','tag @s remove cp_red','tag @s remove cp_blue','tag @s remove cp_member','gamemode adventure @s','execute in minecraft:overworld run tp @s 0 301 0','effect clear @s','clear @s','function cp_theme:menu')
    if($team){$f.cleanup+='team leave @s'}
    # A player may disconnect during a round and rejoin after other rounds have begun.
    $f.loop=@('execute as @a[tag=cp_member] unless score @s cp_clock = #match cp_clock run function cp_theme:cleanup')+$f.loop
    $f.second+=@('scoreboard players remove #pause cp_clock 1','execute if score #round cp_clock matches 1.. run function cp_theme:playing','execute if score #round cp_clock matches 0 if score #pause cp_clock matches ..0 run function cp_theme:queue')
    $f.queue=@('scoreboard players enable @a cp_join','execute store result score #players cp_clock if entity @a[scores={cp_join=1..}]',('execute if score #players cp_clock matches 1 run title @a[scores={cp_join=1..}] actionbar {"text":"В очереди • нужно '+$min+'","color":"aqua"}'),"execute if score #players cp_clock matches $min.. run function cp_theme:begin")
    $f.begin=@(
        'scoreboard players set #round cp_clock 180','scoreboard players set #side cp_clock 0',
        'scoreboard players add #match cp_clock 1','tag @a[scores={cp_join=1..}] add cp_active','tag @a[tag=cp_active] add cp_member','execute as @a[tag=cp_member] run scoreboard players operation @s cp_clock = #match cp_clock','scoreboard players reset @a cp_join',
        'fill -15 249 -15 15 271 15 air','kill @e[type=item,x=-16,y=246,z=-16,dx=32,dy=35,dz=32]','kill @e[type=arrow,x=-16,y=246,z=-16,dx=32,dy=35,dz=32]',
        'fill -14 251 -14 14 251 14 smooth_stone','fill -14 251 -14 -12 251 14 red_concrete','fill 12 251 -14 14 251 14 blue_concrete',
        'tag @a remove cp_hunter','tag @a remove cp_red','tag @a remove cp_blue',
        'scoreboard players set @a cp_out 0','scoreboard players set @a cp_kill 0',
        'clear @a[tag=cp_active]','effect clear @a[tag=cp_active]','effect give @a[tag=cp_active] instant_health 1 4 true',
        'execute as @a[tag=cp_active,sort=random] run function cp_theme:side',
        'title @a[tag=cp_active] title {"text":"Старт!","color":"gold"}'
    )
    $f.side=@('execute if score #side cp_clock matches 0 run tag @s add cp_red','execute if score #side cp_clock matches 1 run tag @s add cp_blue','scoreboard players add #side cp_clock 1','execute if score #side cp_clock matches 2 run scoreboard players set #side cp_clock 0')
    $f.loop+=@('execute if score #round cp_clock matches 1.. as @a[tag=cp_active] at @s if entity @s[y=-64,dy=310] run function cp_theme:fall','execute if score #round cp_clock matches 1.. as @a[tag=cp_active,scores={cp_out=1..}] at @s run function cp_theme:fall')
    $f.enter=@('scoreboard players set @s cp_out 0','tp @s[tag=cp_red] -11 252 0 -90 0','tp @s[tag=cp_blue] 11 252 0 90 0')
    $f.fall=@('scoreboard players set @s cp_out 0','tag @s remove cp_active','gamemode spectator @s','tp @s 0 262 0')
    $f.playing=@('scoreboard players remove #round cp_clock 1','title @a[tag=cp_active] actionbar [{"text":"Осталось • "},{"score":{"name":"#round","objective":"cp_clock"}},{"text":" с"}]')
    $f.end=@('scoreboard players set #round cp_clock 0','scoreboard players set #pause cp_clock 5','tellraw @a [{"text":"Раунд завершён  ","color":"gold"},{"selector":"@a[tag=cp_active]"}]','scoreboard players add @a[tag=cp_active] cp_wins 1','scoreboard players add #match cp_clock 1','execute as @a[tag=cp_member] run function cp_theme:cleanup')
    $f.win=@('tag @a remove cp_active','tag @s add cp_active','function cp_theme:end')
    if($team){
        foreach($color in 'red','blue'){
            $f.setup+=@("team add cp_$color","team modify cp_$color color $color","team modify cp_$color friendlyFire false")
            $f.begin+="team join cp_$color @a[tag=cp_active,tag=cp_$color]"
            $f.playing+="execute if score #round cp_clock matches 1.. unless entity @a[tag=cp_active,tag=cp_$color] run function cp_theme:end"
        }
    }
    if($id -in 'game-bed','game-sky','game-bridge'){
        $f.begin+=@('fill -8 251 -14 8 251 14 air','fill -14 251 -14 14 251 -5 air','fill -14 251 5 14 251 14 air','fill -3 251 -3 3 251 3 quartz_block')
        $f.enter+=@('gamemode survival @s','give @s stone_sword','give @s oak_planks 48')
    }
    if($id -in 'game-mystery','game-sg','game-hide'){
        foreach($x in -8,-4,0,4,8){
            foreach($z in -10,-3,4,11){
                $f.begin+="fill $x 252 $z $($x+1) 255 $($z+2) bookshelf"
            }
        }
    }
    if($id -in 'game-duel','game-kit'){
        $f.enter+=@('give @s iron_sword','give @s bow','give @s arrow 12','item replace entity @s armor.chest with iron_chestplate')
    }
    switch($id){
        'game-bed' {
            $f.begin+=@('setblock -13 252 -1 red_bed[facing=south,part=foot]','setblock -13 252 0 red_bed[facing=south,part=head]','setblock 13 252 -1 blue_bed[facing=south,part=foot]','setblock 13 252 0 blue_bed[facing=south,part=head]')
            $f.fall=@('execute if entity @s[tag=cp_red] if block -13 252 0 red_bed run return run function cp_theme:enter','execute if entity @s[tag=cp_blue] if block 13 252 0 blue_bed run return run function cp_theme:enter')+$f.fall
            $f.enter=@('clear @s')+$f.enter
        }
        'game-sky' {
            $f.begin+=@('setblock 0 252 0 chest','item replace block 0 252 0 container.0 with bow','item replace block 0 252 0 container.1 with arrow 16')
        }
        'game-bridge' {
            $f.begin+=@('fill -9 251 -1 9 251 1 sandstone','fill -14 251 -4 -13 251 4 emerald_block','fill 13 251 -4 14 251 4 emerald_block')
            $f.fall=@('clear @s','function cp_theme:enter')
            foreach($color in 'red','blue'){
                $opposite=if($color -eq 'red'){'blue'}else{'red'}
                $x=if($color -eq 'red'){13}else{-14}
                $f.loop+="execute if score #round cp_clock matches 1.. if entity @a[tag=cp_active,tag=cp_$color,x=$x,y=252,z=-4,dx=1,dy=2,dz=8] run tag @a[tag=cp_$opposite] remove cp_active"
            }
        }
        'game-run' {
            $f.begin+=@('fill -14 250 -14 14 250 14 tnt','fill -14 251 -14 14 251 14 sand')
            $f.loop+='execute if score #round cp_clock matches 1.. as @a[tag=cp_active] at @s if block ~ ~-0.1 ~ sand run setblock ~ ~-1.1 ~ air'
            $f.enter+='effect give @s speed 180 1 true'
        }
        'game-spleef' {
            $f.begin+='fill -14 251 -14 14 251 14 snow_block'
            $f.enter+=@('gamemode survival @s','give @s diamond_shovel')
        }
        'game-parkour' {
            $f.begin+='fill -7 251 -14 14 251 14 air'
            for($i=0;$i -lt 6;$i++){
                $x=-5+3*$i;$y=252+$i;$z=($i%2)*2
                $f.begin+="fill $x $y $z $($x+1) $y $($z+1) prismarine"
            }
            $f.begin+='fill 13 258 -3 15 258 3 gold_block'
            $f.enter+='tp @s -10 252 0 -90 0'
            $f.fall=@('function cp_theme:enter')
            $f.loop+='execute if score #round cp_clock matches 1.. as @a[tag=cp_active,x=13,y=259,z=-3,dx=2,dy=1,dz=6,limit=1] run function cp_theme:win'
        }
        'game-kit' {
            $f.fall=@('clear @s','function cp_theme:enter')
            $f.playing+='execute as @a[tag=cp_active,scores={cp_kill=5..},limit=1] run function cp_theme:win'
        }
        'game-build' {
            $f.enter+=@('gamemode survival @s','give @s oak_planks 64','give @s white_wool 64','give @s glass 64','give @s oak_log 64','give @s stone_bricks 64','give @s lantern 16','give @s diamond_pickaxe','give @s diamond_axe','item replace entity @s[tag=cp_red] weapon.offhand with red_wool 64','item replace entity @s[tag=cp_blue] weapon.offhand with blue_wool 64')
            $f.begin+='execute store result score #subject cp_clock run random value 1..4'
            $i=0
            foreach($name in 'Маяк','Башня','Мельница','Корабль'){$i++;$f.begin+=('execute if score #subject cp_clock matches '+$i+' run tellraw @a {"text":"Тема • '+$name+'","color":"aqua"}')}
            $f.playing+=@('execute if score #round cp_clock matches 30 run gamemode spectator @a[tag=cp_active]','execute if score #round cp_clock matches 30 run title @a title {"text":"Показ работ"}')
            $f.fall=@('scoreboard players set @s cp_out 0','tp @s 0 252 0')
        }
        'game-sg' {
            foreach($x in -7,0,7){foreach($z in -8,0,8){
                $f.begin+=@("setblock $x 252 $z chest","item replace block $x 252 $z container.0 with stone_sword","item replace block $x 252 $z container.1 with shield")
            }}
            $f.enter+='gamemode survival @s'
        }
    }
    $f.begin+='execute as @a[tag=cp_active] run function cp_theme:enter'
    if($id -in 'game-hide','game-mystery'){
        $f.begin+=@('tag @a[tag=cp_active,sort=random,limit=1] add cp_hunter','give @a[tag=cp_hunter] diamond_sword','tellraw @a[tag=cp_hunter] {"text":"Вы охотник","color":"red"}')
        if($id -eq 'game-hide'){$f.begin+=@('effect give @a[tag=cp_hunter] blindness 18 2 true','effect give @a[tag=cp_hunter] slowness 18 10 true')}
        else{$f.begin+=@('give @a[tag=cp_active,tag=!cp_hunter] bow','give @a[tag=cp_active,tag=!cp_hunter] arrow 2')}
        $f.playing+=@('execute if score #round cp_clock matches 0 run tag @a[tag=cp_hunter] remove cp_active','execute if score #round cp_clock matches 1.. unless entity @a[tag=cp_hunter,tag=cp_active] run function cp_theme:end')
    }
    if(!$single -and !$team){
        $f.playing+=@('execute store result score #alive cp_clock if entity @a[tag=cp_active]','execute if score #round cp_clock matches 1.. if score #alive cp_clock matches ..1 run function cp_theme:end')
    }
    if($id -notin 'game-build','game-hide','game-mystery'){$f.playing+='execute if score #round cp_clock matches 0 run tag @a remove cp_active'}
    $f.playing+='execute if score #round cp_clock matches 0 if score #pause cp_clock matches ..0 run function cp_theme:end'
}
function Install-PanelTheme([string]$Folder,$Req){
    $r=Find-PanelTheme $Req.theme.id
    if($Req.core -cne $r.cfg.core -or $Req.version -cne $r.cfg.version -or $Req.template -cne $r.cfg.template -or $Req.pack -or $Req.jarPath){throw 'Выберите совместимую конфигурацию шаблона.'}
    if($r.kind -eq 'game' -and ($Req.hardcore -or $Req.spawn -ne 0 -or $Req.game -ne 'adventure' -or $Req.world -ne 'flat' -or $Req.pvp -ne $r.cfg.pvp -or ($r.id -eq 'game-duel' -and $Req.players -gt 2) -or ($r.id -notin 'game-build','game-parkour' -and $Req.players -lt 2))){throw 'Проверьте правила арены. Для дуэли нужно 2 места, для других сетевых игр минимум два.'}
    if($Req.world -eq 'flat' -and $r.cfg.template -notin 'one','sky' -and (Read-MetaText "$Folder\server.properties") -notmatch '(?m)^generator-settings='){
        [IO.File]::AppendAllText("$Folder\server.properties",'generator-settings={"biome":"minecraft:plains","layers":[{"height":1,"block":"minecraft:bedrock"},{"height":2,"block":"minecraft:dirt"},{"height":1,"block":"minecraft:grass_block"}]}' + [Environment]::NewLine,$ThemeUtf)
    }
    if($r.id -eq 'surv-claims'){
        . "$PSScriptRoot\Content.ps1"
        $null=Install-ContentBundle -ServerRoot $Folder -GameVersion $Req.version -ServerCore $Req.core -Projects @('fabric-api','flan')
    }
    Set-WizardProgress 'Подготовка шаблона и правил' 93
    $guide=@($r.cfg.name,$r.desc)
    if($r.generated){
        $r.plan=@(Get-ThemePlan $r)
        $base="$Folder\world\datapacks\craftpanel_theme"
        $files=Get-ThemeFiles $r
        foreach($path in $files.Keys){
            $out=Join-Path $base $path
            $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out))
            [IO.File]::WriteAllLines($out,[string[]]$files[$path],$ThemeUtf)
        }
        $guide+='/trigger cp_menu — показать подсказку и доступное действие.'
        if($r.kind -eq 'game'){$guide+='/trigger cp_join — в очередь на раунд до 3 минут. Используйте отдельный мир для арены. При вступлении и завершении раунда инвентарь участника очищается.'}
        elseif($r.id -ne 'world-prison'){$guide+='/trigger cp_go — отправиться со спавна в мир.'}
    }
    [IO.File]::WriteAllLines("$Folder\CraftPanel-Guide.txt",[string[]]$guide,$ThemeUtf)
}
