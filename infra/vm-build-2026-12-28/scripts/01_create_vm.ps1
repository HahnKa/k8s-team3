param([string]$Pc)
$ErrorActionPreference='Continue'
$vb='C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
$base='D:\team3'
$nic='Realtek PCIe GbE Family Controller'
# 메모리는 최종 구성 값 (worker3, worker4는 4096으로 만든 뒤 6144로 늘렸음)
if($Pc -eq '1'){ $vms=@(
 @{n='master1';mem=4096;disk=40960}, @{n='master3';mem=4096;disk=40960},
 @{n='worker1';mem=6144;disk=51200}, @{n='worker2';mem=6144;disk=51200}) }
else { $vms=@(
 @{n='lb';mem=2048;disk=51200}, @{n='master2';mem=4096;disk=40960},
 @{n='worker3';mem=6144;disk=51200}, @{n='worker4';mem=6144;disk=51200}) }
$existing = & $vb list vms
foreach($v in $vms){
  $n=$v.n
  if($existing -match "^`"$n`" "){ "SKIP $n exists"; continue }
  & $vb createvm --name $n --ostype Ubuntu24_LTS_64 --register --basefolder $base
  & $vb modifyvm $n --cpus 2 --memory $v.mem --vram 16 --ioapic on --rtcuseutc on --audio-driver none --graphicscontroller vmsvga --nic1 bridged --bridgeadapter1 $nic --boot1 disk --boot2 dvd --boot3 none --boot4 none
  & $vb createmedium disk --filename "$base\$n\$n.vdi" --size $v.disk --format VDI
  & $vb storagectl $n --name SATA --add sata --controller IntelAhci --portcount 2
  & $vb storageattach $n --storagectl SATA --port 0 --device 0 --type hdd --medium "$base\$n\$n.vdi"
  & $vb storagectl $n --name IDE --add ide
}
"--- result"; & $vb list vms
foreach($v in $vms){ & $vb showvminfo $v.n --machinereadable | Select-String '^(name|memory|cpus|macaddress1|bridgeadapter1|hardwareuuid)=' }
