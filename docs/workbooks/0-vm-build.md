# 쿠버 3팀 VM 9대 구축 명령 기록 (2026-12-28)

순서대로 실제로 실행한 명령과 결과를 적었습니다. 계획 문서는 [team3-vm-setup.md](../../infra/team3-vm-setup.md)입니다.
비밀번호는 모두 `(보안상 생략)`으로 표기했습니다.

- 작업 위치: 개인 PC(DESKTOP-TUJF79T)에서 SSH로 프로젝트 PC에 접속해 VBoxManage 실행
- PC1 = hi@192.168.0.164 (DESKTOP-RLKQJBD), PC2 = hi@192.168.0.165 (DESKTOP-UA17BGK)
- 두 PC 모두 Windows 10, RAM 32GB, VirtualBox 7.2.22
- 실행한 스크립트 원본: [scripts/](../../infra/vm-build-2026-12-28/scripts/) 폴더
- 결과 원문: [outputs/](../../infra/vm-build-2026-12-28/outputs/) 폴더 (화면 캡처 그림은 올리지 않음. 같은 번호의 txt가 그 내용)
- 스크립트와 출력에 있던 SSH 공개 키는 `(개인 PC 공개 키, 생략)`으로 바꿨습니다.

## 최종 구성

| VM | PC | IP | vCPU | RAM | 디스크 |
|---|---|---|---|---|---|
| lb | PC2 | 192.168.0.232 | 2 | 2GB | 50GB |
| master1 | PC1 | 192.168.0.233 | 2 | 4GB | 40GB |
| master2 | PC2 | 192.168.0.234 | 2 | 4GB | 40GB |
| master3 | PC1 | 192.168.0.235 | 2 | 4GB | 40GB |
| worker1 | PC1 | 192.168.0.236 | 2 | 6GB | 50GB |
| worker2 | PC1 | 192.168.0.237 | 2 | 6GB | 50GB |
| worker3 | PC2 | 192.168.0.238 | 2 | 6GB | 50GB |
| worker4 | PC2 | 192.168.0.231 | 2 | 6GB | 50GB |
| worker5 | PC1 | 192.168.0.30 | 2 | 6GB | 50GB |

공통: Ubuntu 24.04.5 Server, 브리지 어댑터 1개(Realtek PCIe GbE Family Controller), 계정 kevin,
게이트웨이 192.168.0.1, DNS 203.248.252.2 / 164.124.101.2, 서브넷 /24.
기존 harbor VM(PC2, 192.168.0.239)은 건드리지 않음.

---

## 1. 프로젝트 PC에 키로 접속하게 만들기

PC1, PC2의 관리자 PowerShell에서 각각 실행(사용자가 직접 실행).

```powershell
$k='ssh-ed25519 AAAA...(개인 PC 공개 키)'
$f='C:\ProgramData\ssh\administrators_authorized_keys'
Add-Content $f $k -Encoding ascii
icacls $f /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F'
New-Item -ItemType Directory -Force "$HOME\.ssh" | Out-Null
Add-Content "$HOME\.ssh\authorized_keys" $k -Encoding ascii
```

VM 계정 비밀번호 파일(설치 때만 쓰고 끝난 뒤 삭제함).

```powershell
Set-Content C:\Users\hi\vmpw.txt '(보안상 생략)' -NoNewline -Encoding ascii
```

접속 확인(개인 PC).

```bash
ssh hi@192.168.0.164 hostname     # DESKTOP-RLKQJBD
ssh hi@192.168.0.165 hostname     # DESKTOP-UA17BGK
```

## 2. 환경 조사

```powershell
VBoxManage --version                 # 7.2.22r175245
VBoxManage list vms                  # PC1: 없음, PC2: harbor
VBoxManage list bridgedifs           # Realtek PCIe GbE Family Controller
VBoxManage list ostypes | findstr Ubuntu24    # Ubuntu24_LTS_64
```

- 두 PC에 Ubuntu 24.04 Server ISO가 없고 26.04 데스크톱 ISO만 있어서 새로 내려받음.
- 대상 IP가 비었는지 확인: `ping`, `arp -a`, `nmap -sn 192.168.0.0/24`
  - .235는 다른 PC의 VirtualBox VM(MAC 08:00:27:64:0D:97)이 쓰고 있었고, 나중에 꺼진 뒤 사용.

결과 원문(outputs/): `01_PC1_virtualbox_목록.txt`, `01_PC2_virtualbox_목록.txt`

## 3. VM 틀 만들기 (`scripts/01_create_vm.ps1`, `02_create_worker5.ps1`)

VM 한 대당 실행한 명령(예: master1).

```powershell
VBoxManage createvm --name master1 --ostype Ubuntu24_LTS_64 --register --basefolder D:\team3
VBoxManage modifyvm master1 --cpus 2 --memory 4096 --vram 16 --ioapic on --rtcuseutc on `
  --audio-driver none --graphicscontroller vmsvga `
  --nic1 bridged --bridgeadapter1 "Realtek PCIe GbE Family Controller" `
  --boot1 disk --boot2 dvd --boot3 none --boot4 none
VBoxManage createmedium disk --filename D:\team3\master1\master1.vdi --size 40960 --format VDI
VBoxManage storagectl master1 --name SATA --add sata --controller IntelAhci --portcount 2
VBoxManage storageattach master1 --storagectl SATA --port 0 --device 0 --type hdd --medium D:\team3\master1\master1.vdi
VBoxManage storagectl master1 --name IDE --add ide
```

- 메모리: master 4096, worker 6144, lb 2048 / 디스크: master 40960, worker·lb 51200 (MB)
- 팀장 문서 수정본에 맞춰 PC2의 worker3·worker4는 4GB에서 6GB로 변경:
  `VBoxManage modifyvm worker3 --memory 6144`
- 새로 만든 VM은 MAC과 하드웨어 UUID가 자동으로 서로 다르게 생성됨(복제가 아니라 각각 새로 생성).

결과 원문(outputs/): `02_PC1_VM_사양.txt`, `02_PC2_VM_사양.txt`, `04_PC1_디스크_폴더.txt`, `04_PC2_디스크_폴더.txt`

## 4. Ubuntu 24.04.5 Server ISO 내려받기와 검증

```powershell
curl.exe -sSL -C - -o D:\team3\ubuntu-24.04.5-live-server-amd64.iso https://releases.ubuntu.com/24.04/ubuntu-24.04.5-live-server-amd64.iso
certutil -hashfile D:\team3\ubuntu-24.04.5-live-server-amd64.iso SHA256
```

- 크기 4,080,486,400 바이트
- SHA256 `97f3d7ffb032c3eb3b23d2c8be9cc76e60c2c1f2c0146ba5ba9fe01cafae0fd8` (공식 SHA256SUMS와 일치)

결과 원문(outputs/): `03_PC1_ISO_검증.txt`, `03_PC2_ISO_검증.txt`

## 5. 무인 설치 (`scripts/03_unattended_install.ps1`)

VM마다 autoinstall 설정 파일(user-data)을 만들고 VirtualBox 무인 설치로 실행.

```powershell
VBoxManage unattended install master1 `
  --iso=D:\team3\ubuntu-24.04.5-live-server-amd64.iso `
  --user=kevin --user-password-file=C:\Users\hi\vmpw.txt --full-user-name=kevin `
  --hostname=master1.team3.local --locale=en_US --time-zone=Asia/Seoul `
  --script-template=D:\team3\_unattended\master1-user-data `
  --post-install-template=D:\team3\_unattended\master1-post.sh `
  --start-vm=headless
```

user-data의 핵심(전체는 [outputs/05_autoinstall_user-data_master1.txt](../../infra/vm-build-2026-12-28/outputs/05_autoinstall_user-data_master1.txt)).

```yaml
autoinstall:
  version: 1
  timezone: Asia/Seoul
  network:
    version: 2
    ethernets:
      nic0:
        match: { name: "en*" }
        dhcp4: false
        addresses: [192.168.0.233/24]
        routes: [{ to: default, via: 192.168.0.1 }]
        nameservers: { addresses: [203.248.252.2, 164.124.101.2] }
  storage:
    layout: { name: lvm, sizing-policy: all }   # 디스크를 LVM 끝까지 사용
    swap: { size: 0 }
  ssh: { install-server: true, allow-pw: true }
  packages: [nfs-common]
  identity: { hostname: master1, username: kevin, password: (VirtualBox가 해시로 채움) }
  late-commands:
    - echo 'kevin ALL=(ALL) NOPASSWD:ALL' > /target/etc/sudoers.d/90-kevin
    - chmod 440 /target/etc/sudoers.d/90-kevin
    - echo 'net.ipv4.ip_forward=1' > /target/etc/sysctl.d/99-k8s.conf
    - sed -i '/\sswap\s/ s/^/#/' /target/etc/fstab
    - curtin in-target --target=/target -- systemctl disable ufw
```

설치 진행 확인: `VBoxManage controlvm master1 screenshotpng <파일>`. 한 대당 약 7분.

### 겪은 문제와 해결 (워크북에 쓸 만한 내용)

- 증상: 첫 설치 뒤 VM이 부팅됐는데 고정 IP로 ping이 안 됨.
- 원인: late-commands에서 `/etc/cloud/cloud.cfg.d/99-disable-network-config.cfg`
  (`network: {config: disabled}`)를 미리 만들었더니, 첫 부팅 때 cloud-init이 설치 프로그램이 남긴
  네트워크 설정을 netplan으로 옮기지 않아서 네트워크 설정이 아예 없었음.
- 해결: late-commands에서 그 줄을 빼고, 디스크를 새로 만들어 다시 설치. 이 파일은 첫 부팅 뒤에 넣음(6절).

```powershell
VBoxManage controlvm master1 poweroff
VBoxManage storageattach master1 --storagectl SATA --port 0 --device 0 --medium none
VBoxManage closemedium disk D:\team3\master1\master1.vdi --delete
VBoxManage createmedium disk --filename D:\team3\master1\master1.vdi --size 40960 --format VDI
VBoxManage storageattach master1 --storagectl SATA --port 0 --device 0 --type hdd --medium D:\team3\master1\master1.vdi
# 그 뒤 unattended install 다시 실행
```

- master3, worker5는 IP가 정해지기 전이라 처음에는 `dhcp4: true`로 설치하고 7절에서 고정 IP를 넣음.
- SSH 세션에서 `--start-vm=headless`로 켠 VM은 SSH 세션이 끊겨도 계속 켜져 있었음.

## 6. 설치 뒤 기본 설정 (`scripts/04_post_base_setup.sh`, VM 9대에서 실행)

```bash
echo 'network: {config: disabled}' | sudo tee /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
sudo systemctl disable --now ufw
sudo swapoff -a; sudo sed -i '/\sswap\s/ s/^/#/' /etc/fstab
sudo sysctl --system
sudo timedatectl set-timezone Asia/Seoul; sudo timedatectl set-ntp true
sudo apt-get update
sudo apt-get -y upgrade
sudo apt-get -y install openssh-server nfs-common
```

## 7. 고정 IP 넣기 (`scripts/05_set_static_ip.sh`, master3·worker5)

`/etc/netplan/50-cloud-init.yaml`을 아래로 바꾸고 적용.

```yaml
network:
  version: 2
  ethernets:
    nic0:
      match:
        name: "en*"
      dhcp4: false
      addresses: [192.168.0.235/24]
      routes:
        - to: default
          via: 192.168.0.1
      nameservers:
        addresses: [203.248.252.2, 164.124.101.2]
```

```bash
sudo chmod 600 /etc/netplan/50-cloud-init.yaml
sudo netplan generate && sudo netplan apply
```

- worker5: DHCP .11 에서 192.168.0.30 으로, master3: DHCP .10 에서 192.168.0.235 로 변경.
- 넣기 전에 대상 IP가 비었는지 `ping`, `nmap -sn -PR <IP>`로 확인.

결과 원문(outputs/): `13_netplan_고정IP.txt`, `06_VM_IP_확인.txt`

## 8. 확인

```bash
hostname; ip -br -4 addr show; ip route | grep default; resolvectl dns     # 06
timedatectl                                                                # 07
swapon --show; systemctl is-enabled ufw; sysctl net.ipv4.ip_forward
dpkg -s nfs-common | grep Status; sudo -n true; df -h /; sudo vgs          # 08
hostname; cat /etc/machine-id; sudo cat /sys/class/dmi/id/product_uuid; ip -br link   # 09 (문서 5-4)
lsb_release -ds; uname -r; nproc; free -h; lsblk                           # 10
```

결과: 9대 모두 Asia/Seoul, NTP 동기화됨, swap 없음, ufw disabled, ip_forward=1, nfs-common 설치,
NOPASSWD sudo, LVM 여유 0(디스크 끝까지 사용). 호스트 이름·MAC·machine-id·product_uuid 모두 다름.

결과 원문(outputs/): `06` ~ `10`

## 9. 스냅샷 (`scripts/06_snapshot_offline.ps1`)

이름: `base-before-kubespray` (9대 모두 꺼진 상태에서 찍음, 명령 기록 설정 포함)

```powershell
VBoxManage controlvm worker1 acpipowerbutton      # 또는 VM 안에서 sudo systemctl poweroff
VBoxManage snapshot worker1 take base-before-kubespray
VBoxManage snapshot worker1 list
VBoxManage startvm worker1 --type headless        # 다시 켤 때
```

### 겪은 문제 (워크북에 쓸 만한 내용)

- 처음에는 켠 채로(`--live`) 찍었는데, PC 메모리가 거의 다 찬 상태라 4GB VM 하나에 30분이 넘게 걸려도 끝나지 않았음.
  VM 안에서 정상 종료하니 진행 중이던 스냅샷이 취소됐고, 꺼진 상태에서는 한 대당 몇 초 만에 끝남.
- lb에는 처음 켠 채로 찍은 `base-live-1911`, worker3에는 지우지 못한 옛 스냅샷 `base-old-1922`가 하나씩 더 남아 있음
  (worker3은 디스크가 다른 작업에 잠겨 있어 삭제가 거부됨).

결과 원문(outputs/): `11_PC1_스냅샷.txt`, `11_PC2_스냅샷.txt`

## 10. 명령 기록 설정 (`scripts/07_command_logging.sh`)

- `/etc/profile.d/cmdlog.sh`: bash 기록에 시간 표시, 크기 무제한, 명령마다 바로 저장,
  명령마다 `logger -p local6.info -t cmdlog`로 syslog에 남김(사용자, 터미널, 작업 폴더, 종료 코드, 명령).
- `/etc/bash.bashrc`에서도 불러와 `sudo -i`, `sudo su`로 들어간 root 셸도 기록.
- `/etc/rsyslog.d/30-cmdlog.conf`: `local6.*  /var/log/commands.log`
- `/etc/logrotate.d/cmdlog`: 매주 회전, 12개 보관, 압축.

기록 보기.

```bash
sudo tail -f /var/log/commands.log      # 실시간
sudo grep 'user=root' /var/log/commands.log
history                                  # 내 셸 기록(시간 포함)
```

결과 원문(outputs/): `12_명령기록_설정.txt`

## 11. MobaXterm

- 두 PC 바탕 화면에 `team3.mxtsessions`(9대, kevin@IP, 비밀번호 저장 안 함)를 둠.
- MobaXterm 세션 목록에서 마우스 오른쪽 버튼, "Import sessions from file"로 가져옴.

## 12. 정리

```powershell
del C:\Users\hi\vmpw.txt     # 두 PC에서 비밀번호 파일 삭제
```

- PC를 다시 켜도 VM은 자동으로 켜지지 않습니다. `VBoxManage startvm <이름> --type headless`로 켭니다.
- Kubespray 전 상태로 되돌릴 때는 9절의 스냅샷 `base-before-kubespray`를 씁니다.

---

아래 13~16절은 구축 뒤에 보충한 내용입니다(2026-12-30). 명령 기록이 아니라, 이 VM 9대 위에 무엇이 올라갔는지 읽기 명령으로 조회한 값입니다.

## 13. 이 VM 위에 올라간 것 (설계도)

![3팀 인프라 · 제어 흐름도](../diagrams/team3-infra-control-flow.png)

원본: [docs/diagrams/team3-infra-control-flow.drawio](../diagrams/team3-infra-control-flow.drawio)

- lb(PC2)는 클러스터 노드가 아닙니다(kubelet, containerd 없음, 인벤토리에도 없음). HAProxy, Kubespray, kubectl, kubectl-ai가 있습니다.
- master 3대 중 2대(master1, master3)가 PC1에 있습니다. PC1이 꺼지면 etcd 과반(2대)이 깨집니다. PC2가 꺼지면 lb가 같이 꺼져 lb를 거치는 API 접속이 끊깁니다.
- HAProxy 설치와 설정, MetalLB 설정은 Kubespray 담당(예찬)이 했습니다. 명령과 설정은 [Kubespray 워크북](1-kubespray.md)에 있고 여기서는 다시 적지 않습니다.

## 14. 클러스터 실측 값 (12/30 14:58 ~ 15:10)

개인 PC에서 SSH로 읽기 명령만 써서 조회했습니다. 12/29 저녁 실측과 전부 같았습니다.

| 항목 | 값 | 확인한 곳 |
|---|---|---|
| 설치 도구 | Kubespray v2.32.0 (lb의 `~/kubespray`, inventory/team3-5w) | git describe |
| 쿠버네티스 | v1.36.4, 노드 8개 Ready (control plane 3 + worker 5) | kubectl get nodes |
| 컨테이너 런타임 | containerd 2.3.5 | get nodes -o wide |
| 클러스터 이름 | cluster-team3.local | kubeadm-config |
| API 주소 | api.team3:6443 (9대 모두 /etc/hosts에 192.168.0.232로 등록) | kubeadm-config, /etc/hosts |
| lb의 HAProxy | 2.8.30, `*:6443` mode tcp, roundrobin, master 3대로 전달. keepalived 없음(lb 1대) | haproxy.cfg, systemctl |
| kubelet 접속 | worker 5대는 `https://api.team3:6443`, master는 자기 IP:6443 | kubelet.conf의 server 줄 |
| etcd | master 3대에 systemd 서비스. 2379, 2380, 메트릭 2381 | systemctl, ss |
| control plane | kube-apiserver, controller-manager, scheduler가 static pod로 master 3대에 | manifests 폴더 |
| CNI | Calico v3.31.7, VXLAN Always, IPIP Never, blockSize 26 | ippools |
| Pod 대역 / Service 대역 | 10.233.64.0/18 / 10.233.0.0/18 | kubeadm-config |
| kube-proxy | ipvs, strictARP true | configmap |
| MetalLB | v0.13.9, Layer 2, 풀 primary = 192.168.0.230/32. controller 1개, speaker 8개 | get ipaddresspool, pods |
| DNS | coredns 2개 + nodelocaldns(DaemonSet 8) + dns-autoscaler | get pods |
| 스토리지 | StorageClass local-path(기본). PV 4개: prometheus 10Gi, loki 10Gi, tempo 5Gi, grafana 1Gi | get sc, pv |
| Ingress, NetworkPolicy, StatefulSet | 없음 | kubectl get |
| NFS 서버 | 없음 (9대 모두 nfs-server inactive, lb에 /etc/exports 없음). 계획 문서의 "lb에 NFS"는 쓰지 않음 | systemctl |
| Harbor 이미지 | Harbor(.239)에서 받은 이미지를 쓰는 Pod 없음 | 이미지 목록 |

밖에서 접속하는 주소입니다.

| 서비스 | namespace | 타입 | 주소 |
|---|---|---|---|
| nginx | app | LoadBalancer | http://192.168.0.230 (NodePort 30080) |
| prometheus | monitoring | NodePort | `<노드 IP>`:30003 |
| grafana | monitoring | NodePort | `<노드 IP>`:30004 |
| headlamp | headlamp | NodePort | `<노드 IP>`:30005 |

- namespace는 11개였습니다: app, default, headlamp, kube-node-lease, kube-public, kube-system, local-path-storage, logging, metallb-system, monitoring, tracing.
- Pod는 77개였고 전부 Running, Deployment의 Pod는 모두 worker에만 있었습니다.
- 12/30 16시쯤 팀에서 클러스터를 회수했습니다(lb 화면의 `cluster-delete.sh` "회수 끝" 확인). 다시 배포하면 Pod가 놓이는 노드와 ClusterIP가 달라지므로, 위 표에는 재배포해도 바뀌지 않는 값만 넣었습니다.

## 15. 계획 문서와 달라진 점

계획 문서 [team3-vm-setup.md](../../infra/team3-vm-setup.md)와 실제 구축이 다른 곳입니다.

| 항목 | 계획 문서 | 실제 |
|---|---|---|
| 만드는 방식 | 템플릿 VM을 만들어 full clone | VirtualBox 무인 설치로 9대를 각각 새로 설치(5절). 복제가 아니라서 machine-id 재생성은 필요 없었고, 값이 겹치지 않는지만 확인(8절) |
| DNS | 8.8.8.8 | 203.248.252.2, 164.124.101.2 |
| lb의 NFS | lb에 NFS | NFS 서버 없음. 저장소는 local-path |
| API 주소 | 192.168.0.232:6443 | 12/29 저녁 재배포부터 api.team3:6443 (가는 곳은 같은 lb) |

## 16. 미확인

- Harbor(192.168.0.239) 안쪽 상태. 접속하지 않았고 ping 응답만 확인했습니다.
- 12/30 회수 뒤 다시 배포한 클러스터의 Pod 배치와 ClusterIP.
- `/etc/etcd.env` 내용. root만 읽을 수 있어서 열지 않았습니다.
- 두 PC의 CPU 코어 수.

## 관련 문서

- [팀 워크북 모음](../workbooks.md)
- [Kubespray 배포와 회수](1-kubespray.md) (HAProxy, MetalLB 설정 포함)
- [Headlamp 워크북](3-headlamp.md), [kubectl-ai 워크북](4-kubectl-ai.md)
