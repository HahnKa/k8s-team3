set -e
echo 'network: {config: disabled}' | sudo tee /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg >/dev/null
sudo systemctl disable --now ufw >/dev/null 2>&1 || true
sudo swapoff -a; sudo sed -i '/\sswap\s/ s/^/#/' /etc/fstab
sudo sysctl --system >/dev/null
sudo timedatectl set-timezone Asia/Seoul; sudo timedatectl set-ntp true
export DEBIAN_FRONTEND=noninteractive
sudo -E apt-get update -qq
sudo -E apt-get -y -qq -o Dpkg::Options::=--force-confold upgrade >/dev/null
sudo -E apt-get -y -qq install openssh-server nfs-common >/dev/null
echo POST_OK $(hostname)
