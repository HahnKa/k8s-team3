param([string]$L)
$vb='C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
# stop only my earlier snap.ps1 runner (current live snapshot keeps going inside VirtualBox)
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | ? { $_.CommandLine -match 'snap\.ps1' } | % { Stop-Process -Id $_.ProcessId -Force }
$Vms=$L -split ','
foreach($n in $Vms){ & $vb controlvm $n acpipowerbutton 2>&1 | Out-Null }
foreach($n in $Vms){
  for($i=0;$i -lt 60;$i++){ if((& $vb showvminfo $n --machinereadable | Select-String '^VMState="poweroff"')){break}; Start-Sleep 2 }
  & $vb snapshot $n take 'base-before-kubespray' --description 'Ubuntu 24.04.5 base, static IP, NTP, base packages (2026-12-28)' 2>&1 | Select-String 'rror|taken'
  & $vb startvm $n --type headless 2>&1 | Select-String 'rror|success'
}
