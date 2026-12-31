# 3팀 Kubernetes VM 구성

2026-12-28 작성 · 발표: 12/31 15:00 (internal etcd)

클러스터 1개: **control plane 3 + worker 5 + lb 1 = VM 9대**. Harbor는 기존 VM(192.168.0.239)을 그대로 쓰고 클러스터에 넣지 않습니다.

## 1. 공통 값

| 항목 | 값 |
|---|---|
| 게이트웨이 | 192.168.0.1 |
| DNS | 8.8.8.8 |
| SSH 계정 (9대 모두 같음) | kevin |

## 2. IP 배치

| IP | 이름 | 용도 |
|---|---|---|
| 192.168.0.230 | (VM 아님) | MetalLB 서비스 IP |
| 192.168.0.231 | worker4 | worker |
| 192.168.0.232 | lb | HAProxy, Kubespray 실행, NFS |
| 192.168.0.233 | master1 | control plane + etcd |
| 192.168.0.234 | master2 | control plane + etcd |
| 192.168.0.235 | master3 | control plane + etcd |
| 192.168.0.236 | worker1 | worker |
| 192.168.0.237 | worker2 | worker |
| 192.168.0.238 | worker3 | worker |
| 192.168.0.239 | harbor | 기존 VM (새로 만들지 않음) |
| 192.168.0.30 | worker5 | worker |

## 3. VM 사양

모두 Ubuntu 24.04, 네트워크 어댑터는 브리지 1개(강의실 LAN에 직접 연결)입니다.

### PC1 (VM 5대)

| VM | IP | vCPU | RAM | 디스크 |
|---|---|---|---|---|
| master1 | .233 | 2 | 4GB | 40GB |
| master3 | .235 | 2 | 4GB | 40GB |
| worker1 | .236 | 2 | 6GB | 50GB |
| worker2 | .237 | 2 | 6GB | 50GB |
| worker5 | .30 | 2 | 6GB | 50GB |
| **합계** | | 10 | **26GB** | 230GB |

### PC2 (새 VM 4대 + 기존 Harbor VM)

| VM | IP | vCPU | RAM | 디스크 |
|---|---|---|---|---|
| lb | .232 | 2 | 2GB | 50GB |
| master2 | .234 | 2 | 4GB | 40GB |
| worker3 | .238 | 2 | 6GB | 50GB |
| worker4 | .231 | 2 | 6GB | 50GB |
| harbor (기존) | .239 | 4 | 8GB | 100GB |
| **합계 (Harbor 포함)** | | 12 | **26GB** | 290GB |

- Harbor 사양은 12/28에 VM 안에서 확인한 값입니다(사용 중 RAM 3.7GB, swap 1.8GB). RAM은 줄이지 마세요.
- Harbor 디스크는 12/31에 다시 확인해 64GB에서 100GB로 고쳤습니다. VirtualBox 디스크 전체가 100GB이고, 64GB는 그 안의 루트(/) 크기였습니다(나머지는 swap 7.5GB, /DATA 11.2GB, /BACKUP 16.2GB).
- 두 PC 모두 RAM 32GB라서 worker는 6GB입니다. PC마다 Windows 몫으로 6GB 정도 남습니다. 실제로 VM을 모두 켠 상태에서 Windows가 보여 주는 남은 메모리는 PC마다 1.1GB 안팎이었습니다(12/31 측정).

## 4. 템플릿 VM 만들기 (1번만)

vCPU 2, RAM 4GB, 디스크 40GB, 브리지 어댑터로 Ubuntu Server 24.04를 설치합니다. 설치 중 **OpenSSH server**를 체크하고 계정 이름은 `kevin`으로 합니다. 설치 후 템플릿에서 아래를 실행합니다.

```bash
sudo apt update && sudo apt -y upgrade
sudo apt -y install openssh-server nfs-common

# swap 끄기
sudo swapoff -a
sudo sed -i '/\sswap\s/ s/^/#/' /etc/fstab

# 방화벽 끄기
sudo systemctl disable --now ufw

# IPv4 포워딩
echo 'net.ipv4.ip_forward=1' | sudo tee /etc/sysctl.d/99-k8s.conf
sudo sysctl --system

# 시간대와 NTP
sudo timedatectl set-timezone Asia/Seoul
sudo timedatectl set-ntp true

# 비밀번호 없는 sudo (Ansible용)
echo "$USER ALL=(ALL) NOPASSWD:ALL" | sudo tee /etc/sudoers.d/90-$USER

# cloud-init이 고정 IP 설정을 덮어쓰지 않게 하기
echo 'network: {config: disabled}' | sudo tee /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg

sudo poweroff
```

## 5. 복제하고 VM마다 바꾸기

템플릿을 **전체 복제(full clone)** 로 9번 복제합니다. 복제할 때 **MAC 주소를 새로 생성**하고, vCPU, RAM, 디스크를 3절 표대로 바꿉니다(lb와 worker는 디스크를 50GB로 늘림).

VM을 **한 대씩** 켜서 콘솔에서 아래를 실행합니다.

### 5-1. 호스트 이름과 ID

```bash
sudo hostnamectl set-hostname master1      # VM 이름에 맞게
sudo sed -i 's/^127\.0\.1\.1.*/127.0.1.1 master1/' /etc/hosts

sudo rm -f /etc/machine-id /var/lib/dbus/machine-id
sudo systemd-machine-id-setup

sudo rm -f /etc/ssh/ssh_host_*
sudo dpkg-reconfigure openssh-server
```

### 5-2. 고정 IP

`ip -br link`로 인터페이스 이름을 확인하고, `ls /etc/netplan/`에 있는 파일 내용을 아래로 바꿉니다. `ens33`과 IP를 VM에 맞게 고치세요.

```yaml
network:
  version: 2
  ethernets:
    ens33:
      dhcp4: false
      addresses: [192.168.0.233/24]
      routes:
        - to: default
          via: 192.168.0.1
      nameservers:
        addresses: [8.8.8.8]
```

```bash
sudo netplan apply
```

### 5-3. 디스크 늘리기

Ubuntu 설치 기본값(LVM)은 디스크를 다 쓰지 않을 수 있어서 **9대 모두** 확인합니다. `lsblk`로 LVM 파티션 번호를 확인하세요. 아래는 `/dev/sda3`인 경우입니다.

```bash
sudo growpart /dev/sda 3          # 디스크를 늘린 VM. "NOCHANGE"면 그대로 진행
sudo pvresize /dev/sda3
sudo lvextend -l +100%FREE -r /dev/ubuntu-vg/ubuntu-lv
df -h /
```

### 5-4. 겹치는 값이 없는지 확인

```bash
hostname; cat /etc/machine-id; sudo cat /sys/class/dmi/id/product_uuid; ip -br link
```

MAC 주소, product_uuid, machine-id, 호스트 이름이 9대 모두 달라야 합니다. product_uuid가 같으면 가상화 프로그램에서 VM의 UUID를 새로 생성하세요. 확인이 끝나면 `sudo reboot` 합니다.

## 6. lb 설정

### 6-1. SSH 키 등록

```bash
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
for ip in 192.168.0.{233,234,235,236,237,238,231} 192.168.0.30; do
  ssh-copy-id kevin@$ip
done
```

### 6-2. HAProxy

```bash
sudo apt -y install haproxy
sudo tee /etc/haproxy/haproxy.cfg >/dev/null <<'CFG'
global
    log /dev/log local0
defaults
    mode tcp
    log global
    timeout connect 5s
    timeout client 3h
    timeout server 3h

listen k8s-api
    bind *:6443
    balance roundrobin
    option tcp-check
    server master1 192.168.0.233:6443 check
    server master2 192.168.0.234:6443 check
    server master3 192.168.0.235:6443 check
CFG
sudo systemctl restart haproxy
```

클러스터를 설치하기 전에는 master 3대가 DOWN으로 보이는 것이 정상입니다.

### 6-3. NFS (NFS 저장소를 쓸 경우만)

DB 데이터는 NFS보다 worker의 로컬 디스크에 저장하는 것을 권장합니다.

```bash
sudo apt -y install nfs-kernel-server
sudo mkdir -p /srv/nfs && sudo chown nobody:nogroup /srv/nfs
echo '/srv/nfs 192.168.0.0/24(rw,sync,no_subtree_check)' | sudo tee -a /etc/exports
sudo exportfs -ra
```

## 7. Harbor 인증서 (Harbor 이미지를 쓸 경우)

lb에서 실행합니다. 12/21에 확인한 인증서는 SAN에 192.168.0.239가 있습니다.

```bash
scp kevin@192.168.0.239:/DATA/cert/server.crt ~/harbor.crt
for ip in 192.168.0.{233,234,235,236,237,238,231} 192.168.0.30; do
  scp ~/harbor.crt kevin@$ip:/tmp/
  ssh kevin@$ip 'sudo cp /tmp/harbor.crt /usr/local/share/ca-certificates/ && sudo update-ca-certificates'
done
```

클러스터 설치 후에 인증서를 넣었다면 각 노드에서 `sudo systemctl restart containerd`도 실행합니다.

## 8. Kubespray 실행 (lb에서)

### 8-1. `api.team3` 이름 등록

설정이 API 서버 주소로 `api.team3`를 쓰는데, Kubespray v2.32.0은 이 이름을 `/etc/hosts`에 넣어 주지 않습니다. 6-1의 SSH 키를 등록한 뒤 lb에서 실행합니다.

```bash
echo '192.168.0.232 api.team3' | sudo tee -a /etc/hosts
for ip in 192.168.0.{233,234,235,236,237,238,231} 192.168.0.30; do
  ssh kevin@$ip "echo '192.168.0.232 api.team3' | sudo tee -a /etc/hosts"
done
```

이 방식은 아직 배포로 검증하지 않았습니다. 리허설에서 확인합니다([오류 기록](../docs/troubleshooting.md)).

### 8-2. 설치

노드가 인터넷에 접속할 수 있어야 합니다. 이 저장소는 공개 저장소라 lb에서 토큰 없이 `git clone`할 수 있습니다.

```bash
sudo apt -y install git python3-venv
cd ~
git clone https://github.com/HahnKa/k8s-team3.git
git clone --depth 1 --branch v2.32.0 https://github.com/kubernetes-sigs/kubespray.git
python3 -m venv ~/kubespray-venv
source ~/kubespray-venv/bin/activate
cd ~/kubespray
pip install -r requirements.txt

cp -r inventory/sample inventory/team3-5w
cp -r ~/k8s-team3/kubespray/team3-5w/. inventory/team3-5w/

ansible -i inventory/team3-5w/inventory.ini all -m ping -b    # 8대 모두 SUCCESS
ansible-playbook -i inventory/team3-5w/inventory.ini -b cluster.yml
```

설치 확인:

```bash
cd ~/kubespray/inventory/team3-5w/artifacts
./kubectl --kubeconfig admin.conf get nodes -o wide    # 8대 모두 Ready
```

## 9. 발표 전 체크

- [ ] 8절을 실행하기 **직전에** 9대 모두 스냅샷 찍기 (리허설 후 되돌려서 발표 때 다시 배포)
- [ ] 리허설에서 설치 시간 재기
- [ ] 스냅샷으로 되돌린 뒤 시간이 맞는지 `timedatectl`로 확인
