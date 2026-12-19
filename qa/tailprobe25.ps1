# Run from Windows x64 with Rust 2024, Clippy, rustfmt and cargo-audit installed.
# Compare opening the same log and selecting a byte window, excluding decoding.
$ErrorActionPreference='Stop'
$probe=Join-Path $PSScriptRoot 'tailprobe'
Push-Location $probe
try {
    & cargo fmt --check
    if($LASTEXITCODE){throw 'fmt failed'}
    & cargo clippy --locked --all-targets -- -D warnings
    if($LASTEXITCODE){throw 'clippy failed'}
    & cargo test --locked
    if($LASTEXITCODE){throw 'tests failed'}
    & cargo audit
    if($LASTEXITCODE){throw 'audit failed'}
    & cargo build --locked --release --target-dir "$probe\target"
    if($LASTEXITCODE){throw 'build failed'}
    $cs="$probe\target\Probe.exe"
    $rust="$probe\target\release\tailprobe.exe"
    & "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:exe /platform:x64 /optimize+ /codepage:65001 "/out:$cs" "$probe\..\..\panel\LogTail.cs" "$probe\Probe.cs"
    if($LASTEXITCODE){throw 'csc failed'}
    $fixture=Join-Path $probe 'target\sample.log'
    [IO.File]::WriteAllText($fixture,("[13:07:18] [Server thread/INFO]: <Builder0> Тест строки 0 "+[char]27+"[0m"+[char]10)*40000,[Text.UTF8Encoding]::new($false))
    $samples=@{}
    foreach($exe in $rust,$cs){
        $samples[$exe]=@()
        $null=& $exe $fixture 20
        if($LASTEXITCODE){throw 'warmup failed'}
    }
    foreach($i in 1..7){
        foreach($exe in $rust,$cs){
            $answer=& $exe $fixture 1500
            if($LASTEXITCODE -or $answer -notmatch '^96000000 (\d+)$'){throw "Unexpected byte total $answer"}
            $samples[$exe]+=[int64]$Matches[1]/1500
        }
    }
    foreach($exe in $rust,$cs){
        "$([IO.Path]::GetFileName($exe)) median us $([math]::Round(($samples[$exe]|Sort-Object)[3],2))"
    }
    $launch=foreach($idx in 1..21){
        $clock=[Diagnostics.Stopwatch]::StartNew()
        $answer=& $rust $fixture 1
        $clock.Stop()
        if($LASTEXITCODE -or $answer -notmatch '^64000 '){throw 'Launch failed'}
        $clock.Elapsed.TotalMilliseconds
    }
    "PowerShell Rust process median ms $([math]::Round(($launch|Sort-Object)[10],3))"
} finally { Pop-Location }
