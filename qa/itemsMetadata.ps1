param([string]$Folder="$PSScriptRoot\items")
$ErrorActionPreference='Stop'
$reports=Join-Path $Folder 'generated\reports'
$r=Get-Content "$reports\registries.json" -Raw | ConvertFrom-Json -AsHashtable
$z=[IO.Compression.ZipFile]::OpenRead("$Folder\versions\26.4\server-26.4.jar")
function Read-Registry([string]$entry){
    $ref=$z.GetEntry("data/minecraft/$entry.json")
    if (!$ref) {throw $entry}
    $sr=[IO.StreamReader]::new($ref.Open())
    try {$sr.ReadToEnd() | ConvertFrom-Json -AsHashtable} finally {$sr.Dispose()}
}
function Expand-Tag([string[]]$tags,[string]$kind='item') {
    foreach ($tag in $tags) {
        $key=$tag -replace 'minecraft:', ''
        if ($key.StartsWith('#')) {Expand-Tag (Read-Registry "tags/$kind/$($key.Substring(1))").values $kind}
        else { $key }
    }
}
$meta=[ordered]@{}
foreach($key in 'attribute','mob_effect','potion','data_component_type') {
    $meta[$key]=$r["minecraft:$key"].entries.Keys -replace '^minecraft:', ''
}
$meta.items=@{}
$meta.enchantments=@{}
$meta.dyeable=@(Expand-Tag '#minecraft:cauldron_can_remove_dye')
$meta.trimmable=@(Expand-Tag '#minecraft:trimmable_armor')
foreach($file in $z.Entries) {
    if($file.FullName -match '^data/minecraft/enchantment/([^/]+)\.json$') {
        $key=$Matches[1];$enchant=Read-Registry "enchantment/$key"
        $meta.enchantments[$key]=@($enchant.max_level,@(Expand-Tag $enchant.supported_items | Sort-Object -Unique))
    }
}
$z.Dispose()
$defaults=@('attack_animation','lore','use_effects','interact_animation','break_sound','attribute_modifiers','repair_cost','tooltip_display','dispense_behavior','enchantments','item_name','item_model','max_stack_size','rarity','cooking_fuel','compostable','repairable','max_damage','damage')
foreach($file in Get-ChildItem "$reports\minecraft\components\item" -Filter '*.json') {
    $c=([IO.File]::ReadAllText($file.FullName) | ConvertFrom-Json -AsHashtable).components
    $keys=$c.Keys -replace '^minecraft:', '' | Where-Object {$_ -notin $defaults}
    $meta.items[$file.BaseName]=@([int]$c.'minecraft:max_stack_size',[int]$c.'minecraft:max_damage',($keys -join ' '))
}
$out=Join-Path (Split-Path -Parent $PSScriptRoot) 'panel\ItemFacts.json'
[IO.File]::WriteAllText($out,(ConvertTo-Json -InputObject $meta -Depth 10 -Compress))
"$($meta.items.Count) item records, $($meta.enchantments.Count) enchantments"
