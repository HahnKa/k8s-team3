# 3팀 workbook: Kubespray 배포와 회수

담당: 예찬 · 이 문서를 위에서부터 차례대로 따라 하면 준비된 VM에 클러스터를 배포하고 지우는 데까지 갑니다.

## 0. 이 문서를 보는 법

명령 위에 **어디에서 치는지** 적었습니다.

| 표시 | 뜻 |
| --- | --- |
| `[윈도우]` | 윈도우 PC의 PowerShell |
| `[lb]` | lb VM(192.168.0.232)에 kevin으로 접속한 화면. `[윈도우]`라고 적은 곳 말고는 전부 여기입니다 |

"정상" 뒤에 적은 결과가 나오면 다음으로 넘어갑니다. **⚠ 확인 안 함**은 우리가 그 방법 그대로는 실행해 보지 않았다는 뜻입니다.

순서: 시작 조건(2) → lb 준비(3) → 설정 파일(4) → 배포(5) → 확인(6) → 회수(7). 배포는 약 14분 걸립니다.

## 1. 구성

| 항목 | 값 |
| --- | --- |
| VM | 9대 (lb 1, master 3, worker 5). 쿠버네티스 노드는 8대 |
| etcd | master 3대에 함께 설치 (internal, stacked) |
| 버전 | Kubespray v2.32.0, Kubernetes v1.36.4, containerd 2.3.5, Ubuntu 24.04 |
| 가상화 | VirtualBox 7.2.22 |
| Pod 네트워크 | Calico (VXLAN) |
| API 접속 주소 | `api.team3:6443` (lb의 HAProxy, 192.168.0.232) |
| master | 192.168.0.233, .234, .235 |
| worker | 192.168.0.236, .237, .238, .231, .30 |
| 서비스 외부 IP | 192.168.0.230 (MetalLB) |

쿠버네티스 쪽 버전은 팀 설정에 따로 고정하지 않고 Kubespray v2.32.0의 기본값을 씁니다. v2.32.0은 12/30 태그 목록 기준 최신입니다.

12/30에 클러스터에서 확인한 버전

| 구분 | 버전 |
| --- | --- |
| 클러스터 | etcd 3.6.14, CoreDNS v1.14.2, Calico v3.31.7, MetalLB v0.13.9, metrics-server v0.9.0, local-path-provisioner v0.0.37 |
| 관제 | Prometheus v3.17.0, Grafana 13.4.1, Loki 3.7.11, Tempo 3.1.2, Alloy v1.23.0, node-exporter v1.13.1, kube-state-metrics v2.21.0, Headlamp v0.47.0 |
| 앱 | api1~3 1.0, nginx 1.31.1-alpine |
| lb | HAProxy 2.8.30, kubectl-ai 0.0.31 |

배포와 회수는 스크립트 2개로 합니다.

| 스크립트 | 하는 일 |
| --- | --- |
| `cluster-deploy.sh` | 준비, 쿠버네티스 설치, 관제 도구와 앱 설치를 한 번에 실행 |
| `cluster-delete.sh` | 관제 도구와 앱을 지우고 쿠버네티스까지 삭제 |
| `kubespray/prepare.sh` | 설치 전 준비. `cluster-deploy.sh`가 맨 처음에 자동으로 실행 |

## 2. 시작하기 전에

VM 9대에 Ubuntu가 설치된 상태에서 시작합니다. VM을 만들고 설정한 명령은 [VM 구축 기록](../infra/vm-build-2026-12-28/README.md)에 있습니다.

- IP는 1장 표와 같고, lb는 192.168.0.232입니다.
- 모든 VM에 kevin 계정이 있고, 비밀번호 없이 sudo가 됩니다.
- swap과 ufw가 꺼져 있고, `net.ipv4.ip_forward=1`, 시간 동기화가 돼 있습니다.

## 3. lb 준비

여기부터는 모두 lb에서 합니다. 윈도우 PC에서 `ssh kevin@192.168.0.232`로 접속합니다.

### 3-1. lb에서 노드 8대로 SSH 키 넣기

Kubespray는 lb에서 노드에 비밀번호 없이 접속합니다.

`[lb]`

```bash
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
for ip in 192.168.0.{233,234,235,236,237,238,231} 192.168.0.30; do ssh-copy-id kevin@$ip; done
```

노드마다 `yes`와 kevin 비밀번호를 입력합니다.

```bash
for ip in 192.168.0.{233,234,235,236,237,238,231} 192.168.0.30; do ssh -o BatchMode=yes kevin@$ip hostname; done
```

정상: 비밀번호를 묻지 않고 노드 이름 8개가 나옵니다.

**⚠ 확인 안 함:** 키를 넣은 명령의 실행 기록은 남아 있지 않습니다. 3-3의 접속 확인(8대 SUCCESS)은 12/28에 확인했습니다. 개인 키(`~/.ssh/id_ed25519`)는 밖으로 복사하거나 저장소에 올리지 않습니다.

### 3-2. HAProxy

API 요청을 master 3대로 나눠 주는 프로그램입니다. 블록 전체를 한 번에 붙여 넣습니다.

`[lb]`

```bash
sudo apt-get update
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
systemctl is-active haproxy; ss -lnt | grep 6443
```

정상: `active`와 `:6443`의 `LISTEN` 줄. 클러스터를 설치하기 전이라 master 3대가 DOWN이라는 경고는 정상입니다.

### 3-3. Kubespray와 팀 저장소 받기

팀 저장소는 Private이라 clone할 때 아이디에는 GitHub 아이디, 비밀번호에는 GitHub 토큰(저장소 읽기 권한)을 넣습니다. 저장소 초대를 먼저 받아야 합니다. 토큰은 파일에 적지 않습니다.

`[lb]`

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

ansible -i inventory/team3-5w/inventory.ini all -m ping -b
```

정상: 8대 모두 `SUCCESS`. `UNREACHABLE`이면 3-1을 다시 확인합니다. SSH를 다시 접속했으면 `source ~/kubespray-venv/bin/activate`를 다시 칩니다.

### 3-4. 준비 스크립트 prepare.sh

`[lb]`

```bash
bash ~/k8s-team3/kubespray/prepare.sh
```

1. 노드 8대와 lb의 `/etc/hosts`에 `192.168.0.232 api.team3`를 등록합니다. 첫 배포는 이 이름이 없어서 실패했습니다(8-1).
2. Kubespray 설정 세 개를 맞춥니다: `apiserver_loadbalancer_domain_name`, `etcd_metrics_port`, `local_path_provisioner_enabled`.
3. lb에 node-exporter를 설치합니다. lb는 클러스터 밖에 있어서 따로 설치합니다.
4. 9대가 `api.team3`를 찾는지, HAProxy와 node-exporter가 떠 있는지 확인합니다.

`cluster-deploy.sh`가 자동으로 실행하므로 따로 치지 않아도 됩니다. 여러 번 실행해도 됩니다. 마지막에 "준비 끝"이 나오면 성공입니다.

실행 결과 (12/29 18:29, 마지막 부분)

```text
192.168.0.232   api.team3
active
준비 끝
```

12/29에는 이 상태에서 9대를 모두 끄고 `발표시작` 스냅샷을 찍었습니다.

12/30에 찍은 스냅샷은 아래 둘입니다. 발표 직전에 되돌릴 지점은 `발표최종-1230`입니다.

| 스냅샷 | 상태 |
| --- | --- |
| `배포완료-1230` | 클러스터, 관제 도구, 앱이 모두 배포된 상태 |
| `발표최종-1230` | 회수한 뒤 `prepare.sh`까지 실행한 상태 (클러스터 없음) |

`발표최종-1230`에서 `cluster-deploy.sh`를 처음부터 실행해 14분 22초에 성공했습니다(5-1).

## 4. 설정 파일

3-3에서 복사한 파일이라 그대로 두면 됩니다. IP가 다를 때만 `~/kubespray/inventory/team3-5w/` 아래에서 고칩니다. 아래는 주요 내용입니다.

### inventory.ini

```ini
[kube_control_plane]
master1 ansible_host=192.168.0.233 etcd_member_name=etcd1
master2 ansible_host=192.168.0.234 etcd_member_name=etcd2
master3 ansible_host=192.168.0.235 etcd_member_name=etcd3

[etcd:children]
kube_control_plane

[kube_node]
worker1 ansible_host=192.168.0.236
worker2 ansible_host=192.168.0.237
worker3 ansible_host=192.168.0.238
worker4 ansible_host=192.168.0.231
worker5 ansible_host=192.168.0.30

[all:vars]
ansible_user=kevin
```

### group_vars/all/zz-team3.yml

```yaml
# 외부 로드밸런서: lb VM(HAProxy)
# 8대와 lb의 /etc/hosts에 "192.168.0.232 api.team3"가 있어야 합니다(Kubespray가 넣지 않음)
apiserver_loadbalancer_domain_name: "api.team3"
loadbalancer_apiserver:
  address: "192.168.0.232"
  port: 6443
loadbalancer_apiserver_localhost: false
# Prometheus에서 etcd 상태 수집
etcd_metrics_port: 2381
```

### group_vars/k8s_cluster/zz-team3.yml

```yaml
# 클러스터 이름
cluster_name: cluster-team3.local
# 설치 후 admin.conf 를 inventory/team3-5w/artifacts/ 에 저장
kubeconfig_localhost: true
kubectl_localhost: true
metrics_server_enabled: true
helm_enabled: true
# MetalLB (L2). IP 1개: 192.168.0.230
kube_proxy_strict_arp: true
metallb_enabled: true
metallb_config:
  address_pools:
    primary:
      ip_range:
        - 192.168.0.230/32
      auto_assign: true
  layer2:
    - primary
# 노드 로컬 디스크 StorageClass
local_path_provisioner_enabled: true
```

## 5. 배포

### 5-1. 한 번에 배포 (cluster-deploy.sh)

10분 넘게 걸리므로, SSH가 끊겨도 계속 돌도록 tmux 안에서 실행합니다. tmux 화면이 열린 뒤 둘째 명령을 칩니다. 연결이 끊기면 `tmux attach -t deploy`로 돌아옵니다.

```bash
tmux new -s deploy
```

```bash
~/k8s-team3/cluster-deploy.sh
```

정상: 마지막 줄이 `배포 끝 (N분 M초)`. 중간에 실패하면 원인을 고친 뒤 `~/k8s-team3/cluster-deploy.sh --again`.

| 순서 | 하는 일 |
| --- | --- |
| 1/3 준비 | `prepare.sh` 실행 |
| 2/3 클러스터 설치 | Kubespray `cluster.yml` 실행, lb의 kubectl 접속 설정 교체 |
| 3/3 도구와 앱 | `observability/deploy.sh` 실행, 파드가 모두 뜰 때까지 대기 (최대 10분) |

- 이미 클러스터가 떠 있으면 덮어 설치하지 않고 멈춥니다.
- 중간에 실패하면 원인을 고친 뒤 `cluster-deploy.sh --again`으로 이어서 합니다.

12/30에 최신 `main`으로 `api.team3` 방식 배포가 처음부터 끝까지 성공했습니다. 클러스터 설치까지 12분 52초, 관제 도구와 앱까지 모두 14분 22초 걸렸습니다. 8대 모두 `failed=0`, `unreachable=0`이면 클러스터 설치가 성공한 것입니다.

실행 결과 (12/30, 중간 생략. 설치 시간은 `install.log`의 `0:12:51.845`를 반올림)

```text
master1  : ok=652  changed=126  unreachable=0  failed=0  skipped=776  rescued=0  ignored=4
master2  : ok=589  changed=109  unreachable=0  failed=0  skipped=781  rescued=0  ignored=1
master3  : ok=591  changed=110  unreachable=0  failed=0  skipped=779  rescued=0  ignored=1
worker1  : ok=466  changed=72   unreachable=0  failed=0  skipped=544  rescued=0  ignored=0
worker2  : ok=424  changed=68   unreachable=0  failed=0  skipped=471  rescued=0  ignored=0
worker3  : ok=424  changed=68   unreachable=0  failed=0  skipped=471  rescued=0  ignored=0
worker4  : ok=424  changed=68   unreachable=0  failed=0  skipped=471  rescued=0  ignored=0
worker5  : ok=424  changed=68   unreachable=0  failed=0  skipped=471  rescued=0  ignored=0
클러스터 설치까지 12분 52초
...
deployment.apps/tempo condition met
배포 끝 (14분 22초)
```

### 5-2. Kubespray만 직접 실행

12/28에는 스크립트 없이 아래 명령으로 배포했습니다.

```bash
cd ~/kubespray && source ~/kubespray-venv/bin/activate
time ansible-playbook -i inventory/team3-5w/inventory.ini -b cluster.yml --flush-cache 2>&1 | tee install.log
```

IP 방식으로 11분 28초에 성공했습니다(8대 모두 `failed=0`).

## 6. 확인

`cluster-deploy.sh`로 배포하면 kubectl 접속 설정까지 끝나 있습니다. 5-2처럼 직접 배포했을 때만 먼저 아래를 실행합니다.

```bash
mkdir -p ~/.kube
cp ~/kubespray/inventory/team3-5w/artifacts/admin.conf ~/.kube/config && chmod 600 ~/.kube/config
```

### 6-1. 노드와 파드

```bash
kubectl get nodes -o wide
kubectl get pods -A | grep -vE 'Running|Completed'     # 제목 줄만 나오면 정상
```

실행 결과 (12/30)

```text
NAME      STATUS   ROLES           AGE     VERSION   INTERNAL-IP     EXTERNAL-IP   OS-IMAGE             KERNEL-VERSION              CONTAINER-RUNTIME
master1   Ready    control-plane   7m52s   v1.36.4   192.168.0.233   <none>        Ubuntu 24.04.5 LTS   6.8.0-163-generic (amd64)   containerd://2.3.5
master2   Ready    control-plane   7m33s   v1.36.4   192.168.0.234   <none>        Ubuntu 24.04.5 LTS   6.8.0-163-generic (amd64)   containerd://2.3.5
master3   Ready    control-plane   7m23s   v1.36.4   192.168.0.235   <none>        Ubuntu 24.04.5 LTS   6.8.0-163-generic (amd64)   containerd://2.3.5
worker1   Ready    <none>          7m5s    v1.36.4   192.168.0.236   <none>        Ubuntu 24.04.5 LTS   6.8.0-163-generic (amd64)   containerd://2.3.5
worker2   Ready    <none>          7m5s    v1.36.4   192.168.0.237   <none>        Ubuntu 24.04.5 LTS   6.8.0-163-generic (amd64)   containerd://2.3.5
worker3   Ready    <none>          7m4s    v1.36.4   192.168.0.238   <none>        Ubuntu 24.04.5 LTS   6.8.0-163-generic (amd64)   containerd://2.3.5
worker4   Ready    <none>          7m5s    v1.36.4   192.168.0.231   <none>        Ubuntu 24.04.5 LTS   6.8.0-163-generic (amd64)   containerd://2.3.5
worker5   Ready    <none>          7m5s    v1.36.4   192.168.0.30    <none>        Ubuntu 24.04.5 LTS   6.8.0-163-generic (amd64)   containerd://2.3.5
```

lb는 쿠버네티스 노드가 아니라서 목록에 나오지 않습니다.

### 6-2. 저장소와 외부 IP

```bash
kubectl get storageclass
kubectl get ipaddresspool -n metallb-system
```

정상: `local-path (default)`와 `192.168.0.230/32`.

실행 결과 (12/28)

```text
NAME                   PROVISIONER             RECLAIMPOLICY   VOLUMEBINDINGMODE      ALLOWVOLUMEEXPANSION   AGE
local-path (default)   rancher.io/local-path   Delete          WaitForFirstConsumer   false                  27s

NAME      AUTO ASSIGN   AVOID BUGGY IPS   ADDRESSES
primary   true          false             ["192.168.0.230/32"]
```

### 6-3. api.team3 이름으로 접속

```bash
cd ~/kubespray && source ~/kubespray-venv/bin/activate
ansible -i inventory/team3-5w/inventory.ini worker1 -m command -a "curl -ks https://api.team3:6443/healthz"
```

실행 결과 (12/29)

```text
worker1 | CHANGED | rc=0 >>
ok
```

### 6-4. 브라우저에서 확인

같은 공유기에 있는 PC의 브라우저로 접속합니다.

| 주소 | 화면 |
| --- | --- |
| `http://192.168.0.230` | 테스트 앱 |
| `http://192.168.0.236:30004` | Grafana |
| `http://192.168.0.236:30003` | Prometheus |
| `http://192.168.0.236:30005` | Headlamp. 토큰은 `[lb]`에서 `kubectl -n headlamp create token headlamp-admin --duration=24h` |

토큰은 문서나 채팅에 붙여 넣지 않습니다. 화면에서 볼 내용은 [observability/workbook.md](../observability/workbook.md)에 있습니다.

### 6-5. 서비스를 직접 배포해 보기 (선택)

12/28에 Kubespray만 설치한 상태에서 nginx 3개를 띄워 확인했습니다.

```bash
kubectl create deployment web --image=nginx --replicas=3
kubectl expose deployment web --port=80 --type=LoadBalancer
kubectl rollout status deployment/web
kubectl get svc web
kubectl get pods -o wide
```

실행 결과 (12/28 21:21, pods는 뒤쪽 두 열 생략)

```text
deployment "web" successfully rolled out
NAME   TYPE           CLUSTER-IP      EXTERNAL-IP     PORT(S)        AGE
web    LoadBalancer   10.233.37.238   192.168.0.230   80:32489/TCP   8s
NAME                   READY   STATUS    RESTARTS   AGE   IP               NODE
web-7887448d46-hpp67   1/1     Running   0          8s    10.233.97.2      worker4
web-7887448d46-mxgrb   1/1     Running   0          8s    10.233.125.3     worker2
web-7887448d46-x56sx   1/1     Running   0          8s    10.233.105.130   worker1
```

MetalLB가 외부 IP 192.168.0.230을 주었고, Pod는 worker 3대에 나뉘어 떴습니다. 확인한 뒤 지웠습니다.

```bash
kubectl delete svc web && kubectl delete deployment web
```

외부 IP는 하나뿐입니다. `cluster-deploy.sh`로 배포하면 테스트 앱의 nginx가 이 IP를 쓰므로, web은 만들지 않고 `http://192.168.0.230`으로 바로 접속합니다.

## 7. 회수 (cluster-delete.sh)

tmux 안에서 실행하고, 확인 질문에 yes를 입력해야 시작합니다. 저장된 데이터까지 지워지므로 되돌리려면 스냅샷이 필요합니다.

```bash
~/k8s-team3/cluster-delete.sh
```

1. 노드 8대에 접속되는지 확인합니다. 한 대라도 안 되면 지우기 전에 멈춥니다.
2. 앱, Headlamp, 관제 도구를 지웁니다 (`observability/delete.sh`).
3. Kubespray `reset.yml`로 쿠버네티스를 지웁니다.
4. worker 디스크에 남은 데이터와 lb의 예전 접속 설정을 정리합니다.
5. 8대 모두 삭제됐는지 확인합니다.

실행 결과 (12/30 16:16, 마지막 부분)

```text
== 5. 확인
worker3 | CHANGED | rc=0 | (stdout) 삭제됨
worker4 | CHANGED | rc=0 | (stdout) 삭제됨
worker2 | CHANGED | rc=0 | (stdout) 삭제됨
worker5 | CHANGED | rc=0 | (stdout) 삭제됨
worker1 | CHANGED | rc=0 | (stdout) 삭제됨
master2 | CHANGED | rc=0 | (stdout) 삭제됨
master1 | CHANGED | rc=0 | (stdout) 삭제됨
master3 | CHANGED | rc=0 | (stdout) 삭제됨
회수 끝 (4분 51초)
```

4분 51초는 배포된 상태에서 관제 도구와 앱 삭제까지 한 번에 잰 시간입니다.

회수가 끝나면 클러스터가 없으므로 `kubectl get nodes`는 `localhost:8080 ... refused` 오류를 냅니다. 정상입니다.

회수해도 VM, lb의 HAProxy와 node-exporter, `api.team3` 이름은 남습니다.

VM까지 끄려면 `[윈도우]`에서 `.\VBoxManage.exe controlvm <VM이름> acpipowerbutton`을 씁니다. 스냅샷으로 되돌릴 때는 VM을 끈 뒤 `.\VBoxManage.exe snapshot <VM이름> restore <스냅샷이름>`을 9대 모두에 실행합니다(**⚠ 확인 안 함:** 되돌리기 명령의 실행 기록은 없습니다).

## 8. 오류와 해결

### 8-1. api.team3를 찾지 못해 첫 배포 실패 (12/28)

실행 결과 (12/28 20:22, 첫 배포, master만 표시)

```text
dial tcp: lookup api.team3 on 127.0.0.53:53: no such host

PLAY RECAP *********************************************************************
master1  : ok=527  changed=113  unreachable=0  failed=1  skipped=482  rescued=0  ignored=1
master2  : ok=515  changed=109  unreachable=0  failed=1  skipped=462  rescued=0  ignored=1
master3  : ok=515  changed=109  unreachable=0  failed=1  skipped=462  rescued=0  ignored=1

real    17m49.431s
```

| 항목 | 내용 |
| --- | --- |
| 증상 | 17분 49초 뒤 master1~3 실패 (join용 kubeadm 토큰 생성 단계) |
| 원인 | 노드의 `/etc/hosts`에 `api.team3`가 없었음. Kubespray v2.32.0은 이 이름을 넣어 주지 않음 |
| 12/28 해결 | `reset.yml`로 초기화하고, 이름 대신 IP(192.168.0.232:6443)로 다시 배포해 11분 28초에 성공 |
| 그 뒤 | `prepare.sh`가 설치 전에 8대와 lb에 이름을 등록하고 확인하도록 바꿈 (3-4). 12/29에 이름 방식으로 배포 성공 |

다시 IP 방식으로 배포해야 할 때는 이름 줄을 지우고 아래처럼 직접 실행합니다. `cluster-deploy.sh`는 항상 이름 방식으로 설치하므로 쓰지 않습니다.

```bash
cd ~/kubespray && source ~/kubespray-venv/bin/activate
sed -i '/^apiserver_loadbalancer_domain_name/d' inventory/team3-5w/group_vars/all/zz-team3.yml
ansible-playbook -i inventory/team3-5w/inventory.ini -b reset.yml     # 확인 질문에 yes
ansible-playbook -i inventory/team3-5w/inventory.ini -b cluster.yml --flush-cache 2>&1 | tee install.log
```

### 8-2. 배포 뒤에 빠진 설정 추가 (12/28)

etcd 상태 수집 포트(`etcd_metrics_port`)와 local-path 저장소(`local_path_provisioner_enabled`)를 배포한 뒤에 넣었습니다. etcd 설정은 `cluster.yml`을 다시 실행했고, local-path는 태그로 그 부분만 실행해 18.6초에 끝났습니다. 지금은 `prepare.sh`가 설치 전에 둘 다 넣습니다.

```bash
ansible-playbook -i inventory/team3-5w/inventory.ini -b cluster.yml
ansible-playbook -i inventory/team3-5w/inventory.ini -b cluster.yml --tags local-path-provisioner
```

### 8-3. lb에서 git pull이 막힘 (12/30)

| 항목 | 내용 |
| --- | --- |
| 증상 | PR 20을 받으려고 `git pull`을 했는데, lb에서 고친 파일이 있어 멈춤 (`observability/1-metrics/3-prometheus-config.yaml`, `4-prometheus.yaml`) |
| 확인 | 고친 내용을 `stash`로 치우고 `pull`한 뒤 비교해 보니 주석 한 줄 차이 |
| 해결 | `stash`를 버림 |

```bash
cd ~/k8s-team3
git stash
git pull
git stash show -p     # 버리기 전에 내 수정 내용 확인
git diff stash@{0} -- observability/1-metrics/     # 받은 것과 비교
git stash drop        # 필요 없는 수정일 때만
```

## 9. 걸린 시간

| 날짜 | 작업 | 시간 | 결과 |
| --- | --- | --- | --- |
| 12/28 | 1차 배포 | 17분 49초 | 실패 (`api.team3`를 찾지 못함) |
| 12/28 | `reset.yml` | 2분 28초 | 8대 `failed=0` |
| 12/28 | 2차 배포 (IP 방식) | 11분 28초 | 8대 `failed=0` |
| 12/28 | etcd 포트 적용 | 8분 43초 | 8대 `failed=0` |
| 12/28 | local-path만 적용 | 18.6초 | 8대 `failed=0` |
| 12/29 | 관제 도구와 앱만 회수 | 42초 | 오류 없음 |
| 12/29 | 클러스터 회수 (`cluster-delete.sh`, 관제·앱을 지운 뒤) | 4분 14초 | 8대 모두 삭제됨 |
| 12/29 | 클러스터 설치까지 (`api.team3` 방식) | 12분 52초 | 8대 `failed=0` |
| 12/29 | 전체 배포 (`cluster-deploy.sh`) | 14분 3초 | 성공 |
| 12/30 | 전체 회수 (`cluster-delete.sh`, 관제·앱 포함) | 4분 51초 | 8대 모두 삭제됨 |
| 12/30 | 클러스터 설치까지 (`api.team3` 방식) | 12분 52초 | 8대 `failed=0` |
| 12/30 | 전체 배포 (`cluster-deploy.sh`) | 14분 22초 | 성공 |
