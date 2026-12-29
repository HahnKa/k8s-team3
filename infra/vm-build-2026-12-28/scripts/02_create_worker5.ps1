$vb='C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'; $base='D:\team3'; $n='worker5'
"free GB: " + (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB
& $vb createvm --name $n --ostype Ubuntu24_LTS_64 --register --basefolder $base
& $vb modifyvm $n --cpus 2 --memory 6144 --vram 16 --ioapic on --rtcuseutc on --audio-driver none --graphicscontroller vmsvga --nic1 bridged --bridgeadapter1 'Realtek PCIe GbE Family Controller' --boot1 disk --boot2 dvd --boot3 none --boot4 none
& $vb createmedium disk --filename "$base\$n\$n.vdi" --size 51200 --format VDI
& $vb storagectl $n --name SATA --add sata --controller IntelAhci --portcount 2
& $vb storageattach $n --storagectl SATA --port 0 --device 0 --type hdd --medium "$base\$n\$n.vdi"
& $vb storagectl $n --name IDE --add ide
