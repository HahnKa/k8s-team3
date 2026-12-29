param([string]$Pc,[string]$Only='')
$vb='C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
$base='D:\team3'; $iso='D:\team3\ubuntu-24.04.5-live-server-amd64.iso'
$key='ssh-ed25519 (개인 PC 공개 키, 생략)'
if($Pc -eq 'dhcp'){ $vms=[ordered]@{master3='';worker5=''} }
elseif($Pc -eq '1'){ $vms=[ordered]@{master1='233';master3='235';worker1='236';worker2='237'} }
else { $vms=[ordered]@{lb='232';master2='234';worker3='238';worker4='231'} }
New-Item -ItemType Directory -Force "$base\_unattended" | Out-Null
foreach($n in $vms.Keys){
  if($Only -and $n -ne $Only){ continue }
  $ip="192.168.0.$($vms[$n])"
  if($vms[$n]){ $netblock="        dhcp4: false`n        addresses: [$ip/24]`n        routes:`n          - to: default`n            via: 192.168.0.1`n        nameservers:`n          addresses: [203.248.252.2, 164.124.101.2]" } else { $netblock="        dhcp4: true" }
  $ud=@"
#cloud-config
autoinstall:
  version: 1
  apt:
    fallback: offline-install
  locale: en_US.UTF-8
  keyboard:
    layout: us
  timezone: Asia/Seoul
  shutdown: reboot
  network:
    version: 2
    ethernets:
      nic0:
        match:
          name: "en*"
$netblock
  storage:
    layout:
      name: lvm
      sizing-policy: all
    swap:
      size: 0
  ssh:
    install-server: true
    allow-pw: true
    authorized-keys:
      - "$key"
  packages:
    - nfs-common
  identity:
    hostname: '$n'
    username: 'kevin'
    realname: 'kevin'
    password: '@@VBOX_INSERT_USER_PASSWORD_SHACRYPT512@@'
  late-commands:
    - echo 'kevin ALL=(ALL) NOPASSWD:ALL' > /target/etc/sudoers.d/90-kevin
    - chmod 440 /target/etc/sudoers.d/90-kevin
    - echo 'net.ipv4.ip_forward=1' > /target/etc/sysctl.d/99-k8s.conf
    - sed -i '/\sswap\s/ s/^/#/' /target/etc/fstab
    - curtin in-target --target=/target -- systemctl disable ufw
"@
  $tpl="$base\_unattended\$n-user-data"; $post="$base\_unattended\$n-post.sh"
  [IO.File]::WriteAllText($tpl, ($ud -replace "`r`n","`n"))
  [IO.File]::WriteAllText($post, "#!/bin/bash`nexit 0`n")
  "=== $n $ip"
  & $vb unattended install $n --iso=$iso --user=kevin --user-password-file=C:\Users\hi\vmpw.txt --full-user-name=kevin --hostname="$n.team3.local" --locale=en_US --time-zone=Asia/Seoul --script-template=$tpl --post-install-template=$post --start-vm=headless
}
& $vb list runningvms
