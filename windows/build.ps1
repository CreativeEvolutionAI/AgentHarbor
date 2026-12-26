param([switch]$SmokeTest)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$checksums = @()
foreach ($rid in 'win-x64','win-arm64') {
    $dir = "out/$rid"
    $zip = "AgentHarbor-0.2.0-$rid.zip"
    dotnet publish AgentHarbor/AgentHarbor.csproj -c Release -r $rid --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true -o $dir
    if ($LASTEXITCODE) { throw "Publish $rid failed" }
    if ($SmokeTest -and $rid -eq 'win-x64') {
        $process = Start-Process -FilePath "$dir/AgentHarbor.exe" -ArgumentList '--smoke-test' -PassThru
        if (-not $process.WaitForExit(60000)) { $process.Kill(); throw 'UI test timeout' }
        if ($process.ExitCode -ne 0) { throw "UI test exit code $($process.ExitCode)" }
        Write-Host 'WinForms startup and editor smoke test passed'
    }
    Copy-Item ../LICENSE "$dir/LICENSE.txt"
    Copy-Item README.md "$dir/README.md"
    Compress-Archive -Path "$dir/AgentHarbor.exe","$dir/LICENSE.txt","$dir/README.md" -DestinationPath "out/$zip" -Force
    $hash = (Get-FileHash "out/$zip" -Algorithm SHA256).Hash.ToLowerInvariant()
    $checksums += "$hash  $zip"
}
$checksums | Set-Content out/SHA256SUMS-Windows -Encoding Ascii
