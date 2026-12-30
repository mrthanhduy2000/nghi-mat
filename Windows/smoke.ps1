param([switch]$Staged)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$env:NGHIMAT_TEST_ID=[guid]::NewGuid().ToString('N')
$root=Join-Path ([IO.Path]::GetTempPath()) ("Ngh"+[char]0x1ec9+" m"+[char]0x1eaf+"t th"+[char]0x1eed+" "+$env:NGHIMAT_TEST_ID)
$db=Join-Path $root 'NghiMatWindows'
[IO.Directory]::CreateDirectory($db)|Out-Null
[IO.File]::WriteAllText((Join-Path $db 'durations.json'),'{"work":1,"far":3,"closed":3}')
[IO.File]::WriteAllText((Join-Path $db 'next-mode.txt'),'manual')
$exe=if($Staged){Join-Path $pwd 'Staging\NghiMat.exe'}else{Join-Path $pwd 'Release\NghiMat.exe'}
$log=Join-Path $pwd 'Results\Smoke.txt'
[IO.Directory]::CreateDirectory((Split-Path $log))|Out-Null
[IO.File]::WriteAllText($log,"W=1 F=3 C=3 manual"+[Environment]::NewLine)
function Measure-NghiMatMemory([string]$step){
 $ui.Refresh()
 if($ui.HasExited){throw "App exited at $step"}
 $sample = "$(Get-Date -Format HH:mm:ss.fff) $step PID=$($ui.Id) WorkingSet=$($ui.WorkingSet64) PrivateBytes=$($ui.PrivateMemorySize64)"
 [IO.File]::AppendAllText($log,$sample+[Environment]::NewLine)
}
function Invoke-NghiMatProbe($command){
 $p=Start-Process -FilePath $exe -ArgumentList $command -PassThru -WindowStyle Hidden
 if(!$p.WaitForExit(10000)){throw 'timeout'}
 $s=[IO.File]::ReadAllText((Join-Path $root 'result.txt'))
 [IO.File]::AppendAllText($log,"$(Get-Date -Format HH:mm:ss.fff) $command $s"+[Environment]::NewLine)
 if($p.ExitCode -ne 0){throw $s}
 return $s
}
try{
 $ui=Start-Process -FilePath $exe -WindowStyle Hidden -PassThru
 Start-Sleep -Seconds 3
 Invoke-NghiMatProbe status
 Start-Sleep -Seconds 4
 Measure-NghiMatMemory "work"
 Invoke-NghiMatProbe status
 Invoke-NghiMatProbe test
 Start-Sleep -Seconds 5
 $seen=$false
 for($i=0;$i -lt 20;$i++){
   Measure-NghiMatMemory "trial-$i"
   $status = Invoke-NghiMatProbe status
   # A trial restores the real timer and never creates a real manual wait file.
   $waitText = 'Ch' + [char]0x1EDD
   if($status.Contains($waitText)){$seen=$true;break}
   Start-Sleep -Milliseconds 650
 }
 Start-Sleep -Milliseconds 2400
 Measure-NghiMatMemory "after-trial"
 $diagnosis=Invoke-NghiMatProbe diagnose
 $diagnosis
 if($diagnosis -notmatch 'audio-ok'){throw 'no audio output'}
 if(!$seen){throw 'trial manual wait missing'}
 if(Test-Path (Join-Path $db 'manual-wait.json')){throw 'trial changed persistent manual wait'}
}finally{
 Invoke-NghiMatProbe stop
 $env:NGHIMAT_TEST_ID=''
}




