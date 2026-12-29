# 배포 순서 (리허설, 발표 당일)

처음 설치는 [VM 구성 문서](../infra/team3-vm-setup.md) 6절, 8절을 따릅니다. 여기는 그다음 순서입니다. 명령은 lb의 `~/kubespray`에서 실행합니다.

## 한 번에 배포하고 회수하기

제출용 스크립트 2개입니다. SSH가 끊겨도 이어지도록 lb의 tmux(`tmux new -s deploy`) 안에서 실행합니다.

```bash
~/k8s-team3/cluster-deploy.sh   # 배포
~/k8s-team3/cluster-delete.sh   # 회수 (yes를 입력해야 시작)
```

| 스크립트 | 하는 일 |
|---|---|
| [cluster-deploy.sh](../cluster-deploy.sh) | `prepare.sh` → Kubespray `cluster.yml` → lb의 kubectl 접속 설정 교체 → `observability/deploy.sh` → 파드 대기 |
| [cluster-delete.sh](../cluster-delete.sh) | 노드 8대 접속 확인 → `observability/delete.sh` → Kubespray `reset.yml` → 워커에 남은 데이터와 lb의 접속 설정 정리 → 삭제 확인 |

- 배포가 중간에 실패하면 고친 뒤 `cluster-deploy.sh --again`으로 이어서 합니다. 회수는 그냥 다시 실행하면 됩니다.
- 관제 도구를 이미 지웠거나 클러스터가 고장 나 접속이 안 돼도 회수할 수 있습니다. 단, 노드 8대에는 SSH로 접속되어야 합니다.
- 회수 뒤에도 VM, lb의 HAProxy와 node-exporter, `api.team3` 이름은 남습니다.
- `cluster-deploy.sh`는 항상 `api.team3` 방식으로 설치합니다. 아래 IP 방식으로 바꿀 때는 이 스크립트를 쓰지 않습니다.

아래는 같은 일을 단계별로 나눠서 할 때의 순서입니다.

## 리허설 (api.team3 이름 방식)

일정: 12/29 저녁에 하기로 이야기했습니다. 문제가 나오면 30일에 고칩니다.

0. 지금 클러스터(준영 설치 포함)를 남기려면, 9대를 끄고 `완성본` 스냅샷을 먼저 찍습니다.
1. 9대를 `before-deploy` 스냅샷으로 되돌리고 켭니다.
2. 스냅샷으로 되돌리면 lb의 저장소도 예전 내용이 되므로 최신으로 받은 뒤, 준비 스크립트를 실행합니다. 마지막에 `준비 끝`이 나와야 합니다.

```bash
cd ~/k8s-team3 && git pull      # 폴더가 없으면 git clone https://github.com/HahnKa/k8s-team3.git
bash ~/k8s-team3/kubespray/prepare.sh
```

[prepare.sh](prepare.sh)가 하는 일(여러 번 실행해도 됩니다):

- 노드 8대와 lb의 `/etc/hosts`에 `192.168.0.232 api.team3` 등록
- Kubespray 설정에서 `api.team3`, `etcd_metrics_port: 2381`, `local_path_provisioner_enabled: true`를 확인하고, 없거나 다르면 고침
- lb에 node-exporter 설치
- 9대 모두 `api.team3`가 `192.168.0.232`로 나오는지, lb의 node-exporter와 HAProxy가 떠 있는지 확인

성공하면 9대를 끕니다.

```bash
cd ~/kubespray && source ~/kubespray-venv/bin/activate
INV=inventory/team3-5w/inventory.ini
ansible -i $INV all -b -m command -a "shutdown -h +1"
sudo shutdown -h +2
```

3. 9대가 꺼지면 `before-deploy`를 새로 찍고 켭니다. 이 스냅샷에는 준비가 끝난 상태와 최신 스크립트가 들어 있어 발표 당일에는 2번을 건너뜁니다.
4. 배포하고 확인합니다.

```bash
cd ~/kubespray && source ~/kubespray-venv/bin/activate
INV=inventory/team3-5w/inventory.ini
time ansible-playbook -i $INV -b cluster.yml --flush-cache 2>&1 | tee install.log
inventory/team3-5w/artifacts/kubectl --kubeconfig inventory/team3-5w/artifacts/admin.conf get nodes -o wide
inventory/team3-5w/artifacts/kubectl --kubeconfig inventory/team3-5w/artifacts/admin.conf get storageclass
ansible -i $INV worker1 -m command -a "curl -ks https://api.team3:6443/healthz"
ansible -i $INV kube_control_plane -m shell -a "curl -s http://127.0.0.1:2381/metrics | head -3"
```

노드 8대 `Ready`, `healthz` `ok`, master 3대의 메트릭, `local-path`가 보이면 성공입니다.

5. 관제 도구, 테스트 앱, Headlamp를 한 번에 설치합니다. lb에 kubectl 접속 설정이 없으면 스크립트가 새 클러스터의 것을 가져옵니다.

```bash
~/k8s-team3/observability/deploy.sh
watch kubectl get pods -A       # 모두 Running이면 Ctrl+C
```

Headlamp는 `http://192.168.0.236:30005`이고, 토큰 받는 명령은 스크립트 마지막 줄에 나옵니다.

### 실패하면 IP 방식으로

```bash
sed -i '/^apiserver_loadbalancer_domain_name/d' inventory/team3-5w/group_vars/all/zz-team3.yml
ansible-playbook -i inventory/team3-5w/inventory.ini -b reset.yml
ansible-playbook -i inventory/team3-5w/inventory.ini -b cluster.yml --flush-cache 2>&1 | tee install.log
```

이 방식으로 성공했다면 `before-deploy`도 도메인 줄을 지운 상태로 다시 찍습니다.

## 발표 당일 (12/31 15:00~15:50)

자료 제출은 13:50까지입니다. 시간 배분은 제안입니다.

| 시각 | 내용 | 담당 |
|---|---|---|
| 15:00 | 설치 명령 실행 | 예찬 |
| 15:02 | 인프라 구성 설명 | 시영 |
| 15:12 | Raft 알고리즘 설명 | 수호 |
| 15:25 | 설치 결과 확인, 서비스 배포 | 예찬 |
| 15:33 | Observability | 준영 |
| 15:45 | 질문 | |

- 15:00: tmux(`tmux new -s deploy`)에서 venv를 켜고 위 `cluster.yml` 명령을 실행합니다.
- 15:25: `failed=0`, `unreachable=0`을 보고 nginx를 띄웁니다.

```bash
K="inventory/team3-5w/artifacts/kubectl --kubeconfig inventory/team3-5w/artifacts/admin.conf"
$K get nodes -o wide
$K get pods -A
$K create deployment web --image=nginx --replicas=3
$K expose deployment web --port=80 --type=LoadBalancer
$K get pods,svc -o wide
curl http://192.168.0.230
```

Observability 설치 전에 `$K delete svc web && $K delete deployment web`로 .230을 비우고 `~/k8s-team3/observability/deploy.sh`를 실행합니다.

## 실패했을 때

- 다운로드나 SSH의 일시 오류: `install.log`에서 `fatal`을 찾아 고치고 같은 명령을 다시 실행합니다.
- 설정을 바꿨거나 control plane 초기화 중 실패: `reset.yml`을 실행(확인 질문에 `yes`)한 뒤 다시 설치합니다.
