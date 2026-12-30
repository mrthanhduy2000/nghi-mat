param([switch]$Staged)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$env:NGHIMAT_TEST_ID=[guid]::NewGuid().ToString('N')
$root=Join-Path ([IO.Path]::GetTempPath()) ("Ngh"+[char]0x1ec9+" m"+[char]0x1eaf+"t th"+[char]0x1eed+" "+$env:NGHIMAT_TEST_ID)
$report=Join-Path $pwd 'Results\Install.txt'
$exe=if($Staged){Join-Path $pwd 'Staging\NghiMat.exe'}else{Join-Path $pwd 'Release\NghiMat.exe'}
$startup=Join-Path $root 'Startup\NghiMatWindows.lnk'
$installed=Join-Path $root 'Programs\NghiMatWindows\NghiMat.exe'
$db=Join-Path $root 'NghiMatWindows'
[IO.Directory]::CreateDirectory($db)|Out-Null
[IO.Directory]::CreateDirectory((Split-Path $report))|Out-Null
[IO.File]::WriteAllText((Join-Path $db 'wake-hint.txt'),'off')
[IO.File]::WriteAllText((Join-Path $db 'label.txt'),'off')
[IO.File]::WriteAllText($report,"Sandbox $root`r`n")
function Invoke-NghiMatCheck([string]$command,[int]$expect=0){
 $out=Join-Path $root 'result.txt'
 $p=Start-Process -FilePath $exe -ArgumentList $command -PassThru -WindowStyle Hidden
 if(!$p.WaitForExit(45000)){throw "timeout $command"}
 $p.WaitForExit()
 $result=if(Test-Path $out){[IO.File]::ReadAllText($out).Trim()}else{"no output"}
 $ok=if($p.ExitCode -eq $expect){'PASS'}else{'FAIL'}
 $line="$ok $command expected=$expect actual=$($p.ExitCode) $result"
 Write-Output $line
 [IO.File]::AppendAllText($report,$line+[Environment]::NewLine)
 if($ok -eq 'FAIL'){throw $line}
}
function Assert-NghiMatState($ok,$name){
 if(!$ok){throw "FAIL $name"}
 [IO.File]::AppendAllText($report,"PASS $name"+[Environment]::NewLine)
}
try{
 Invoke-NghiMatCheck status 1
 Invoke-NghiMatCheck install
 Assert-NghiMatState ((Test-Path $startup) -and (Test-Path $installed)) 'startup and EXE exist'
 $shortcut=(New-Object -ComObject Shell.Application).Namespace((Split-Path $startup)).ParseName('NghiMatWindows.lnk').GetLink
 Assert-NghiMatState ($shortcut.Path -eq $installed -and $shortcut.Arguments -eq 'worker' -and $shortcut.WorkingDirectory -eq (Split-Path $installed)) 'login link target, argument and directory'
 $bytes=[IO.File]::ReadAllBytes($startup)
 Invoke-NghiMatCheck status
 $initialPid = (Get-Content (Join-Path $db 'ready') -Raw | ConvertFrom-Json).pid
 $env:NGHIMAT_STOP_FAILURE='1'
 Invoke-NghiMatCheck install 1
 $env:NGHIMAT_STOP_FAILURE=''
 Assert-NghiMatState ((Test-Path $startup) -and !(Test-Path (Join-Path $db 'stopped')) -and [Convert]::ToBase64String([IO.File]::ReadAllBytes($startup)) -eq [Convert]::ToBase64String($bytes)) 'failed stop preserved login link and marker'
 Assert-NghiMatState ((Get-Content (Join-Path $db 'ready') -Raw | ConvertFrom-Json).pid -eq $initialPid) 'failed stop preserved existing process'
 Start-Sleep -Seconds 3
 $statePath = Join-Path $db 'timer-state.json'
 $before = Get-Content $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
 Invoke-NghiMatCheck install
 $after = Get-Content $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
 Assert-NghiMatState ($before.timer.phase -eq 3 -and $after.timer.phase -eq 3 -and $after.timer.ms -gt 0 -and $after.timer.ms -lt $before.timer.ms -and $after.minutes -eq $before.minutes) 'actual upgrade restored remaining work and cycle'
 $env:NGHIMAT_ROLLBACK='1' 
 Invoke-NghiMatCheck install 1
 $env:NGHIMAT_ROLLBACK=''
 Invoke-NghiMatCheck status
 Invoke-NghiMatCheck diagnose
 Invoke-NghiMatCheck log
 Invoke-NghiMatCheck stop
 Assert-NghiMatState (!(Test-Path $startup)) 'stop removes startup'
 Invoke-NghiMatCheck status 1
 if(!$root.Contains($env:NGHIMAT_TEST_ID) -or !(Test-Path $installed)){throw 'missing sandbox'}
 [IO.File]::WriteAllBytes($startup,$bytes)
 [IO.File]::Delete((Join-Path $db 'stopped'))
 Start-Process -FilePath $startup -WindowStyle Hidden
 $ready=Join-Path $db 'ready'
 for($i=0;$i -lt 70 -and !(Test-Path $ready);$i++){Start-Sleep -Milliseconds 200}
 Assert-NghiMatState (Test-Path $ready) 'cold start via login shortcut'
 $startedId=(Get-Content $ready -Raw|ConvertFrom-Json).pid
 Invoke-NghiMatCheck status
 Start-Process -FilePath $startup -WindowStyle Hidden
 Start-Sleep -Seconds 2
 Assert-NghiMatState ($startedId -eq (Get-Content $ready -Raw|ConvertFrom-Json).pid -and @(Get-Process NghiMat |Where-Object {$_.Path -eq $installed}).Count -eq 2) 'login shortcut repeated, still one timer'
 Invoke-NghiMatCheck stop
 Invoke-NghiMatCheck start
 $ready=Join-Path $db 'ready'
 $oldId=(Get-Content $ready -Raw|ConvertFrom-Json).pid
 $child=Get-Process -Id $oldId
 if($child.Path -ne $installed -or $installed -notlike "*$env:NGHIMAT_TEST_ID*"){throw "Wrong sandbox"}
 $child.Kill()
 $child.WaitForExit()
 Start-Sleep -Seconds 34
 $newId=(Get-Content $ready -Raw|ConvertFrom-Json).pid
 Assert-NghiMatState ($oldId -ne $newId) 'worker restarted crashed sandbox UI'
 Invoke-NghiMatCheck status
 Invoke-NghiMatCheck test
 Invoke-NghiMatCheck loop-test
 Invoke-NghiMatCheck status
 Invoke-NghiMatCheck uninstall
 Assert-NghiMatState (!(Test-Path $startup) -and !(Test-Path $installed) -and (Test-Path (Join-Path $db 'history.json'))) 'uninstalled, history kept'
 Invoke-NghiMatCheck status 1
}finally{
 if(Test-Path $installed){Invoke-NghiMatCheck stop}
 $env:NGHIMAT_TEST_ID=''
 $env:NGHIMAT_STOP_FAILURE=''
 $env:NGHIMAT_ROLLBACK=''
}




