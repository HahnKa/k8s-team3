IP=$1
f=$(ls /etc/netplan/*.yaml | head -1)
sudo tee $f >/dev/null <<Y
network:
  version: 2
  ethernets:
    nic0:
      match:
        name: "en*"
      dhcp4: false
      addresses: [$IP/24]
      routes:
        - to: default
          via: 192.168.0.1
      nameservers:
        addresses: [203.248.252.2, 164.124.101.2]
Y
sudo chmod 600 $f
sudo netplan generate && (sudo nohup sh -c 'sleep 1; netplan apply' >/dev/null 2>&1 &) ; echo SET $f
