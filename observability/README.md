# 3팀 관제 설치 (YAML + kubectl apply)

담당: 준영

- [워크북](../docs/workbooks/2-observability.md): 단계별 명령, 결과, 캡처, 트러블슈팅, 시연 가이드
- [모니터링 구조도](../docs/diagrams/monitoring-architecture.png): draw.io 원본은 [monitoring-architecture.drawio](../docs/diagrams/monitoring-architecture.drawio)
- 한 번에 설치하기: `./deploy.sh`, 모두 지우기: `./delete.sh`
- 테스트 앱이 외부 IP 192.168.0.230을 씁니다. 다른 LoadBalancer 서비스를 만들면 IP가 부족합니다.

12/22 수업에서 `k8s-prometheus`를 설치한 방식과 같습니다. Helm은 쓰지 않습니다.
Headlamp는 시영님의 [Helm 설치](../docs/workbooks/3-headlamp.md)와 같은 구성을 YAML로 옮긴 것입니다. lb에 helm이 없어서입니다.
폴더 번호가 설치 순서이고, 워크북의 장 순서로도 쓸 수 있습니다.

| 폴더 | 네임스페이스 | 들어 있는 것 | 왜 필요한가 |
|---|---|---|---|
| 1-metrics | monitoring | node-exporter, kube-state-metrics, Prometheus, Grafana | 구축과 배포가 정상인지 숫자로 확인 |
| 2-logs | logging | Loki, Alloy | 왜 실패했는지 로그로 확인 |
| 3-traces | tracing | Tempo | 요청이 어느 구간에서 느린지 확인 |
| 4-app | app | nginx, api1, api2, api3 (12/8 nginx API gateway 실습) | 위 도구가 실제로 동작하는지 확인할 대상 |
| 5-headlamp | headlamp | Headlamp (NodePort 30005) | 클러스터를 웹 화면으로 보고 관리 |

📷 표시는 워크북에 캡처할 화면입니다.

---

## 0. 준비

lb(`ssh kevin@192.168.0.232`)에서 실행합니다. Kubespray 설정 두 가지가 필요합니다. 클러스터 설치 전에 [prepare.sh](../kubespray/prepare.sh)가 넣습니다.

- `etcd_metrics_port: 2381`: etcd 상태 수집
- `local_path_provisioner_enabled: true`: 데이터를 저장할 PV를 자동으로 만들어 줌

```bash
kubectl get nodes
kubectl get storageclass
```

**네임스페이스**
```bash
kubectl apply -f 0-namespace.yaml
kubectl get ns
```
📷 노드 8대 Ready, 네임스페이스 목록

---

## 1. 메트릭

```bash
kubectl apply -f 1-metrics/1-node-exporter.yaml
kubectl -n monitoring get po -o wide          # 노드 수만큼 (8개)

kubectl apply -f 1-metrics/2-kube-state-metrics.yaml
kubectl apply -f 1-metrics/3-prometheus-config.yaml
kubectl apply -f 1-metrics/4-prometheus.yaml
kubectl -n monitoring get po,svc,pvc

kubectl apply -f 1-metrics/5-grafana.yaml
```
- Prometheus: `http://192.168.0.236:30003` → Status > Target health
- Grafana: `http://192.168.0.236:30004` → 처음에는 admin / admin, 로그인하면 바로 바꿉니다.

📷 node-exporter 8개, Prometheus에서 etcd 3개가 UP, Grafana 첫 화면

**수업 때와 달라진 점**

| 바꾼 것 | 이유 |
|---|---|
| node-exporter에 `tolerations` 추가 | 수업 때는 마스터에 안 떠서 노드 4대에 3개만 떴다 |
| `emptyDir` → PVC | 파드가 다시 떠도 지표와 대시보드가 남게 |
| `latest` → 버전 고정 | 발표 날 다른 버전이 받아지지 않게 |
| Grafana 익명 관리자 접속 제거 | 누구나 로그인 없이 설정을 바꿀 수 있었다 |
| etcd, lb 수집 추가 | 클러스터 구축이 이번 프로젝트의 핵심이라서 |

설정을 고쳤을 때는 다시 읽게 해야 합니다.
```bash
kubectl apply -f 1-metrics/3-prometheus-config.yaml
kubectl -n monitoring rollout restart deploy/prometheus
```

---

## 2. 로그

```bash
kubectl apply -f 2-logs/1-loki.yaml
kubectl apply -f 2-logs/2-alloy.yaml
kubectl -n logging get po -o wide             # alloy 8개, loki 1개
```
Grafana → Explore → Loki에서 조회합니다.
```
{app="etcd"}
{namespace="monitoring"}
```
📷 alloy 8개, etcd 로그

**오류 재현 (워크북용)**: `2-alloy.yaml`에서 `machineid` 두 줄을 빼고 적용하면 오류 없이 etcd 로그만 안 나옵니다. journald는 `/etc/machine-id`가 노드와 같아야 읽히기 때문입니다. 줄을 되돌리고 다시 적용하면 나옵니다.

---

## 3. 트레이스

```bash
kubectl apply -f 3-traces/tempo.yaml
kubectl -n tracing get po,svc,pvc
```

---

## 4. 테스트 앱 (12/8 nginx API gateway 실습)

수업 때 만든 `nginx-api`를 그대로 가져와 조금만 바꿨습니다.

```
/       nginx → api1, api2, api3 (번갈아)          수업과 같음
/chain  nginx → api1 → api2 → api3 (1초 느림)      추가
```

**수업 때와 달라진 점**

| 파일 | 바꾼 것 | 이유 |
|---|---|---|
| `app.py` | `/chain` 주소와 로그 한 줄 추가 | 한 요청이 여러 구간을 지나야 트레이스로 볼 것이 생긴다 |
| `requirements.txt` | `requests`와 OpenTelemetry 추가 | 다른 API 호출, 트레이스 전송 |
| `Dockerfile` | `python app.py` → `opentelemetry-instrument python app.py` | 코드에 트레이스 코드를 넣지 않고 자동으로 기록 |
| `Dockerfile` | `python:3.8` → `3.13` | 3.8은 지원이 끝났다 |
| `docker-compose.yaml` | `app.yaml` (Deployment, Service, ConfigMap) | 쿠버네티스에 배포 |

**이미지 만들기** (Docker가 있는 수업용 VM에서)
```bash
cd 4-app
docker build -t jyk021005/api1:1.0 app1
docker build -t jyk021005/api2:1.0 app2
docker build -t jyk021005/api3:1.0 app3

docker login -u jyk021005
docker push jyk021005/api1:1.0
docker push jyk021005/api2:1.0
docker push jyk021005/api3:1.0
```

**배포** (lb에서)
```bash
kubectl apply -f 4-app/app.yaml
kubectl -n app get po,svc -o wide              # nginx 2, api1 3, api2 1, api3 1
kubectl -n app get svc nginx                   # EXTERNAL-IP가 192.168.0.230
curl http://192.168.0.230/                     # 외부 IP (MetalLB)
curl http://192.168.0.236:30080/               # 노드 주소로도 접속됨
curl http://192.168.0.230/chain
./4-app/load.sh http://192.168.0.230           # 요청 계속 보내기 (Ctrl+C로 멈춤)
```

Grafana → Explore → Tempo → TraceQL에서 조회합니다.
```
{resource.service.name="api1" && duration > 1s}
```
📷 `/chain` 응답, api1 → api2 → api3 중 api3가 1초를 차지하는 트레이스

---

## 5. 대시보드

**직접 만들기(추천)**: Grafana → Dashboards → New에서 패널을 하나씩 추가합니다.

| 패널 | 종류 | 데이터 | 조회문 |
|---|---|---|---|
| 노드 (응답) | Stat | Prometheus | `count(up{job="node-exporter"} == 1)` |
| 노드 (Ready) | Stat | Prometheus | `sum(kube_node_status_condition{condition="Ready",status="true"})` |
| API 서버 | Stat | Prometheus | `count(up{job="apiserver"} == 1)` |
| etcd 멤버 | Stat | Prometheus | `count(up{job="kube-etcd"} == 1)` |
| 앱별 정상 파드 | Time series | Prometheus | `kube_deployment_status_replicas_available{namespace="app"}` |
| 문제 파드 | Table | Prometheus | `kube_pod_container_status_waiting_reason > 0` |
| etcd 리더 | State timeline | Prometheus | `etcd_server_is_leader` (값 1은 리더, 0은 팔로워로 표시) |
| 노드 메모리(%) | Bar gauge | Prometheus | `100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)` |
| 로그 | Logs | Loki | `{namespace="app"} != "werkzeug"` |
| 트레이스 | Table | Tempo | `{resource.service.name="api1"}` |

`./deploy.sh`로 설치하면 대시보드 2개가 자동으로 등록됩니다. 아래는 손으로 만들거나 불러올 때의 방법입니다.

**손으로 불러오기**: Dashboards → New → Import에 `dashboard.json`을 올립니다. 이미 있으면 덮어쓰기(Overwrite)를 고릅니다. 위 패널을 더 다듬은 버전입니다(버전별 파드 수, 리더 색 구분, CPU 포함).

**두 번째 화면**: `dashboard-resources.json`도 같은 방법으로 Import합니다. 수업에서 쓴 15661 대시보드에서 필요한 것만 골라 새로 만든 것입니다. 두 화면은 위쪽 버튼으로 오갑니다.

| 패널 | 왜 필요한가 |
|---|---|
| 노드별 예약량과 실제 사용량 | 파드를 더 띄울 여유가 있는지 |
| 네임스페이스별 사용량 | 관제 도구가 자원을 얼마나 쓰는지 |
| 파드 메모리 (한도 대비) | 메모리 부족으로 종료되기 전에 발견 |
| 앱 파드 네트워크 | 요청이 어느 파드로 몰리는지 |
| 파드 재시작 | 비정상적으로 늘어나는 파드 찾기 |

대시보드에 `team3` 태그를 달면 버튼이 자동으로 생깁니다.

📷 완성된 대시보드, 패널 하나의 편집 화면

---

## 6. 시연

```bash
# 잘못된 이미지: 문제 파드에 이유가 나오고, 기존 3개는 그대로라 서비스는 안 끊긴다
kubectl -n app set image deploy/api1 api1=jyk021005/api1:9.9

# 되돌리기
kubectl -n app rollout undo deploy/api1

# 원인 찾기: api3를 끄면 /chain이 500 오류. 로그에서 api3 연결 실패를 찾는다
kubectl -n app scale deploy/api3 --replicas=0      # 완전히 꺼지는 데 30초쯤 걸린다
curl -i http://192.168.0.230/chain
kubectl -n app scale deploy/api3 --replicas=1
```
마지막으로 etcd 리더인 마스터 VM을 끄고, 리더가 옮겨 가는 것과 경보(Prometheus → Alerts)를 확인한 뒤 다시 켭니다.

📷 배포 전후, ImagePullBackOff, 리더 변경, 경보 FIRING

**끄면 안 되는 것**
- **PC1 전체**: master1과 master3이 같이 꺼져서 클러스터가 멈춥니다.
- **Prometheus가 있는 워커**: 대시보드가 끊깁니다. `kubectl -n monitoring get po -o wide`로 확인합니다.

---

## 7. 배포·회수 스크립트 (제출용)

```bash
./deploy.sh      # 네임스페이스, 대시보드, 관제 도구, 테스트 앱, Headlamp를 모두 설치
./delete.sh      # 모두 삭제. 저장된 지표, 로그, 트레이스와 Grafana 설정도 지워짐
```
- 손으로 하나씩 설치해 확인한 명령을 순서대로 모은 것입니다.
- 클러스터까지 함께 설치하고 지울 때는 저장소 맨 위의 `cluster-deploy.sh`, `cluster-delete.sh`를 씁니다.
- 대시보드 JSON 2개는 ConfigMap으로 들어가 Grafana가 자동으로 불러옵니다.
- 다시 설치하면 Grafana 비밀번호는 처음 상태(admin / admin)로 돌아갑니다. 로그인하면 바로 바꿉니다.
- lb의 node-exporter는 클러스터 밖이라 `kubespray/prepare.sh`가 apt로 설치합니다.
- `deploy.sh`로 Headlamp를 설치했다면 `docs/headlamp/install.sh`(Helm)는 실행하지 않습니다. 같은 이름이 이미 있어서 실패합니다.

---

## 안 될 때

| 증상 | 확인 |
|---|---|
| 파드가 Pending | `kubectl get storageclass`에 local-path가 있는지 |
| 테스트 앱의 EXTERNAL-IP가 `<pending>` | `kubectl get svc -A`에서 다른 LoadBalancer 서비스가 192.168.0.230을 쓰는지 |
| etcd가 DOWN | `curl http://192.168.0.233:2381/metrics`가 되는지 (Kubespray 설정) |
| lb가 DOWN | lb에서 `sudo apt install -y prometheus-node-exporter` |
| `port is already allocated` | 수업 때 설치한 것이 같은 포트를 쓰는 중. 수업용 클러스터라면 먼저 지운다 |
| 이미지가 안 받아짐 | `kubectl -n <네임스페이스> describe po <파드>`의 Events |
