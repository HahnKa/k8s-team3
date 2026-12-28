# 배포 순서 (리허설, 발표 당일)

처음 설치는 [VM 구성 문서](../infra/team3-vm-setup.md) 6절, 8절을 따릅니다. 여기는 그다음 순서입니다. 명령은 lb의 `~/kubespray`에서 실행합니다.

## 리허설 (api.team3 이름 방식)

일정: 12/29 저녁에 하기로 이야기했습니다. 문제가 나오면 30일에 고칩니다.

0. 지금 클러스터(준영 설치 포함)를 남기려면, 9대를 끄고 `완성본` 스냅샷을 먼저 찍습니다.
1. 9대를 `before-deploy` 스냅샷으로 되돌리고 켭니다.
2. 아래를 실행합니다. 이름 등록, 설정 확인, 종료까지 합니다. 8대와 lb 모두 `192.168.0.232`가 나와야 합니다.

```bash
cd ~/kubespray && source ~/kubespray-venv/bin/activate
INV=inventory/team3-5w/inventory.ini
F=inventory/team3-5w/group_vars/all/zz-team3.yml
K=inventory/team3-5w/group_vars/k8s_cluster/zz-team3.yml

ansible -i $INV all -b -m lineinfile -a "path=/etc/hosts line='192.168.0.232 api.team3'"
grep -q 'api.team3' /etc/hosts || echo '192.168.0.232 api.team3' | sudo tee -a /etc/hosts
ansible -i $INV all -m command -a "getent hosts api.team3"
getent hosts api.team3

# before-deploy 스냅샷에 없는 줄은 추가됩니다
grep -q '^apiserver_loadbalancer_domain_name' $F || echo 'apiserver_loadbalancer_domain_name: "api.team3"' >> $F
grep -q '^etcd_metrics_port' $F || echo 'etcd_metrics_port: 2381' >> $F
grep -q '^local_path_provisioner_enabled' $K || echo 'local_path_provisioner_enabled: true' >> $K
cat $F $K

ansible -i $INV all -b -m command -a "shutdown -h +1"
sudo shutdown -h +2
```

3. 9대가 꺼지면 `before-deploy`를 새로 찍고 켭니다.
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

Observability 설치 전에 `$K delete svc web && $K delete deployment web`로 .230을 비웁니다.

## 실패했을 때

- 다운로드나 SSH의 일시 오류: `install.log`에서 `fatal`을 찾아 고치고 같은 명령을 다시 실행합니다.
- 설정을 바꿨거나 control plane 초기화 중 실패: `reset.yml`을 실행(확인 질문에 `yes`)한 뒤 다시 설치합니다.
