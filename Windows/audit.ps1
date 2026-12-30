$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
New-Item -Path Results -ItemType Directory -Force | Out-Null
$inputs = @('..\Shared\rhythms.json','..\Shared\history-v1.json','src\NghiMat.ico','src\Dawn.png','src\Dusk.png','src\NghiMat.csproj','src\ParityCases.cs','CheckCore\CheckCore.csproj','launch\NghiMat.cmd','Huong-dan.html')
foreach ($inputFile in $inputs) {
    if (!(Test-Path $inputFile -PathType Leaf)) { throw "Missing $inputFile" }
}
$fixtures = Get-Content '..\Shared\rhythms.json' -Raw -Encoding UTF8 | ConvertFrom-Json
$code = Get-Content src\Data.cs -Raw -Encoding UTF8
$audit = foreach ($f in $fixtures) {
    if (!$code.Contains($f.profile) -or $f.breaks.Count -ne 6 -or
        (($f.breaks | Measure-Object -Sum).Sum + 6 * $f.midpoint) -ne $f.total) { throw "Invalid fixture: $($f.profile)" }
    "PASS $($f.profile) / $($f.total)"
}
if ($fixtures.Count -ne 3) { throw 'Expected three profiles' }
$audit | Set-Content Results\Strings.txt -Encoding UTF8
$audit
