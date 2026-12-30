# 3팀 관제(Observability) 워크북

2026년 12월 28일 · 준영

## 목차 (진행 순서)

| 순서 | 파트 | 실행 위치 | 주요 내용 |
| --- | --- | --- | --- |
| 1 | 프로젝트 개요 및 시나리오 | 전체 | 목표, 서버 구성, 도입 이유, 핵심 시나리오, 진행 순서 |
| 2 | 공통 준비 | lb | Kubespray 설정, 클러스터 확인, 파일 전송, 네임스페이스 |
| 3 | 메트릭 | lb | node-exporter, kube-state-metrics, Prometheus, Grafana |
| 4 | 로그 | lb | Loki, Alloy, 파드 로그와 etcd 로그 |
| 5 | 트레이스와 테스트 앱 | lb, 수업용 VM | Tempo, 앱 이미지 만들기, 배포, 느린 구간 찾기 |
| 6 | 대시보드와 경보 | 브라우저 | 클러스터 상태, 자원 사용량, 경보 규칙 |
| 7 | 트러블슈팅 기록 | 전체 | 증상, 원인, 확인, 해결 |
| 8 | 검증 결과 및 운영 수칙 | 전체 | 항목별 결과, 지켜야 할 것 |
| 9 | 시연 가이드 | lb, 브라우저 | 시연 전 준비, 시나리오별 명령, 시연 후 정리 |

### 표기 방법 (모든 파트 공통)

- `# 설명` : 바로 아래 명령이 하는 일
- `[계정@서버이름 현재폴더]$` : 실제로 입력하는 명령. 서버 이름을 꼭 확인할 것
- 프롬프트가 없는 줄 : 명령 결과나 파일 내용처럼 직접 입력하지 않는 줄
- `<-` 파란 줄 : 성공 기준, 이유, 주의할 점
- YAML과 코드 : 파일 내용 그대로. 복사해서 쓸 수 있게 줄 앞에 `>`를 붙이지 않음

## 1. 프로젝트 개요 및 시나리오

### 1) 프로젝트 개요

3팀의 멀티 노드 쿠버네티스 클러스터에 메트릭, 로그, 트레이스 관제를 설치해, 구축과 배포가 정상인지 한 화면에서 확인하고 이상이 생기면 원인까지 찾을 수 있게 구성함. 2026년 12월 28일에 연습용 클러스터에서 설치와 확인을 마쳤고, 12월 30일에 새로 배포한 팀 클러스터에서 마스터 중지까지 확인 완료

- 환경 : 마스터 3대, 워커 5대, lb 1대. Kubernetes v1.36.4, Kubespray v2.32.0
- 메트릭 흐름 : node-exporter, kube-state-metrics, etcd, API 서버, cAdvisor, lb → Prometheus가 5초마다 가져감(cAdvisor와 lb는 15초) → Grafana
- 로그 흐름 : 파드 로그, etcd 로그(journald) → Alloy가 읽어서 보냄 → Loki → Grafana
- 트레이스 흐름 : Flask 앱(OpenTelemetry) → Tempo(4318) → Grafana

![모니터링 구조도. Prometheus가 메트릭을 가져오고, Alloy와 테스트 앱이 로그와 트레이스를 보내고, Grafana가 세 곳을 조회](../diagrams/monitoring-architecture.png)

그림 1-1. 모니터링 구조도 (draw.io 원본은 [monitoring-architecture.drawio](../diagrams/monitoring-architecture.drawio))

<- 메트릭은 Prometheus가 가져오는 pull 방식, 로그와 트레이스는 보내 주는 push 방식\
<- 점선 화살표는 생성 관계. Deployment → ReplicaSet → 파드 순서로 만들고, DaemonSet은 파드를 직접 만듦. 숫자 8은 노드 8대에 1개씩 뜬다는 뜻\
<- 그림에는 핵심만 넣음. cAdvisor, lb, Headlamp, 클러스터 안에서만 쓰는 서비스(Loki, Tempo, kube-state-metrics, api1~3), app의 Deployment와 ReplicaSet은 생략

### 2) 서버 구성

| 서버 | IP | 있는 PC | 역할 |
| --- | --- | --- | --- |
| lb | 192.168.0.232 | PC2 | HAProxy, `kubectl`을 실행하는 곳 |
| master1 | 192.168.0.233 | PC1 | 컨트롤 플레인, etcd |
| master2 | 192.168.0.234 | PC2 | 컨트롤 플레인, etcd |
| master3 | 192.168.0.235 | PC1 | 컨트롤 플레인, etcd |
| worker1 | 192.168.0.236 | PC1 | 파드 실행. 관제 화면 접속 주소로 사용 |
| worker2 | 192.168.0.237 | PC1 | 파드 실행 |
| worker3 | 192.168.0.238 | PC2 | 파드 실행 |
| worker4 | 192.168.0.231 | PC2 | 파드 실행 |
| worker5 | 192.168.0.30 | PC1 | 파드 실행 |
| 수업용 VM `k8s-master` | 192.168.56.100 | 내 PC | Docker로 테스트 앱 이미지를 만드는 곳 |

| 화면 | 주소 | Service 종류 |
| --- | --- | --- |
| Prometheus | `http://192.168.0.236:30003` | NodePort |
| Grafana | `http://192.168.0.236:30004` | NodePort |
| 테스트 앱 | `http://192.168.0.230` | LoadBalancer (MetalLB) |
| 테스트 앱 (노드 주소) | `http://192.168.0.236:30080` | 위 Service에 포함된 NodePort |

<- NodePort는 모든 노드에서 열리므로 worker1이 꺼지면 다른 노드의 IP로 접속

### 3) 관제 도구와 도입 이유

| 종류 | 도구 | 버전 | 네임스페이스 | 도입 이유 |
| --- | --- | --- | --- | --- |
| 메트릭 | node-exporter | v1.13.1 | monitoring | 노드의 CPU, 메모리, 디스크를 숫자로 확인 |
| 메트릭 | kube-state-metrics | v2.21.0 | monitoring | 노드 Ready, 파드 상태, 이미지 버전 확인 |
| 메트릭 | Prometheus | v3.17.0 | monitoring | 지표를 모아 저장하고 경보 조건을 검사 |
| 화면 | Grafana | 13.4.1 | monitoring | 메트릭, 로그, 트레이스를 한 화면에서 확인 |
| 로그 | Alloy | v1.23.0 | logging | 노드마다 떠서 파드 로그와 etcd 로그를 수집 |
| 로그 | Loki | 3.7.11 | logging | 로그를 저장하고 검색 |
| 트레이스 | Tempo | 3.1.2 | tracing | 요청이 어느 구간에서 느린지 확인 |
| 확인 대상 | nginx + Flask API 3개 | 1.0 | app | 관제가 실제로 동작하는지 확인 |

### 4) 핵심 시나리오

- 상황 : 배포 실패, 앱 장애, 마스터 중지처럼 클러스터를 운영하면서 생길 수 있는 문제를 가정
- 감지 및 대응 : 대시보드에서 이상을 찾고, 로그와 트레이스로 원인을 좁힌 뒤, 복구하고 다시 화면으로 확인

| 시나리오 | 상황 | 감지 | 조치 |
| --- | --- | --- | --- |
| ① 배포 실패 | 없는 이미지 버전으로 배포 | 문제 파드 패널에 `ImagePullBackOff` | `rollout undo`로 이전 버전 복구 |
| ② 앱 장애 | api3를 중지 | `/chain`이 500 오류, api2 로그에 연결 실패 | api3를 다시 실행 |
| ③ 마스터 1대 중지 | etcd 리더인 마스터를 끔 | 노드 응답 7 / 8, API 서버와 etcd 2 / 3, 리더 변경, 경보 발생 | 마스터를 켜고 3 / 3 확인 |
| ④ 회수와 재배포 | 관제를 모두 지움 | 파드가 없는 것을 확인 | `deploy.sh`로 다시 설치 |

### 5) 설치 방식과 파일 구성

12월 22일 수업에서 `k8s-prometheus` 저장소를 `kubectl apply`로 설치한 방식을 그대로 따름. 폴더 번호가 설치 순서

```text
k8s-observability/
├── 0-namespace.yaml
├── 1-metrics/   node-exporter, kube-state-metrics, Prometheus, Grafana
├── 2-logs/      Loki, Alloy
├── 3-traces/    Tempo
├── 4-app/       nginx, api1, api2, api3
├── 5-headlamp/  Headlamp (12월 29일에 팀원이 추가)
├── dashboard.json            클러스터 상태 화면
├── dashboard-resources.json  자원 사용량 화면
├── deploy.sh    배포 스크립트
└── delete.sh    회수 스크립트
```

<- Helm은 여러 YAML을 한 번에 만들어 내용을 하나씩 설명하기 어려워서 쓰지 않음

### 6) 실제 진행 순서

| 단계 | 할 일 | 워크북 위치 | 이 순서인 이유 |
| --- | --- | --- | --- |
| 1 | Kubespray 설정 2가지 요청 | 2장 1) | etcd 지표와 저장소는 클러스터를 만들 때 함께 설정됨 |
| 2 | 클러스터 확인, 파일 전송, 네임스페이스 | 2장 2)\~4) | 파드를 넣을 곳이 먼저 있어야 함 |
| 3 | node-exporter, kube-state-metrics, Prometheus | 3장 1)\~5) | 지표를 내보내는 쪽부터 설치 |
| 4 | 수집 대상 확인, Grafana | 3장 6)\~7) | 지표가 들어온 뒤에 화면을 연결 |
| 5 | Loki, Alloy | 4장 | 로그를 받는 Loki가 먼저 있어야 함 |
| 6 | Tempo | 5장 1) | 앱이 트레이스를 보낼 곳이 먼저 있어야 함 |
| 7 | 테스트 앱 이미지, 배포, 트레이스 확인 | 5장 2)\~7) | 관제할 대상이 있어야 함 |
| 8 | 대시보드 | 6장 | 데이터가 쌓인 뒤에 만듦 |
| 9 | 시나리오 검증 | 9장 | 전체가 동작해야 가능 |

## 2. 공통 준비

### 1) Kubespray에 요청한 설정

- 클러스터 설치는 예찬이 담당하고, 관제에 필요한 두 가지 설정을 미리 요청함

| 설정 | 이유 |
| --- | --- |
| `etcd_metrics_port: 2381` | etcd 상태를 Prometheus가 읽게 함. 2379는 인증서가 필요하고 클러스터 데이터에 접근할 수 있어서, 상태 숫자만 나오는 포트를 따로 개방. 인증 없이 열리므로 내부망에서만 사용 |
| `local_path_provisioner_enabled: true` | PVC를 만들면 PV를 자동으로 만들어 줌. portainer 실습 때 PV를 손으로 만들던 일을 대신함 |

### 2) 클러스터 확인

```bash
# 내 PC에서 lb에 접속
PS> ssh kevin@192.168.0.232

# 노드 8대가 모두 Ready인지 확인
[kevin@lb ~]$ kubectl get nodes
NAME      STATUS   ROLES           AGE   VERSION
master1   Ready    control-plane   52m   v1.36.4
master2   Ready    control-plane   51m   v1.36.4
master3   Ready    control-plane   51m   v1.36.4
worker1   Ready    <none>          51m   v1.36.4
worker2   Ready    <none>          51m   v1.36.4
worker3   Ready    <none>          51m   v1.36.4
worker4   Ready    <none>          51m   v1.36.4
worker5   Ready    <none>          51m   v1.36.4
```

<- 성공 기준 : 8대가 모두 Ready

```bash
# 마스터 3대의 etcd 지표가 열려 있는지 확인
[kevin@lb ~]$ for ip in 233 234 235; do
>   echo -n ".$ip  "; curl -s -m 3 http://192.168.0.$ip:2381/metrics | grep '^etcd_server_is_leader'
> done
.233  etcd_server_is_leader 1
.234  etcd_server_is_leader 0
.235  etcd_server_is_leader 0
```

<- 성공 기준 : 3대 모두 값이 나오고, 그중 1대만 1\
<- 1이면 리더, 0이면 팔로워. 이때 리더는 master1\
<- 값이 안 나오면 `etcd_metrics_port` 설정이 빠진 것

```bash
# PV를 자동으로 만들어 줄 StorageClass 확인
[kevin@lb ~]$ kubectl get storageclass
NAME                   PROVISIONER             RECLAIMPOLICY   VOLUMEBINDINGMODE      ALLOWVOLUMEEXPANSION   AGE
local-path (default)   rancher.io/local-path   Delete          WaitForFirstConsumer   false                  8m2s
```

<- 성공 기준 : `local-path`가 보임. 없으면 PVC가 계속 Pending\
<- `Delete` : PVC를 지우면 저장된 데이터도 함께 지워짐

### 3) 파일 전송

```bash
# 내 PC의 PowerShell에서 lb로 보내기
PS> scp $HOME\Downloads\observability.zip kevin@192.168.0.232:~

# lb에 unzip이 없어서 설치
[kevin@lb ~]$ sudo apt install unzip

# 압축 풀기
[kevin@lb ~]$ unzip observability.zip

# 작업 폴더로 이동
[kevin@lb ~]$ cd k8s-observability
```

<- 이후 lb의 명령은 모두 `k8s-observability` 폴더에서 실행

### 4) 네임스페이스 만들기

```bash
# 네임스페이스 YAML 내용 확인
[kevin@lb k8s-observability]$ cat 0-namespace.yaml
```

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: monitoring
---
apiVersion: v1
kind: Namespace
metadata:
  name: logging
---
apiVersion: v1
kind: Namespace
metadata:
  name: tracing
---
apiVersion: v1
kind: Namespace
metadata:
  name: app
---
apiVersion: v1
kind: Namespace
metadata:
  name: headlamp
```

```bash
# 네임스페이스 5개 만들기
[kevin@lb k8s-observability]$ kubectl apply -f 0-namespace.yaml
namespace/monitoring created
namespace/logging created
namespace/tracing created
namespace/app created
namespace/headlamp created

# 만들어졌는지 확인
[kevin@lb k8s-observability]$ kubectl get ns
```

<- 성공 기준 : `monitoring`, `logging`, `tracing`, `app`, `headlamp`가 Active\
<- 업무별로 나누면 문제가 생긴 곳을 찾기 쉽고, 네임스페이스별로 자원 사용량을 따로 볼 수 있음. `headlamp`는 12월 29일에 팀원이 추가

## 3. 메트릭 (monitoring)

### 0) 이 장에서 만드는 것

메트릭은 상태를 숫자로 나타낸 값. 노드와 쿠버네티스의 숫자를 Prometheus가 모으고, Grafana가 화면으로 보여 줌

| 만드는 것 | 종류와 개수 | 하는 일 | 포트 |
| --- | --- | --- | --- |
| node-exporter | DaemonSet 8개 | 노드의 CPU, 메모리, 디스크 | 9100 |
| kube-state-metrics | Deployment 1개 | 노드와 파드의 상태 | 8080 |
| Prometheus | Deployment 1개, PVC 10Gi | 지표를 7일 저장, 경보 조건 검사 | 30003 |
| Grafana | Deployment 1개, PVC 1Gi | 화면 | 30004 |
| lb의 node-exporter | apt 패키지 | 쿠버네티스 밖에 있는 lb의 상태 | 9100 |

### 1) node-exporter

#### -A. YAML 확인

```bash
# node-exporter YAML 내용 확인
[kevin@lb k8s-observability]$ cat 1-metrics/1-node-exporter.yaml
```

```yaml
# 노드마다 1개씩 떠서 CPU, 메모리, 디스크 값을 내보냄
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: node-exporter
  namespace: monitoring
spec:
  selector:
    matchLabels:
      app: node-exporter
  template:
    metadata:
      labels:
        app: node-exporter
    spec:
      hostNetwork: true            # 노드IP:9100으로 바로 수집
      hostPID: true
      tolerations:                 # 마스터는 taint가 있어서 이게 없으면 워커에만 뜸
      - key: node-role.kubernetes.io/control-plane
        operator: Exists
        effect: NoSchedule
      containers:
      - name: node-exporter
        image: prom/node-exporter:v1.13.1
        args:
        - "--path.rootfs=/host"
        ports:
        - containerPort: 9100
        # requests: 미리 확보할 양, limits: 넘으면 안 되는 양
        resources:
          requests:
            cpu: 20m
            memory: 32Mi
          limits:
            memory: 128Mi
        # 아래 volumes를 컨테이너의 어느 폴더에 연결할지
        volumeMounts:
        - name: root
          mountPath: /host
          readOnly: true
      # 파드에 붙일 저장소와 설정 파일
      volumes:
      - name: root   # 컨테이너가 아니라 노드의 디스크를 보려고
        hostPath:
          path: /
```

<- 읽는 법 : 핵심 설정과 그 이유

| 핵심 설정 | 이유 |
| --- | --- |
| `kind: DaemonSet` | 노드가 늘어도 자동으로 1개씩 뜸 |
| `tolerations` | 마스터의 taint를 허용. 수업 때는 이 설정이 없어서 노드 4대 중 3대에만 떴음 |
| `hostNetwork: true` | `노드IP:9100`으로 바로 수집 |
| `hostPath: /` | 컨테이너가 아니라 노드의 디스크를 확인 |

#### -B. 적용과 확인

```bash
# node-exporter 설치
[kevin@lb k8s-observability]$ kubectl apply -f 1-metrics/1-node-exporter.yaml

# 노드마다 1개씩 떴는지 확인
[kevin@lb k8s-observability]$ kubectl -n monitoring get po -o wide
```

```text
NAME                  READY   STATUS    RESTARTS   AGE   IP              NODE
node-exporter-2g4tb   1/1     Running   0          8s    192.168.0.235   master3
node-exporter-2lvwt   1/1     Running   0          8s    192.168.0.234   master2
node-exporter-6jp9c   1/1     Running   0          7s    192.168.0.30    worker5
node-exporter-b9jd8   1/1     Running   0          7s    192.168.0.237   worker2
node-exporter-dfxgp   1/1     Running   0          7s    192.168.0.231   worker4
node-exporter-lwwb4   1/1     Running   0          7s    192.168.0.236   worker1
node-exporter-mvrv2   1/1     Running   0          8s    192.168.0.233   master1
node-exporter-v8hqf   1/1     Running   0          7s    192.168.0.238   worker3
```

<- 성공 기준 : 마스터 3대를 포함해 8개가 모두 Running

### 2) kube-state-metrics

#### -A. YAML 확인

```bash
# kube-state-metrics YAML 내용 확인
[kevin@lb k8s-observability]$ cat 1-metrics/2-kube-state-metrics.yaml
```

```yaml
# 쿠버네티스 오브젝트의 상태(노드 Ready, 파드 상태, 이미지 버전)를 숫자로 바꿔 줌
apiVersion: v1
kind: ServiceAccount
metadata:
  name: kube-state-metrics
  namespace: monitoring
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: kube-state-metrics
rules:                             # 조회만 가능. secret은 제외
- apiGroups:
  - ""
  resources:
  - nodes
  - pods
  verbs:
  - list
  - watch
- apiGroups:
  - apps
  resources:
  - deployments
  - daemonsets
  - replicasets
  verbs:
  - list
  - watch
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: kube-state-metrics
# 위에서 만든 권한(ClusterRole)을
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: kube-state-metrics
# 이 계정(ServiceAccount)에 부여
subjects:
- kind: ServiceAccount
  name: kube-state-metrics
  namespace: monitoring
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: kube-state-metrics
  namespace: monitoring
spec:
  replicas: 1
  selector:
    matchLabels:
      app: kube-state-metrics
  template:
    metadata:
      labels:
        app: kube-state-metrics
    spec:
      serviceAccountName: kube-state-metrics
      containers:
      - name: kube-state-metrics
        image: registry.k8s.io/kube-state-metrics/kube-state-metrics:v2.21.0
        args:
        - "--resources=nodes,pods,deployments,daemonsets,replicasets"
        ports:
        - containerPort: 8080
        # requests: 미리 확보할 양, limits: 넘으면 안 되는 양
        resources:
          requests:
            cpu: 20m
            memory: 64Mi
          limits:
            memory: 256Mi
---
apiVersion: v1
kind: Service
metadata:
  name: kube-state-metrics
  namespace: monitoring
spec:
  selector:
    app: kube-state-metrics
  ports:
  - port: 8080
    targetPort: 8080
```

<- `ClusterRole` : 상태를 조회하는 권한(list, watch)만 부여. Secret은 볼 수 없음\
<- `--resources` : 필요한 5종류만 읽어서 지표 양을 줄임

#### -B. 적용

```bash
# kube-state-metrics 설치
[kevin@lb k8s-observability]$ kubectl apply -f 1-metrics/2-kube-state-metrics.yaml
```

### 3) Prometheus 설정과 경보 규칙

#### -A. YAML 확인

```bash
# 수집 대상과 경보 규칙 확인
[kevin@lb k8s-observability]$ cat 1-metrics/3-prometheus-config.yaml
```

```yaml
# Prometheus 설정: 어디서 수집하고(prometheus.yml) 언제 경보를 내는지(alerts.yml)
apiVersion: v1
kind: ConfigMap
metadata:
  name: prometheus-config
  namespace: monitoring
data:
  prometheus.yml: |
    global:
      scrape_interval: 15s
      evaluation_interval: 5s      # 경보 조건은 5초마다 검사
    rule_files:
    - /etc/prometheus/alerts.yml

    scrape_configs:
    # 1) etcd: 파드가 아니라 마스터 VM에서 실행되므로 IP를 직접 적음
    - job_name: kube-etcd
      scrape_interval: 5s
      static_configs:
      - targets:
        - "192.168.0.233:2381"
        labels:
          node: master1
      - targets:
        - "192.168.0.234:2381"
        labels:
          node: master2
      - targets:
        - "192.168.0.235:2381"
        labels:
          node: master3

    # 2) lb: 쿠버네티스 밖에 있는 VM
    - job_name: lb
      static_configs:
      - targets:
        - "192.168.0.232:9100"
        labels:
          node: lb

    # 3) 노드: 쿠버네티스에 노드 목록을 물어봐서 자동으로 찾음
    - job_name: node-exporter
      scrape_interval: 5s
      # 대상을 쿠버네티스에 물어봐서 찾음
      kubernetes_sd_configs:
      - role: node
      relabel_configs:
      # 포트를 kubelet(10250)에서 node-exporter(9100)로 바꿈
      - source_labels:
        - __address__
        regex: "(.+):10250"
        replacement: "$1:9100"
        target_label: __address__
      # 노드 이름을 node 라벨로 붙임
      - source_labels:
        - __meta_kubernetes_node_name
        target_label: node

    # 4) 쿠버네티스 오브젝트 상태
    - job_name: kube-state-metrics
      scrape_interval: 5s
      # kube-state-metrics가 붙인 라벨을 그대로 사용
      honor_labels: true
      static_configs:
      - targets:
        - "kube-state-metrics:8080"

    # 5) API 서버: 마스터 3대를 자동으로 찾음
    - job_name: apiserver
      scrape_interval: 5s
      scheme: https
      metrics_path: /metrics/slis   # 상태만 주는 가벼운 주소. /metrics는 etcd 1대가 꺼지면 답이 늦어짐
      tls_config:
        ca_file: /var/run/secrets/kubernetes.io/serviceaccount/ca.crt
      authorization:
        credentials_file: /var/run/secrets/kubernetes.io/serviceaccount/token
      kubernetes_sd_configs:
      - role: endpoints
        namespaces:
          names:
          - default
      relabel_configs:
      # 찾은 것 중 kubernetes 서비스(API 서버)만 남김
      - source_labels:
        - __meta_kubernetes_service_name
        regex: kubernetes
        action: keep

    # 6) 컨테이너별 CPU, 메모리, 네트워크 (kubelet 안의 cAdvisor)
    - job_name: cadvisor
      scheme: https
      metrics_path: /metrics/cadvisor
      tls_config:   # kubelet은 노드마다 자체 서명 인증서를 사용
        insecure_skip_verify: true
      authorization:
        credentials_file: /var/run/secrets/kubernetes.io/serviceaccount/token
      kubernetes_sd_configs:
      - role: node
      relabel_configs:
      # 노드 이름을 node 라벨로 붙임
      - source_labels:
        - __meta_kubernetes_node_name
        target_label: node
      metric_relabel_configs:      # 양이 많아서 대시보드에 쓰는 것만 남김
      - source_labels:
        - __name__
        regex: "container_cpu_usage_seconds_total|container_memory_working_set_bytes|container_network_(receive|transmit)_bytes_total"
        action: keep

  alerts.yml: |
    groups:
    - name: team3
      rules:
      # 빠른 신호: node-exporter가 10초 넘게 응답하지 않음 (노드는 멀쩡할 수도 있음)
      - alert: 노드응답없음
        expr: up{job="node-exporter"} == 0
        for: 10s
        labels:
          severity: warning
        annotations:
          summary: "{{ $labels.node }}의 node-exporter가 응답하지 않습니다"
      # 확정: 쿠버네티스가 약 40초 기다린 뒤 NotReady로 판정
      - alert: 노드꺼짐
        expr: kube_node_status_condition{condition="Ready",status="true"} == 0
        for: 5s
        labels:
          severity: critical
        annotations:
          summary: "{{ $labels.node }} 노드가 Ready가 아닙니다"
      - alert: etcd멤버감소
        expr: (count(up{job="kube-etcd"} == 1) or vector(0)) < 3
        for: 10s
        labels:
          severity: critical
        annotations:
          summary: "응답하는 etcd 멤버가 {{ $value }}개입니다 (정상 3개)"
      - alert: 디스크부족
        expr: 100 * node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"} < 15
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "{{ $labels.node }} 디스크가 {{ $value | printf \"%.0f\" }}% 남았습니다"
```

<- etcd와 lb는 파드가 아니라서 IP를 직접 적고, 나머지는 쿠버네티스에 물어봐서 자동으로 찾음\
<- `scrape_interval: 5s` : 상태가 바뀐 것을 빨리 보려고 네 곳만 5초로 정함. 적지 않은 `cadvisor`와 `lb`는 위의 기본값 15초\
<- `metrics_path: /metrics/slis` : API 서버가 정상인지만 바로 답하는 주소. 이 주소를 쓰는 이유는 7장 2)의 (5)\
<- `keep` : 화면과 경보에 쓰는 지표만 남기고 나머지는 저장하지 않음\
<- `insecure_skip_verify` : kubelet이 노드마다 자체 서명 인증서를 써서 검사를 건너뜀 (실습 환경이라 허용한 절충)

| 경보 | 조건 | 지속 시간 | 심각도 |
| --- | --- | --- | --- |
| 노드응답없음 | node-exporter가 응답하지 않음 | 10초 | warning |
| 노드꺼짐 | 노드가 Ready가 아님 | 5초 | critical |
| etcd멤버감소 | 응답하는 etcd가 3개보다 적음 | 10초 | critical |
| 디스크부족 | 남은 디스크가 15%보다 적음 | 5분 | warning |

<- 노드 경보를 두 단계로 나눔. 노드응답없음은 빨리 알리는 주의, 노드꺼짐은 쿠버네티스가 확정한 심각\
<- node-exporter 파드만 잠깐 멈춰도 노드응답없음은 울릴 수 있어서, 두 경보를 함께 보고 판단

#### -B. 적용

```bash
# Prometheus 설정을 ConfigMap으로 등록
[kevin@lb k8s-observability]$ kubectl apply -f 1-metrics/3-prometheus-config.yaml
```

### 4) Prometheus

#### -A. YAML 확인

```bash
# Prometheus YAML 내용 확인
[kevin@lb k8s-observability]$ cat 1-metrics/4-prometheus.yaml
```

```yaml
# 지표를 모아서 저장
apiVersion: v1
kind: ServiceAccount
metadata:
  name: prometheus
  namespace: monitoring
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: prometheus
rules:                             # 수집할 대상을 찾기 위한 조회 권한
- apiGroups:
  - ""
  resources:
  - nodes
  - services
  - endpoints
  - pods
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - ""
  resources:   # kubelet의 컨테이너 사용량
  - nodes/metrics
  verbs:
  - get
- nonResourceURLs:
  - /metrics
  - /metrics/slis
  verbs:
  - get
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: prometheus
# 위에서 만든 권한(ClusterRole)을
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: prometheus
# 이 계정(ServiceAccount)에 부여
subjects:
- kind: ServiceAccount
  name: prometheus
  namespace: monitoring
---
apiVersion: v1
kind: PersistentVolumeClaim        # 파드가 다시 떠도 데이터가 남게 함
metadata:
  name: prometheus-data
  namespace: monitoring
spec:
  storageClassName: local-path     # PV는 local-path가 자동으로 만듦
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 10Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: prometheus
  namespace: monitoring
spec:
  replicas: 1
  strategy:   # 저장소를 두 파드가 동시에 쓰면 안 됨
    type: Recreate
  selector:
    matchLabels:
      app: prometheus
  template:
    metadata:
      labels:
        app: prometheus
    spec:
      serviceAccountName: prometheus
      containers:
      - name: prometheus
        image: prom/prometheus:v3.17.0
        args:
        - --config.file=/etc/prometheus/prometheus.yml
        - --storage.tsdb.path=/prometheus
        - --storage.tsdb.retention.time=7d
        ports:
        - containerPort: 9090
        # 이 검사를 통과해야 READY가 1/1이 됨
        readinessProbe:
          httpGet:
            path: /-/ready
            port: 9090
        # requests: 미리 확보할 양, limits: 넘으면 안 되는 양
        resources:
          requests:
            cpu: 100m
            memory: 512Mi
          limits:
            memory: 2Gi
        # 아래 volumes를 컨테이너의 어느 폴더에 연결할지
        volumeMounts:
        - name: config
          mountPath: /etc/prometheus
        - name: data
          mountPath: /prometheus
      # 파드에 붙일 저장소와 설정 파일
      volumes:
      - name: config
        configMap:
          name: prometheus-config
      - name: data
        persistentVolumeClaim:
          claimName: prometheus-data
---
apiVersion: v1
kind: Service
metadata:
  name: prometheus
  namespace: monitoring
spec:
  type: NodePort
  selector:
    app: prometheus
  ports:
  - port: 9090
    targetPort: 9090
    nodePort: 30003
```

<- 읽는 법 : 핵심 설정과 그 이유

| 핵심 설정 | 이유 |
| --- | --- |
| `ClusterRole` | 수집 대상을 찾기 위한 조회 권한만 부여 |
| `ConfigMap` | 수집 대상과 경보 조건을 이미지 밖에 두어, 바꿀 때 이미지를 다시 만들지 않음 |
| `PersistentVolumeClaim` 10Gi | 파드가 다시 떠도 지표가 남음. 수업 때는 `emptyDir`이라 사라졌음 |
| `strategy: Recreate` | 저장소를 두 파드가 동시에 쓰지 않게 함 |
| 이미지 버전 고정 | 발표 날 다른 버전이 받아지지 않게 함 |

#### -B. 적용과 확인

```bash
# Prometheus 설치
[kevin@lb k8s-observability]$ kubectl apply -f 1-metrics/4-prometheus.yaml

# 파드와 저장소 확인
[kevin@lb k8s-observability]$ kubectl -n monitoring get po,pvc
```

```text
NAME                                        READY   STATUS    RESTARTS   AGE
pod/kube-state-metrics-5575d6d844-sfm6k     1/1     Running   0          39s
pod/prometheus-cf6d476fc-zfn7d              1/1     Running   0          32s

NAME                                    STATUS   VOLUME                                     CAPACITY   STORAGECLASS
persistentvolumeclaim/prometheus-data   Bound    pvc-6ef6bdc5-aa39-429b-80a9-1749be059545   10Gi       local-path
```

<- 성공 기준 : 파드는 `1/1 Running`, PVC는 `Bound`\
<- 처음에는 파드와 PVC가 Pending이었다가 32초 뒤에 정상으로 바뀜. 이유는 7장 (2) 참고

### 5) lb에 node-exporter 설치

```bash
# lb에 node-exporter 패키지 설치
[kevin@lb k8s-observability]$ sudo apt install -y prometheus-node-exporter
```

<- lb는 쿠버네티스 밖에 있는 VM이라 DaemonSet이 뜨지 않음 → 패키지로 직접 설치

### 6) 수집 대상 확인

1. 브라우저에서 `http://192.168.0.236:30003`에 접속
2. 위쪽 메뉴에서 Status → Target health 선택
3. 대상별로 UP인 개수 확인

| 대상 | 개수 | 결과 |
| --- | --- | --- |
| apiserver | 3 | 3 / 3 UP |
| kube-etcd | 3 | 3 / 3 UP |
| kube-state-metrics | 1 | 1 / 1 UP |
| lb | 1 | 1 / 1 UP |
| node-exporter | 8 | 8 / 8 UP |

<- 성공 기준 : 16개가 모두 UP. 6장 3)에서 cAdvisor 8개를 추가하면 24개

![Prometheus Target health 화면. apiserver, kube-etcd, kube-state-metrics, lb가 모두 UP](../images/observability/fig-3-1.png)

그림 3-1. Prometheus 수집 대상 (apiserver, etcd, kube-state-metrics, lb)

![Prometheus Target health 화면. node-exporter 8개가 모두 UP](../images/observability/fig-3-2.png)

그림 3-2. Prometheus 수집 대상 (node-exporter 8대)

### 7) Grafana

#### -A. YAML 확인

```bash
# Grafana YAML 내용 확인
[kevin@lb k8s-observability]$ cat 1-metrics/5-grafana.yaml
```

```yaml
# 메트릭, 로그, 트레이스를 한 화면에서 확인
apiVersion: v1
kind: ConfigMap
metadata:
  name: grafana-datasources
  namespace: monitoring
data:
  datasources.yaml: |
    apiVersion: 1
    datasources:
    - name: Prometheus
      uid: prometheus
      type: prometheus
      access: proxy
      url: "http://prometheus:9090"
      isDefault: true
    - name: Loki
      uid: loki
      type: loki
      access: proxy
      url: http://loki.logging:3100
      jsonData:
        derivedFields:             # 로그의 trace_id를 누르면 트레이스로 이동
        - name: 트레이스 보기
          matcherRegex: "trace_id=(\\w+)"
          datasourceUid: tempo
          url: "$${__value.raw}"
    - name: Tempo
      uid: tempo
      type: tempo
      access: proxy
      url: "http://tempo.tracing:3200"
---
apiVersion: v1
kind: ConfigMap                    # 아래 폴더에 있는 대시보드 JSON을 자동으로 등록
metadata:
  name: grafana-dashboard-provider
  namespace: monitoring
data:
  provider.yaml: |
    apiVersion: 1
    providers:
    - name: team3
      type: file
      allowUiUpdates: true         # 화면에서 고친 뒤 저장할 수 있게 함
      options:
        path: /etc/grafana/team3-dashboards
---
apiVersion: v1
kind: PersistentVolumeClaim        # 직접 만든 대시보드가 사라지지 않게 함
metadata:
  name: grafana-data
  namespace: monitoring
spec:
  storageClassName: local-path
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 1Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: grafana
  namespace: monitoring
spec:
  replicas: 1
  strategy:
    type: Recreate
  selector:
    matchLabels:
      app: grafana
  template:
    metadata:
      labels:
        app: grafana
    spec:
      containers:
      - name: grafana
        image: grafana/grafana:13.4.1
        ports:
        - containerPort: 3000
        # 이 검사를 통과해야 READY가 1/1이 됨
        readinessProbe:
          httpGet:
            path: /api/health
            port: 3000
        # requests: 미리 확보할 양, limits: 넘으면 안 되는 양
        resources:
          requests:
            cpu: 50m
            memory: 256Mi
          limits:
            memory: 768Mi
        # 아래 volumes를 컨테이너의 어느 폴더에 연결할지
        volumeMounts:
        - name: datasources
          mountPath: /etc/grafana/provisioning/datasources
        - name: dashboard-provider
          mountPath: /etc/grafana/provisioning/dashboards
        - name: dashboards
          mountPath: /etc/grafana/team3-dashboards
        - name: data
          mountPath: /var/lib/grafana
      # 파드에 붙일 저장소와 설정 파일
      volumes:
      - name: datasources
        configMap:
          name: grafana-datasources
      - name: dashboard-provider
        configMap:
          name: grafana-dashboard-provider
      - name: dashboards             # deploy.sh가 dashboard JSON 2개로 만듦
        configMap:
          name: grafana-dashboards
          optional: true             # 없어도 Grafana는 실행됨
      - name: data
        persistentVolumeClaim:
          claimName: grafana-data
---
apiVersion: v1
kind: Service
metadata:
  name: grafana
  namespace: monitoring
spec:
  type: NodePort
  selector:
    app: grafana
  ports:
  - port: 3000
    targetPort: 3000
    nodePort: 30004
```

<- `datasources.yaml` : Prometheus, Loki, Tempo를 미리 연결해 두어 화면에서 하나씩 추가하지 않아도 됨\
<- `derivedFields` : 로그의 `trace_id`를 누르면 그 요청의 트레이스로 이동\
<- PVC : 파드가 다시 떠도 직접 만든 대시보드가 남음

<- `provider.yaml` : 폴더에 있는 대시보드 JSON을 자동으로 등록. JSON은 9장의 `deploy.sh`가 ConfigMap으로 넣음

#### -B. 적용과 확인

```bash
# Grafana 설치
[kevin@lb k8s-observability]$ kubectl apply -f 1-metrics/5-grafana.yaml

# 파드와 저장소 확인
[kevin@lb k8s-observability]$ kubectl -n monitoring get po,pvc
```

1. 브라우저에서 `http://192.168.0.236:30004`에 접속해 로그인
2. 왼쪽 메뉴 Explore에서 데이터소스 Prometheus 선택
3. 아래 조회문을 넣고 Run query 클릭

```text
sum(kube_node_status_condition{condition="Ready",status="true"})
```

<- 성공 기준 : 결과가 8 (Ready인 노드 수)\
<- 비밀번호는 팀 안에서만 공유하고 문서에는 적지 않음

![Grafana Explore에서 Ready 노드 수가 8로 나온 화면](../images/observability/fig-3-3.png)

그림 3-3. Grafana에서 조회한 Ready 노드 수

### 8) 메트릭 전체 점검

```bash
# 파드, 서비스, 저장소를 한 번에 확인
[kevin@lb k8s-observability]$ kubectl -n monitoring get po,svc,pvc

# Prometheus가 준비됐는지 확인
[kevin@lb k8s-observability]$ curl -s http://192.168.0.236:30003/-/ready

# UP인 수집 대상 개수 확인
[kevin@lb k8s-observability]$ curl -sG http://192.168.0.236:30003/api/v1/query --data-urlencode 'query=count(up == 1)'

# Grafana가 응답하는지 확인
[kevin@lb k8s-observability]$ curl -s http://192.168.0.236:30004/api/health
```

<- 성공 기준 : 파드는 모두 Running, PVC는 모두 Bound, UP 개수는 24

## 4. 로그 (logging)

### 0) 이 장에서 만드는 것

로그는 프로그램이 남긴 기록. 메트릭으로 이상을 발견한 뒤 이유를 찾을 때 확인함. Alloy가 노드마다 로그를 읽어 Loki로 보내고, Grafana에서 조회함

| 만드는 것 | 종류와 개수 | 하는 일 |
| --- | --- | --- |
| Loki | Deployment 1개, PVC 10Gi | 로그를 7일 저장하고 검색 |
| Alloy | DaemonSet 8개 | 노드의 파드 로그와 마스터의 etcd 로그를 수집 |

### 1) Loki

```bash
# Loki YAML 내용 확인
[kevin@lb k8s-observability]$ cat 2-logs/1-loki.yaml
```

```yaml
# 로그를 저장
apiVersion: v1
kind: ConfigMap
metadata:
  name: loki-config
  namespace: logging
data:
  loki.yml: |
    auth_enabled: false
    server:
      http_listen_port: 3100
    common:
      path_prefix: /loki
      replication_factor: 1                # 파드가 1개라서 복제하지 않음
      ring:
        kvstore:
          store: inmemory
      storage:
        filesystem:
          chunks_directory: /loki/chunks
          rules_directory: /loki/rules
    schema_config:
      configs:
      - from: "2024-04-01"
        store: tsdb
        object_store: filesystem
        schema: v13
        index:
          prefix: index_
          period: 24h
    limits_config:   # 7일 뒤 삭제
      retention_period: 168h
    compactor:
      retention_enabled: true
      delete_request_store: filesystem
    analytics:
      reporting_enabled: false
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: loki-data
  namespace: logging
spec:
  storageClassName: local-path
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 10Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: loki
  namespace: logging
spec:
  replicas: 1
  strategy:
    type: Recreate
  selector:
    matchLabels:
      app: loki
  template:
    metadata:
      labels:
        app: loki
    spec:
      containers:
      - name: loki
        image: grafana/loki:3.7.11
        args:
        - "-config.file=/etc/loki/loki.yml"
        ports:
        - containerPort: 3100
        # 이 검사를 통과해야 READY가 1/1이 됨
        readinessProbe:
          httpGet:
            path: /ready
            port: 3100
        # requests: 미리 확보할 양, limits: 넘으면 안 되는 양
        resources:
          requests:
            cpu: 50m
            memory: 256Mi
          limits:
            memory: 1Gi
        # 아래 volumes를 컨테이너의 어느 폴더에 연결할지
        volumeMounts:
        - name: config
          mountPath: /etc/loki
        - name: data
          mountPath: /loki
      # 파드에 붙일 저장소와 설정 파일
      volumes:
      - name: config
        configMap:
          name: loki-config
      - name: data
        persistentVolumeClaim:
          claimName: loki-data
---
apiVersion: v1
kind: Service
metadata:
  name: loki
  namespace: logging
spec:
  selector:
    app: loki
  ports:
  - port: 3100
    targetPort: 3100
```

```bash
# Loki 설치
[kevin@lb k8s-observability]$ kubectl apply -f 2-logs/1-loki.yaml
```

<- 로그를 받는 쪽이므로 Alloy보다 먼저 설치

### 2) Alloy

```bash
# Alloy YAML 내용 확인
[kevin@lb k8s-observability]$ cat 2-logs/2-alloy.yaml
```

```yaml
# 노드마다 1개씩 떠서 로그를 읽어 Loki로 보냄
apiVersion: v1
kind: ServiceAccount
metadata:
  name: alloy
  namespace: logging
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: alloy
rules:                             # 파드 이름과 라벨을 알아내기 위한 조회 권한
- apiGroups:
  - ""
  resources:
  - pods
  verbs:
  - get
  - list
  - watch
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: alloy
# 위에서 만든 권한(ClusterRole)을
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: alloy
# 이 계정(ServiceAccount)에 부여
subjects:
- kind: ServiceAccount
  name: alloy
  namespace: logging
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: alloy-config
  namespace: logging
data:
  config.alloy: |
    // 1. 이 노드에 있는 파드의 로그 파일을 찾음
    discovery.kubernetes "pods" {
      role = "pod"
      selectors {
        role  = "pod"
        field = "spec.nodeName=" + sys.env("NODE_NAME")
      }
    }

    // 찾은 파드의 정보를 라벨로 붙임 (Grafana에서 namespace, app 등으로 검색하려고)
    discovery.relabel "pods" {
      targets = discovery.kubernetes.pods.targets
      rule {
        source_labels = ["__meta_kubernetes_namespace"]
        target_label  = "namespace"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_name"]
        target_label  = "pod"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_container_name"]
        target_label  = "container"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_label_app"]
        target_label  = "app"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_node_name"]
        target_label  = "node"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_uid", "__meta_kubernetes_pod_container_name"]
        separator     = "/"
        target_label  = "__path__"
        replacement   = "/var/log/pods/*$1/*.log"
      }
    }

    // 위에서 만든 경로(__path__)에 있는 로그 파일을 고름
    local.file_match "pods" {
      path_targets = discovery.relabel.pods.output
    }

    // 로그 파일을 읽어서 다음 단계로 넘김
    loki.source.file "pods" {
      targets    = local.file_match.pods.targets
      forward_to = [loki.process.pods.receiver]
    }

    // containerd 로그 형식(CRI)을 풀어서 본문만 남김
    loki.process "pods" {
      stage.cri { }
      forward_to = [loki.write.loki.receiver]
    }

    // 2. etcd는 파드가 아니라서 journald에서 읽음 (마스터에만 있음)
    loki.source.journal "etcd" {
      matches    = "_SYSTEMD_UNIT=etcd.service"
      labels     = {app = "etcd", node = sys.env("NODE_NAME")}
      forward_to = [loki.write.loki.receiver]
    }

    // 3. Loki로 보냄
    loki.write "loki" {
      endpoint {
        url = "http://loki.logging:3100/loki/api/v1/push"
      }
    }
---
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: alloy
  namespace: logging
spec:
  selector:
    matchLabels:
      app: alloy
  template:
    metadata:
      labels:
        app: alloy
    spec:
      serviceAccountName: alloy
      tolerations:                 # 마스터에도 떠야 etcd 로그를 읽음
      - key: node-role.kubernetes.io/control-plane
        operator: Exists
        effect: NoSchedule
      containers:
      - name: alloy
        image: grafana/alloy:v1.23.0
        args:
        - run
        - /etc/alloy/config.alloy
        - --storage.path=/tmp/alloy
        - --disable-reporting
        env:
        - name: NODE_NAME
          valueFrom:
            fieldRef:
              fieldPath: spec.nodeName
        # requests: 미리 확보할 양, limits: 넘으면 안 되는 양
        resources:
          requests:
            cpu: 50m
            memory: 128Mi
          limits:
            memory: 384Mi
        # 아래 volumes를 컨테이너의 어느 폴더에 연결할지
        volumeMounts:
        - name: config
          mountPath: /etc/alloy
        - name: varlog
          mountPath: /var/log
          readOnly: true
        - name: runlog
          mountPath: /run/log
          readOnly: true
        # 이 파일이 없으면 오류 없이 etcd 로그만 빠짐
        - name: machineid
          mountPath: /etc/machine-id
          readOnly: true
      # 파드에 붙일 저장소와 설정 파일
      volumes:
      - name: config
        configMap:
          name: alloy-config
      - name: varlog
        hostPath:
          path: /var/log
      - name: runlog
        hostPath:
          path: /run/log
      - name: machineid
        hostPath:
          path: /etc/machine-id
          type: File
```

<- 읽는 법 : Loki와 Alloy의 핵심 설정과 그 이유

| 핵심 설정 | 이유 |
| --- | --- |
| Alloy를 DaemonSet으로 배포 | 로그 파일이 노드마다 있어서 노드마다 1개가 필요 |
| `tolerations` | etcd 로그가 마스터에만 있어서 마스터에도 띄움 |
| `hostPath: /var/log` | 노드에 저장된 파드 로그 파일을 읽음 |
| `loki.source.journal` | 이번 클러스터의 etcd는 파드가 아니라 마스터에서 직접 실행되어, 로그가 journald에 쌓임 |
| `hostPath: /etc/machine-id` | journald 로그를 읽으려면 노드의 machine-id가 필요 |
| Loki 보관 기간 168시간 | 7일이 지난 로그는 지워서 디스크 절약 |

```bash
# Alloy 설치
[kevin@lb k8s-observability]$ kubectl apply -f 2-logs/2-alloy.yaml

# 노드마다 1개씩 떴는지, 저장소가 붙었는지 확인
[kevin@lb k8s-observability]$ kubectl -n logging get po,pvc -o wide
```

```text
NAME                        READY   STATUS    RESTARTS   AGE   IP               NODE
pod/alloy-64c4n             1/1     Running   0          40s   10.233.83.3      worker3
pod/alloy-7hnsk             1/1     Running   0          40s   10.233.125.5     worker2
pod/alloy-cvnzj             1/1     Running   0          40s   10.233.106.66    worker5
pod/alloy-dn4gp             1/1     Running   0          40s   10.233.72.1      master3
pod/alloy-gmj9f             1/1     Running   0          40s   10.233.105.134   worker1
pod/alloy-htr29             1/1     Running   0          40s   10.233.116.1     master2
pod/alloy-r4b9s             1/1     Running   0          40s   10.233.104.65    master1
pod/alloy-zfv2t             1/1     Running   0          40s   10.233.97.5      worker4
pod/loki-6db6bb8d9c-thgrd   0/1     Running   0          44s   10.233.83.4      worker3

NAME                              STATUS   VOLUME                                     CAPACITY   STORAGECLASS
persistentvolumeclaim/loki-data   Bound    pvc-ec98dc72-28c7-4250-94f4-447813f477d2   10Gi       local-path
```

<- 성공 기준 : alloy 8개가 Running, `loki-data`가 Bound\
<- Loki의 `0/1`은 아직 준비 중이라는 뜻. 잠시 뒤 Grafana에서 조회됨

### 3) Grafana에서 로그 확인

1. Grafana 왼쪽 메뉴 Explore에서 데이터소스 Loki 선택
2. 아래 조회문을 하나씩 넣고 Run query 클릭

```text
# monitoring 네임스페이스의 파드 로그
{namespace="monitoring"}

# 마스터의 etcd 로그
{app="etcd"}
```

<- 성공 기준 : 두 조회문 모두 로그가 나옴\
<- etcd 로그만 안 나오면 7장 (3) 참고

![Grafana에서 monitoring 네임스페이스의 로그를 조회한 화면](../images/observability/fig-4-1.png)

그림 4-1. monitoring 네임스페이스의 파드 로그

![Grafana에서 etcd 로그를 조회한 화면](../images/observability/fig-4-2.png)

그림 4-2. 마스터의 etcd 로그

### 4) 로그 전체 점검

```bash
# alloy 8개와 loki 1개가 모두 1/1 Running인지 확인
[kevin@lb k8s-observability]$ kubectl -n logging get po -o wide
```

```text
# Explore → Loki : 마스터 3대의 etcd 로그가 모두 들어오는지 확인
sum by (node) (count_over_time({app="etcd"}[1h]))
```

<- 성공 기준 : master1, master2, master3 세 줄이 나옴

## 5. 트레이스와 테스트 앱 (tracing, app)

### 0) 이 장에서 만드는 것

트레이스는 요청 하나가 지나간 구간과 걸린 시간의 기록. 여러 앱을 거치는 요청에서 느린 구간을 찾을 때 확인함. 확인 대상으로는 12월 8일 수업의 nginx API gateway 실습을 쿠버네티스로 옮겨 사용함

| 만드는 것 | 종류와 개수 | 하는 일 |
| --- | --- | --- |
| Tempo | Deployment 1개, PVC 5Gi | 트레이스를 72시간 저장 |
| nginx | Deployment 2개, LoadBalancer 192.168.0.230 | 요청을 받아 api1, api2, api3로 전달 |
| api1 | Deployment 3개 | Flask 앱. 배포와 롤백 시연 대상 |
| api2, api3 | Deployment 각 1개 | Flask 앱. api3는 `/chain`에서 일부러 1초 느림 |

```text
/       nginx → api1, api2, api3 (번갈아)
/chain  nginx → api1 → api2 → api3 (api3가 일부러 1초 느림)
```

### 1) Tempo

```bash
# Tempo YAML 내용 확인
[kevin@lb k8s-observability]$ cat 3-traces/tempo.yaml
```

```yaml
# 트레이스(요청 하나가 지나간 구간과 시간)를 저장
apiVersion: v1
kind: ConfigMap
metadata:
  name: tempo-config
  namespace: tracing
data:
  tempo.yml: |
    server:
      http_listen_port: 3200
    distributor:
      receivers:
        otlp:
          protocols:
            http:   # 앱이 여기로 보냄
              endpoint: "0.0.0.0:4318"
    storage:
      trace:
        backend: local
        local:
          path: /var/tempo/traces
        wal:
          path: /var/tempo/wal
    backend_worker:
      compaction:   # 3일 뒤 삭제
        block_retention: 72h
    usage_report:
      reporting_enabled: false
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: tempo-data
  namespace: tracing
spec:
  storageClassName: local-path
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 5Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: tempo
  namespace: tracing
spec:
  replicas: 1
  strategy:
    type: Recreate
  selector:
    matchLabels:
      app: tempo
  template:
    metadata:
      labels:
        app: tempo
    spec:
      containers:
      - name: tempo
        image: grafana/tempo:3.1.2
        args:
        - "-config.file=/etc/tempo/tempo.yml"
        ports:
        - containerPort: 3200
        - containerPort: 4318
        # 이 검사를 통과해야 READY가 1/1이 됨
        readinessProbe:
          httpGet:
            path: /ready
            port: 3200
        # requests: 미리 확보할 양, limits: 넘으면 안 되는 양
        resources:
          requests:
            cpu: 50m
            memory: 256Mi
          limits:
            memory: 1Gi
        # 아래 volumes를 컨테이너의 어느 폴더에 연결할지
        volumeMounts:
        - name: config
          mountPath: /etc/tempo
        - name: data
          mountPath: /var/tempo
      # 파드에 붙일 저장소와 설정 파일
      volumes:
      - name: config
        configMap:
          name: tempo-config
      - name: data
        persistentVolumeClaim:
          claimName: tempo-data
---
apiVersion: v1
kind: Service
metadata:
  name: tempo
  namespace: tracing
spec:
  selector:
    app: tempo
  ports:
  - name: http
    port: 3200
    targetPort: 3200
  - name: otlp
    port: 4318
    targetPort: 4318
```

```bash
# Tempo 설치
[kevin@lb k8s-observability]$ kubectl apply -f 3-traces/tempo.yaml

# 파드와 저장소 확인
[kevin@lb k8s-observability]$ kubectl -n tracing get po,pvc
```

<- 4318은 앱이 트레이스를 보내는 포트, 3200은 Grafana가 조회하는 포트\
<- 성공 기준 : 파드는 `1/1 Running`, PVC는 `Bound`

### 2) 테스트 앱 코드

- `/`는 수업과 같고, `/chain`은 트레이스를 보려고 추가함

| 파일 | 수업 때와 달라진 점 | 이유 |
| --- | --- | --- |
| `app.py` | `/chain` 주소와 로그 한 줄 추가 | 요청이 여러 구간을 지나야 트레이스로 볼 것이 생김 |
| `requirements.txt` | `requests`와 OpenTelemetry 추가 | 다른 API를 호출하고 트레이스를 보냄 |
| `Dockerfile` | 실행 명령 앞에 `opentelemetry-instrument` 추가 | 코드를 고치지 않고 트레이스가 자동으로 기록됨 |
| `Dockerfile` | Python 3.8 → 3.13 | 3.8은 지원 종료 |
| `docker-compose.yaml` | Deployment, Service, ConfigMap으로 변경 | 쿠버네티스에 배포하기 위해 |

`app1/app.py`

```python
from flask import Flask, jsonify
import requests

app = Flask(__name__)

@app.route('/')
def home():
    app.logger.info("API 1 호출")
    return jsonify(message="Hello from API 1!")

# 추가: api1 -> api2 -> api3 순서로 호출 (트레이스 확인용)
@app.route('/chain')
def chain():
    app.logger.info("API 1 -> API 2 호출")
    r = requests.get('http://api2:5002/chain', timeout=5)
    r.raise_for_status()
    return jsonify(message="API 1", next=r.json())

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5001)
```

`app2/app.py`

```python
from flask import Flask, jsonify
import requests

app = Flask(__name__)

@app.route('/')
def home():
    app.logger.info("API 2 호출")
    return jsonify(message="Hello from API 2!")

# 추가: api3를 호출
@app.route('/chain')
def chain():
    app.logger.info("API 2 -> API 3 호출")
    r = requests.get('http://api3:5003/chain', timeout=5)
    r.raise_for_status()
    return jsonify(message="API 2", next=r.json())

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5002)
```

`app3/app.py`

```python
from flask import Flask, jsonify
import time

app = Flask(__name__)

@app.route('/')
def home():
    app.logger.info("API 3 호출")
    return jsonify(message="Hello from API 3!")

# 추가: 일부러 1초 느리게 (트레이스에서 느린 곳 찾기용)
@app.route('/chain')
def chain():
    app.logger.warning("API 3 느린 작업 1초")
    time.sleep(1)
    return jsonify(message="API 3")

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5003)
```

`app1/Dockerfile` (app2와 app3는 포트만 5002, 5003으로 다름)

```docker
FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
EXPOSE 5001
CMD ["opentelemetry-instrument", "python", "app.py"]
```

`requirements.txt` (세 앱 공통)

```text
Flask==3.1.3
requests==2.34.2
opentelemetry-distro==0.67b2
opentelemetry-exporter-otlp-proto-http==1.46.2
opentelemetry-instrumentation-flask==0.67b2
opentelemetry-instrumentation-requests==0.67b2
opentelemetry-instrumentation-logging==0.67b2
```

### 3) 이미지 만들기 (수업용 VM)

- lb에는 Docker가 없고 메모리가 2GB라서, Docker가 있는 수업용 VM에서 만들어 Docker Hub에 올림

```bash
# 내 PC의 PowerShell에서 수업용 VM으로 보내기
PS> scp $HOME\Downloads\observability.zip kevin@192.168.56.100:~

# 압축을 풀고 앱 폴더로 이동
[kevin@k8s-master ~]$ unzip -o observability.zip && cd k8s-observability/4-app

# 이미지 3개 만들기
[kevin@k8s-master 4-app]$ docker build -t jyk021005/api1:1.0 app1
[kevin@k8s-master 4-app]$ docker build -t jyk021005/api2:1.0 app2
[kevin@k8s-master 4-app]$ docker build -t jyk021005/api3:1.0 app3
 => CACHED [2/5] WORKDIR /app
 => CACHED [3/5] COPY requirements.txt .
 => CACHED [4/5] RUN pip install --no-cache-dir -r requirements.txt

# Docker Hub 로그인 (비밀번호는 실행 중에 입력)
[kevin@k8s-master 4-app]$ docker login -u jyk021005

# 이미지 올리기
[kevin@k8s-master 4-app]$ docker push jyk021005/api1:1.0
[kevin@k8s-master 4-app]$ docker push jyk021005/api2:1.0
[kevin@k8s-master 4-app]$ docker push jyk021005/api3:1.0
```

<- 빌드 시간은 api1 15.1초, api2 1.1초, api3 0.7초\
<- `requirements.txt`까지의 레이어가 세 앱 모두 같아서 두 번째부터는 캐시를 사용함. 그래서 `requirements.txt`를 앱 코드보다 먼저 복사

### 4) 배포

```bash
# 테스트 앱 YAML 내용 확인
[kevin@lb k8s-observability]$ cat 4-app/app.yaml
```

```yaml
# 12/8 nginx API gateway 실습을 쿠버네티스로 옮긴 것
#   nginx -> api1, api2, api3 (Flask)
apiVersion: v1
kind: ConfigMap
metadata:
  name: nginx-conf
  namespace: app
data:
  nginx.conf: |
    events {
        worker_connections  1024;
    }

    http {
        upstream apis {
            server api1:5001;
            server api2:5002;
            server api3:5003;
        }

        server {
            listen 80;

            location / {
                proxy_pass http://apis;
            }
            # 추가: /chain은 항상 api1부터 시작
            location /chain {
                proxy_pass http://api1:5001;
            }
        }
    }
---
apiVersion: v1
kind: Service
metadata:
  name: api1
  namespace: app
spec:
  selector:
    app: api1
  ports:
  - port: 5001
    targetPort: 5001
---
apiVersion: v1
kind: Service
metadata:
  name: api2
  namespace: app
spec:
  selector:
    app: api2
  ports:
  - port: 5002
    targetPort: 5002
---
apiVersion: v1
kind: Service
metadata:
  name: api3
  namespace: app
spec:
  selector:
    app: api3
  ports:
  - port: 5003
    targetPort: 5003
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api1
  namespace: app
spec:
  replicas: 3
  selector:
    matchLabels:
      app: api1
  template:
    metadata:
      labels:
        app: api1
    spec:
      containers:
      - name: api1
        image: jyk021005/api1:1.0
        ports:
        - containerPort: 5001
        env:                       # 트레이스를 Tempo로 보내는 설정
        - name: OTEL_SERVICE_NAME
          value: api1
        - name: OTEL_EXPORTER_OTLP_ENDPOINT
          value: "http://tempo.tracing:4318"
        - name: OTEL_EXPORTER_OTLP_PROTOCOL
          value: http/protobuf
        - name: OTEL_METRICS_EXPORTER
          value: none
        - name: OTEL_LOGS_EXPORTER
          value: none
        - name: OTEL_PYTHON_LOG_CORRELATION   # 로그에 trace_id 넣기
          value: "true"
        # 이 검사를 통과해야 READY가 1/1이 됨
        readinessProbe:
          tcpSocket:
            port: 5001
          periodSeconds: 5
        # requests: 미리 확보할 양, limits: 넘으면 안 되는 양
        resources:
          requests:
            cpu: 50m
            memory: 96Mi
          limits:
            memory: 256Mi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api2
  namespace: app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: api2
  template:
    metadata:
      labels:
        app: api2
    spec:
      containers:
      - name: api2
        image: jyk021005/api2:1.0
        ports:
        - containerPort: 5002
        env:                       # 트레이스를 Tempo로 보내는 설정
        - name: OTEL_SERVICE_NAME
          value: api2
        - name: OTEL_EXPORTER_OTLP_ENDPOINT
          value: "http://tempo.tracing:4318"
        - name: OTEL_EXPORTER_OTLP_PROTOCOL
          value: http/protobuf
        - name: OTEL_METRICS_EXPORTER
          value: none
        - name: OTEL_LOGS_EXPORTER
          value: none
        - name: OTEL_PYTHON_LOG_CORRELATION   # 로그에 trace_id 넣기
          value: "true"
        readinessProbe:
          tcpSocket:
            port: 5002
          periodSeconds: 5
        resources:
          requests:
            cpu: 50m
            memory: 96Mi
          limits:
            memory: 256Mi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api3
  namespace: app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: api3
  template:
    metadata:
      labels:
        app: api3
    spec:
      containers:
      - name: api3
        image: jyk021005/api3:1.0
        ports:
        - containerPort: 5003
        env:                       # 트레이스를 Tempo로 보내는 설정
        - name: OTEL_SERVICE_NAME
          value: api3
        - name: OTEL_EXPORTER_OTLP_ENDPOINT
          value: "http://tempo.tracing:4318"
        - name: OTEL_EXPORTER_OTLP_PROTOCOL
          value: http/protobuf
        - name: OTEL_METRICS_EXPORTER
          value: none
        - name: OTEL_LOGS_EXPORTER
          value: none
        - name: OTEL_PYTHON_LOG_CORRELATION   # 로그에 trace_id 넣기
          value: "true"
        readinessProbe:
          tcpSocket:
            port: 5003
          periodSeconds: 5
        resources:
          requests:
            cpu: 50m
            memory: 96Mi
          limits:
            memory: 256Mi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx
  namespace: app
spec:
  replicas: 2
  selector:
    matchLabels:
      app: nginx
  template:
    metadata:
      labels:
        app: nginx
    spec:
      containers:
      - name: nginx
        image: nginx:1.31.1-alpine
        ports:
        - containerPort: 80
        readinessProbe:
          tcpSocket:
            port: 80
          periodSeconds: 5
        resources:
          requests:
            cpu: 20m
            memory: 32Mi
          limits:
            memory: 128Mi
        # 아래 volumes를 컨테이너의 어느 폴더에 연결할지
        volumeMounts:
        - name: conf
          mountPath: /etc/nginx/nginx.conf
          subPath: nginx.conf
      # 파드에 붙일 저장소와 설정 파일
      volumes:
      - name: conf
        configMap:
          name: nginx-conf
---
apiVersion: v1
kind: Service
metadata:
  name: nginx
  namespace: app
spec:
  type: LoadBalancer               # MetalLB가 외부 IP 192.168.0.230을 부여
  selector:
    app: nginx
  ports:
  - port: 80
    targetPort: 80
    nodePort: 30080                # 노드 IP로도 접속할 수 있게 유지
```

```bash
# 테스트 앱 배포
[kevin@lb k8s-observability]$ kubectl apply -f 4-app/app.yaml

# 파드와 서비스 확인 (아래는 서비스 부분)
[kevin@lb k8s-observability]$ kubectl -n app get po,svc -o wide
NAME            TYPE           CLUSTER-IP      EXTERNAL-IP     PORT(S)
service/api1    ClusterIP      10.233.29.186   <none>          5001/TCP
service/api2    ClusterIP      10.233.10.34    <none>          5002/TCP
service/api3    ClusterIP      10.233.27.189   <none>          5003/TCP
service/nginx   LoadBalancer   10.233.42.219   192.168.0.230   80:30080/TCP
```

<- 성공 기준 : 파드 7개(nginx 2, api1 3, api2 1, api3 1)가 모두 Running\
<- LoadBalancer를 쓴 이유 : MetalLB가 준 외부 IP로 포트 번호 없이 접속하기 위해. NodePort 30080도 함께 열려 노드 IP로도 접속 가능\
<- api1을 3개로 둔 이유 : 새 버전 배포가 실패해도 기존 파드가 계속 응답하는 것을 보여 주려고

### 5) 요청 보내기

```bash
# 요청을 0.5초마다 보내는 스크립트 확인
[kevin@lb k8s-observability]$ cat 4-app/load.sh
```

```bash
#!/bin/bash
# 요청을 계속 보냄. 멈추려면 Ctrl+C.   예: ./load.sh http://192.168.0.230
n=0
while true; do
  n=$((n + 1)); path=/; [ $((n % 10)) = 0 ] && path=/chain
  echo "$(date +%T) $path $(curl -s -m 10 "$1$path" || echo 실패)"
  sleep 0.5
done
```

```bash
# 요청을 계속 보내기 (멈추려면 Ctrl+C)
[kevin@lb k8s-observability]$ ./4-app/load.sh http://192.168.0.236:30080
22:55:53 / {"message":"Hello from API 1!"}
22:55:53 / {"message":"Hello from API 2!"}
22:55:54 / {"message":"Hello from API 3!"}
22:55:57 /chain {"message":"API 1","next":{"message":"API 2","next":{"message":"API 3"}}}
```

<- 성공 기준 : `/`는 API 1, 2, 3이 번갈아 응답하고, `/chain`은 API 1, 2, 3이 한 줄에 모두 나옴\
<- 10번 중 1번은 `/chain`으로 보냄

### 6) 외부 IP와 로드밸런싱 확인

```bash
# MetalLB가 외부 IP를 주었는지 확인
[kevin@lb k8s-observability]$ kubectl -n app get svc nginx
NAME    TYPE           CLUSTER-IP      EXTERNAL-IP     PORT(S)        AGE
nginx   LoadBalancer   10.233.42.219   192.168.0.230   80:30080/TCP   96m

# 창 1 : 외부 IP로 요청을 계속 보내기
[kevin@lb k8s-observability]$ ./4-app/load.sh http://192.168.0.230

# 창 2 : 어느 nginx 파드가 요청을 받았는지 확인
[kevin@lb k8s-observability]$ kubectl -n app logs -f -l app=nginx --prefix --tail=5
[pod/nginx-877fc8855-9nz9n/nginx] 192.168.0.30 - - [28/Dec/2026:15:34:10 +0000] "GET /chain HTTP/1.1" 200 74 "-" "curl/8.5.0"
[pod/nginx-877fc8855-xwkmq/nginx] 10.233.106.64 - - [28/Dec/2026:15:34:10 +0000] "GET / HTTP/1.1" 200 32 "-" "curl/8.5.0"
[pod/nginx-877fc8855-9nz9n/nginx] 192.168.0.30 - - [28/Dec/2026:15:34:11 +0000] "GET / HTTP/1.1" 200 32 "-" "curl/8.5.0"
[pod/nginx-877fc8855-xwkmq/nginx] 10.233.106.64 - - [28/Dec/2026:15:34:11 +0000] "GET / HTTP/1.1" 200 32 "-" "curl/8.5.0"

# 외부 IP를 대표로 받는 노드 확인
[kevin@lb k8s-observability]$ kubectl -n app describe svc nginx
```

<- 성공 기준 : `EXTERNAL-IP`가 192.168.0.230이고, 로그 앞의 파드 이름이 두 가지로 섞여 나옴\
<- `<pending>`이면 다른 LoadBalancer 서비스가 외부 IP를 쓰고 있는 것

| 단계 | 하는 일 |
| --- | --- |
| MetalLB (L2 방식) | 외부 IP를 주고, 노드 한 대가 대표로 요청을 받음 |
| Service | 요청을 nginx 파드 2개로 나눔 |
| nginx | 요청을 api1, api2, api3로 나눔 |

<- 로그의 접속 주소 192.168.0.30은 worker5. 이때는 worker5가 외부 IP를 대표로 받은 것으로 보임\
<- 로그 시각은 UTC라서 한국 시각보다 9시간 늦게 표시됨

### 7) 트레이스에서 느린 구간 찾기

1. Grafana 왼쪽 메뉴 Explore에서 데이터소스 Tempo 선택
2. TraceQL에 아래 조회문을 넣고 Run query 클릭
3. 목록의 Trace ID를 눌러 구간별 시간 확인

```text
{resource.service.name="api1" && duration > 1s}
```

![Tempo에서 1초 넘게 걸린 요청을 조회한 화면](../images/observability/fig-5-1.png)

그림 5-1. 1초 넘게 걸린 요청 목록

![api1, api2, api3의 구간별 시간을 보여 주는 트레이스 화면](../images/observability/fig-5-2.png)

그림 5-2. `/chain` 요청의 구간별 시간

<- 결과 : `/chain` 요청 하나가 1.03초 걸렸고, 그중 1초를 api3가 사용함. api1과 api2는 응답을 기다렸을 뿐임\
<- 그림에서 api3가 api1보다 조금 먼저 시작한 것처럼 보이는 것은 노드끼리 시계가 약간 다르기 때문으로 보임

### 8) 트레이스와 앱 전체 점검

```bash
# Tempo와 앱 파드가 모두 Running인지 확인
[kevin@lb k8s-observability]$ kubectl -n tracing get po,pvc
[kevin@lb k8s-observability]$ kubectl -n app get po -o wide

# 앱이 응답하는지 확인
[kevin@lb k8s-observability]$ curl http://192.168.0.230/
[kevin@lb k8s-observability]$ curl http://192.168.0.230/chain
```

<- 성공 기준 : `/`는 바로, `/chain`은 약 1초 뒤에 응답

## 6. 대시보드와 경보

### 0) 이 장에서 만드는 것

- 클러스터 상태(`dashboard.json`) : 구축과 배포가 정상인지 답하는 화면. 패널 9개
- 자원 사용량(`dashboard-resources.json`) : 어디가 자원을 많이 쓰고, 파드를 더 띄울 여유가 있는지 답하는 화면. 패널 5개
- 두 화면에 같은 태그 `team3`을 달아 위쪽 버튼으로 오갈 수 있음

### 1) 대시보드 불러오기

1. Grafana 왼쪽 메뉴 Dashboards에서 New → Import 클릭
2. `dashboard.json` 파일을 올리고 Import 클릭
3. 같은 방법으로 `dashboard-resources.json`을 불러옴

<- 같은 대시보드가 이미 있으면 덮어씀. 화면에서 직접 고친 내용은 사라지므로 먼저 JSON으로 내보내야 함

<- `deploy.sh`로 설치하면 대시보드 2개가 자동으로 등록되어 이 단계가 필요 없음

### 2) 클러스터 상태 화면

| 패널 | 확인하는 것 | 조회문 |
| --- | --- | --- |
| 노드 (응답) | node-exporter가 응답하는 노드 8대. 빨리 바뀜 | `count(up{job="node-exporter"} == 1) or vector(0)` |
| 노드 (Ready) | 쿠버네티스가 Ready로 판정한 노드 8대 | `sum(kube_node_status_condition{condition="Ready",status="true"})` |
| API 서버 | 응답하는 API 서버 3대 | `count(up{job="apiserver"} == 1) or vector(0)` |
| etcd 멤버 | 응답하는 etcd 3개 | `count(up{job="kube-etcd"} == 1) or vector(0)` |
| 앱 버전별 정상 파드 | 배포가 진행되는지 | `kube_pod_container_info`와 `kube_pod_status_ready`를 묶어 이미지 버전별로 합계 |
| 문제 파드 | 실행되지 못한 파드와 이유 | `kube_pod_container_status_waiting_reason`, `kube_pod_status_unschedulable` |
| etcd 리더 | 리더가 어느 마스터인지 | `etcd_server_is_leader{job="kube-etcd"}` |
| 노드 CPU·메모리 | 자원이 부족한 노드 | `node_cpu_seconds_total`, `node_memory_MemAvailable_bytes` |
| 로그 | 앱 로그와 etcd 경고 | `{namespace="app", app=~"api.*"}`, `{app="etcd"}` |
| 트레이스 | 최근 `/chain` 요청 | `{resource.service.name="api1" && name="GET /chain"} with (most_recent=true)` |

![클러스터 상태 대시보드. 노드 응답 8/8, Ready 8/8, API 서버 3/3, etcd 3/3](../images/observability/fig-6-1.png)

그림 6-1. 클러스터 상태 화면 (12월 30일 14시 24분. master3을 껐다 켠 뒤라 리더가 master3에서 master1로 바뀐 기록이 보임)

<- 성공 기준 : 노드 응답과 Ready 모두 8 / 8, API 서버 3 / 3, etcd 3 / 3, 문제 파드 없음\
<- 쿠버네티스는 노드의 답이 없어도 40초를 기다린 뒤 NotReady로 판정. 그래서 먼저 바뀌는 응답을 Ready 옆에 함께 둠\
<- 응답만 줄면 node-exporter만 멈춘 것일 수 있고, 둘 다 줄면 노드가 꺼진 것\
<- 화면은 5초마다 새로고침됨\
<- 로그와 트레이스는 `trace_id`로 이어짐. 로그에서 `WARN api3 느린 작업 1초`를 찾고 같은 `trace_id`의 트레이스를 열면 느린 구간이 api3라는 것까지 확인됨

### 3) 자원 사용량 화면

- 수업에서 사용한 Grafana 대시보드 15661을 참고해 필요한 패널 5개만 새로 구성함
- 컨테이너별 사용량이 필요해서 Prometheus 설정에 `cadvisor` 수집을 추가하고 다시 시작함. 3장의 YAML은 이 설정까지 들어간 최종본

```bash
# cadvisor 수집이 들어간 설정 적용
[kevin@lb k8s-observability]$ kubectl apply -f 1-metrics/3-prometheus-config.yaml

# kubelet 지표를 읽는 권한(nodes/metrics) 적용
[kevin@lb k8s-observability]$ kubectl apply -f 1-metrics/4-prometheus.yaml

# 바뀐 설정을 읽도록 다시 시작
[kevin@lb k8s-observability]$ kubectl -n monitoring rollout restart deploy/prometheus
```

<- ConfigMap만 바꾸면 Prometheus가 스스로 다시 읽지 않음. 설정을 바꾼 뒤에는 반드시 `rollout restart`

| 패널 | 필요한 이유 |
| --- | --- |
| 노드별 예약량과 실제 사용량 | 예약이 100%에 가까운 노드에는 파드를 더 띄울 수 없음 |
| 네임스페이스별 사용량 | 관제 도구가 자원을 얼마나 쓰는지 확인 |
| 파드 메모리 (한도 대비) | 메모리 부족으로 종료되기 전에 발견 |
| 앱 파드 네트워크 | 요청이 어느 파드로 몰리는지 확인 |
| 파드 재시작 | 비정상적으로 늘어나는 파드를 찾음 |

![노드별, 네임스페이스별 자원 사용량 대시보드](../images/observability/fig-6-2.png)

그림 6-2. 자원 사용량 화면

- 12월 30일 14시 24분 화면에서 읽은 값 (`load.sh`로 요청을 보내는 중)

| 항목 | 값 | 의미 |
| --- | --- | --- |
| 관제 도구의 메모리 | 약 1.9GB (logging 1.2GiB, monitoring 634MiB, tracing 62MiB) | 노드 8대 메모리 합계 42GB의 5% 미만 |
| 관제 도구의 CPU | 약 0.14코어 | 전체 16코어의 1% 미만 |
| worker의 CPU 예약 | 30\~44% | 서비스를 더 배포할 여유 있음 |
| worker의 메모리 예약 | 12\~18% | 서비스를 더 배포할 여유 있음 |
| Alloy의 메모리 | 한도(384Mi)의 73\~76% (높은 순 3개) | 한도를 넘으면 다시 시작되므로 계속 지켜봄 |

### 4) 경보 확인

1. 브라우저에서 `http://192.168.0.236:30003`에 접속해 위쪽 메뉴 Alerts 선택
2. 노드응답없음, 노드꺼짐, etcd멤버감소, 디스크부족 규칙 4개가 보이는지 확인

<- 성공 기준 : 평소에는 4개 모두 Inactive\
<- 조건이 맞으면 Pending, 지속 시간을 넘기면 Firing으로 바뀜\
<- 지금은 Prometheus 화면에서만 확인. Slack 같은 외부 알림은 연결하지 않음

## 7. 트러블슈팅 기록

### 1) 설치하면서 겪은 문제 요약

| 증상 | 원인 | 해결 |
| --- | --- | --- |
| lb에서 `unzip`이 실행되지 않음 | 패키지가 설치되지 않았음 | `sudo apt install unzip` |
| lb에서 `docker`가 실행되지 않음 | lb에는 Docker가 없음 | 수업용 VM에서 이미지를 만들고 Docker Hub에 올림 |
| 수업용 VM에서 `cannot find or open observability.zip` | 다른 폴더(`~/LABs/label-n`)에서 실행함 | `cd`로 홈 폴더에 이동한 뒤 다시 실행 |
| Prometheus 파드와 PVC가 `Pending` | `WaitForFirstConsumer` 방식이라 파드가 배치될 노드가 정해진 뒤에 PV가 만들어짐 | 정상 동작. 32초 뒤 `Bound`와 `Running`으로 바뀜 |
| 테스트 앱의 첫 요청 10건 실패 | 이미지를 받는 중이라 파드가 준비되지 않았음 | 약 6초 뒤부터 정상 응답 |
| 테스트 앱이 외부 IP `.230`을 가져가는 설정 | 외부 IP가 하나인데 nginx 배포 시연도 사용함 | 처음에는 `NodePort`로 열었고, 팀에서 외부 IP를 쓰기로 정한 뒤 `LoadBalancer`로 변경 |
| 대시보드의 etcd 리더 패널이 `-∞+`로 표시됨 | 색상 방식이 임계값 기준이라 값 대신 구간 이름이 나옴 | 색상 방식을 바꿔 리더, 팔로워로 표시 |
| 마스터를 꺼도 노드 숫자가 40초 넘게 그대로임 | 쿠버네티스가 노드의 답을 40초 기다린 뒤 NotReady로 판정함 | 수집 간격을 5초로 줄이고, 먼저 바뀌는 응답 숫자를 Ready 옆에 추가 |
| 마스터 1대를 끄면 API 서버가 1 / 3과 2 / 3을 오감 | 살아 있는 API 서버가 꺼진 etcd를 기다리느라 늦게 답함 | etcd에 묻지 않는 `/metrics/slis`로 주소 변경 |

### 2) 자세한 기록

#### (1) etcd 디스크 쓰기가 느려짐 (관제로 발견)

- 증상 : `{app="etcd"}`를 조회하니 22시 29분 한 구간에 warning이 76건 나옴. 같은 시간대에 읽기 요청 하나가 408ms 걸렸고, 그중 345ms가 `agreement among raft nodes`, 즉 etcd끼리 확인하는 시간이었음
- 확인 : etcd가 디스크에 쓰는 시간(p99)과 리더 변경 횟수를 Explore에서 조회
- 영향 : 리더 변경 횟수가 늘지 않음. 느려졌지만 리더가 바뀌지는 않음
- 원인 : 아직 확정하지 못함. 22시 28분은 Alloy를 노드 8대에 설치한 시각과 겹침. master2는 그 전에도 느렸는데, 같은 PC에서 lb와 Harbor가 디스크를 함께 쓰는 것이 이유일 수 있음

```text
histogram_quantile(0.99, rate(etcd_disk_wal_fsync_duration_seconds_bucket[5m]))
etcd_server_leader_changes_seen_total
```

| 마스터 | 평소 | 22시 28분 이후 |
| --- | --- | --- |
| master1 | 약 0.004초 | 약 0.03초 |
| master3 | 약 0.004초 | 약 0.05초 |
| master2 | 0.01\~0.04초 | 약 0.11초 |

![22시 28분에 etcd 디스크 쓰기 시간이 증가한 그래프](../images/observability/fig-7-1.png)

그림 7-1. etcd 디스크 쓰기 시간 (p99)

![etcd 리더 변경 횟수가 일정한 그래프](../images/observability/fig-7-2.png)

그림 7-2. etcd 리더 변경 횟수

<- 권장 값은 p99 0.01초 아래. etcd는 디스크에 쓴 뒤에 응답하므로 디스크가 느리면 클러스터 전체가 느려질 수 있음

#### (2) Prometheus 파드와 PVC가 Pending

- 증상 : 설치 직후 파드와 PVC가 모두 `Pending`
- 원인 : `local-path`는 `WaitForFirstConsumer` 방식이라 파드가 배치될 노드가 정해진 뒤에 PV를 만듦
- 해결 : 정상 동작이라 기다렸고, 32초 뒤 `Bound`와 `Running`으로 바뀜

```bash
# 계속 Pending이면 Events에서 이유 확인
[kevin@lb k8s-observability]$ kubectl -n monitoring describe pvc prometheus-data

# StorageClass가 있는지 확인
[kevin@lb k8s-observability]$ kubectl get storageclass
```

#### (3) 오류 없이 etcd 로그만 수집되지 않음 (시험용 클러스터)

- 증상 : 팀 클러스터에 설치하기 전, 노드 1대짜리 시험용 클러스터에서 파드 로그는 나오는데 `{app="etcd"}`만 비어 있음. 오류 메시지는 없음
- 원인 : etcd 로그는 journald에 쌓이고, journald 로그는 `/etc/machine-id` 값으로 위치를 찾음. Alloy 컨테이너에는 노드의 이 파일이 없었음
- 해결 : 노드의 `/etc/machine-id`를 `hostPath`로 연결함. 팀 클러스터에는 처음부터 이 설정을 넣어 설치함

```bash
# Alloy YAML에 machine-id 연결이 있는지 확인 (두 줄이 나와야 함)
[kevin@lb k8s-observability]$ grep -n "name: machineid" 2-logs/2-alloy.yaml
```

<- 오류가 없어도 로그가 들어오는지 직접 조회해서 확인해야 함

#### (4) 대시보드의 etcd 리더 패널이 `-∞+`로 표시됨

- 증상 : 리더와 팔로워 대신 `-∞+`가 나옴
- 원인 : 패널의 색상 방식이 임계값 기준이라 값 대신 구간 이름을 표시함
- 해결 : 색상 방식을 바꾸고 `dashboard.json`을 다시 불러옴. 이후 리더 구간을 위쪽 패널과 같은 초록으로 변경

![etcd 리더 패널이 깨져 보이는 대시보드](../images/observability/fig-7-3.png)

그림 7-3. etcd 리더 패널을 고치기 전 화면

#### (5) 마스터 1대를 껐는데 API 서버 숫자가 1 / 3과 2 / 3을 오감 (시연 연습에서 발견)

- 증상 : 12월 30일 오전에 master2만 껐는데, 살아 있는 master1과 master3의 API 서버도 번갈아 응답 없음으로 나옴
- 확인 : Prometheus의 Target health에서 master1은 5.002초 만에 `context deadline exceeded`(시간 초과), master3은 0.119초 만에 정상 응답. 꺼진 master2는 `no route to host`로 오류가 다름
- 원인 : API 서버는 `/metrics`에 답할 때마다 etcd 3개 중 하나를 무작위로 골라 용량을 물어봄. 꺼진 etcd가 걸리면 연결을 최대 20초 기다리는데, Prometheus는 5초가 지나면 응답 없음으로 셈
- 해결 : 상태만 바로 답하는 `/metrics/slis`로 주소를 바꾸고, `4-prometheus.yaml`의 조회 권한에 이 주소를 추가함
- 결과 : 시험 환경에서 수집 성공률이 70%에서 100%로 바뀜. 같은 날 오후 master3을 껐을 때는 2 / 3에서 바뀌지 않음

![Prometheus Target health 화면. master1의 API 서버는 시간 초과, master3은 정상](../images/observability/fig-7-4.png)

그림 7-4. 고치기 전 API 서버 수집 상태 (꺼진 것은 master2)

<- 관제 화면의 숫자가 이상하면 대상이 정말 꺼진 것인지, 관제가 답을 못 받은 것인지 Target health의 오류로 구분

## 8. 검증 결과 및 운영 수칙

### 1) 검증 결과

| 항목 | 확인 방법 | 결과 |
| --- | --- | --- |
| 노드 | `kubectl get nodes` | 8대 모두 Ready |
| etcd 지표 | `curl`로 2381 조회 | 3대 모두 응답 |
| 수집 대상 | Prometheus Target health | 16개 모두 UP |
| 로그 | Explore → Loki | 파드 로그와 etcd 로그 조회됨 |
| 테스트 앱 | `load.sh` | `/`와 `/chain` 정상 응답 |
| 외부 IP와 로드밸런싱 | Service와 nginx 로그 조회 | 192.168.0.230 할당, nginx 파드 2개로 나뉘어 들어감 |
| 트레이스 | Explore → Tempo | 1.03초 걸린 `/chain` 요청에서 api3가 1초 사용 |
| 대시보드 | 두 화면 | 모든 패널에 값 표시 |
| 시나리오 ③ | 9장 | 12월 30일에 리더 마스터를 2회 중지. 두 번 모두 리더 변경 확인 |
| 시나리오 ①, ②, ④ | 9장 | 9장 3) 표에 기록 |

### 2) 운영 수칙

- 마스터는 한 번에 1대만 중지 (etcd 3개 중 2개가 살아 있어야 클러스터가 동작함)
- PC1 전체는 끄지 않음 (master1과 master3이 함께 꺼져 클러스터가 멈춤)
- VM을 끄거나 스냅샷을 다룰 때는 먼저 팀에 알림
- Prometheus 설정을 바꾼 뒤에는 `rollout restart`를 실행
- 대시보드를 고치면 JSON으로 내보내 `dashboard.json`을 갱신
- 비밀번호와 토큰은 YAML, 문서, 깃에 남기지 않음

## 9. 시연 가이드

### 1) 시연 전 준비

- Grafana의 클러스터 상태 화면과 Prometheus의 Alerts 화면을 미리 열어 둠
- 대시보드가 노드 응답과 Ready 8 / 8, API 서버 3 / 3, etcd 3 / 3인지 확인
- lb 창을 2개 열어 하나에는 요청을 계속 보내 둠

```bash
# 창 1 : 요청을 계속 보내기
[kevin@lb k8s-observability]$ ./4-app/load.sh http://192.168.0.230

# 창 2 : Prometheus와 Grafana가 있는 노드 확인
[kevin@lb k8s-observability]$ kubectl -n monitoring get po -o wide
```

<- Prometheus가 있는 워커를 끄면 대시보드가 끊기므로 그 노드는 시연 대상에서 제외

<- MetalLB와 로드밸런싱은 5장 6)의 명령으로 보여 줌

### 2) 시나리오별 시연

#### ① 배포 실패와 롤백

- 상황 : 없는 버전의 이미지를 배포
- 감지 : 대시보드의 문제 파드 패널에 `ImagePullBackOff`
- 원인분석 : `kubectl describe`의 Events에서 이미지를 받지 못한 이유 확인
- 조치 : 이전 버전으로 롤백

```bash
# 없는 버전으로 배포
[kevin@lb k8s-observability]$ kubectl -n app set image deploy/api1 api1=jyk021005/api1:9.9

# 새 파드만 실패하고 기존 3개는 Running인지 확인
[kevin@lb k8s-observability]$ kubectl -n app get po

# 실패한 이유 확인
[kevin@lb k8s-observability]$ kubectl -n app describe po <실패한 파드 이름>

# 이전 버전으로 되돌리기
[kevin@lb k8s-observability]$ kubectl -n app rollout undo deploy/api1

# 복구가 끝났는지 확인
[kevin@lb k8s-observability]$ kubectl -n app rollout status deploy/api1
```

<- 성공 기준 : 창 1의 요청이 끊기지 않고, 롤백 뒤 문제 파드가 사라짐

#### ② api3 장애의 원인 찾기

- 상황 : api3를 중지
- 감지 : `/chain`이 500 오류
- 원인분석 : api2의 로그에서 api3 연결 실패 확인
- 조치 : api3를 다시 실행

```bash
# api3 중지 (완전히 꺼지는 데 30초쯤 걸림)
[kevin@lb k8s-observability]$ kubectl -n app scale deploy/api3 --replicas=0

# 오류 확인
[kevin@lb k8s-observability]$ curl -i http://192.168.0.230/chain

# api2 로그에서 원인 확인
[kevin@lb k8s-observability]$ kubectl -n app logs deploy/api2 --tail=20

# api3 다시 실행
[kevin@lb k8s-observability]$ kubectl -n app scale deploy/api3 --replicas=1
```

<- 성공 기준 : 중지 중에는 500, 다시 실행한 뒤에는 정상 응답

#### ③ 마스터 1대 중지

- 상황 : etcd 리더인 마스터 VM 1대를 끔
- 감지 : 대시보드의 노드 응답 7 / 8, API 서버와 etcd 2 / 3, Prometheus의 노드응답없음과 etcd멤버감소 경보. 약 40초 뒤 Ready 7 / 8과 노드꺼짐 경보
- 원인분석 : etcd 리더 패널에서 리더가 다른 마스터로 바뀐 시각 확인
- 조치 : 마스터를 다시 켜고 3 / 3으로 돌아오는지 확인

```bash
# 지금 리더가 어느 마스터인지 확인 (1이 리더)
[kevin@lb ~]$ for ip in 233 234 235; do
>   echo -n ".$ip  "; curl -s -m 3 http://192.168.0.$ip:2381/metrics | grep '^etcd_server_is_leader'
> done

# 리더 VM을 끈 뒤 : 노드 상태 확인
[kevin@lb ~]$ kubectl get nodes
```

<- 반드시 팀에 먼저 알린 뒤 1대만 중지\
<- 성공 기준 : 리더가 다른 마스터로 바뀌고, `kubectl`과 테스트 앱이 계속 동작\
<- VirtualBox에서 끌 때 "현재 스냅샷 복원"은 체크하지 않음. 체크하면 VM이 스냅샷을 찍은 때로 돌아감\
<- 경보는 조건이 정해진 시간(노드꺼짐 5초, 노드응답없음과 etcd멤버감소 10초) 이어진 뒤 Firing으로 바뀜

#### ④ 회수와 재배포

- 상황 : 관제와 테스트 앱을 모두 지우고 다시 설치
- 스크립트는 앞에서 손으로 실행한 `kubectl` 명령을 순서대로 모으고, 대시보드 자동 등록과 Headlamp 설치를 추가한 것

`deploy.sh`

```bash
#!/bin/bash
# 배포: 손으로 실행한 kubectl 명령을 순서대로 모은 것. lb에서 클러스터 설치가 끝난 뒤 실행
# (api.team3, Kubespray 설정, lb의 node-exporter는 클러스터 설치 전에 kubespray/prepare.sh로)
cd "$(dirname "$0")"

# 새 클러스터라 lb에 kubectl이나 접속 설정이 없으면 Kubespray가 만든 것을 가져옴
ART=~/kubespray/inventory/team3-5w/artifacts
if ! command -v kubectl >/dev/null && [ -f $ART/kubectl ]; then
  sudo install -m 755 $ART/kubectl /usr/local/bin/kubectl
fi
if [ -z "$KUBECONFIG" ] && [ ! -f ~/.kube/config ] && [ -f $ART/admin.conf ]; then
  mkdir -p ~/.kube && install -m 600 $ART/admin.conf ~/.kube/config
fi
if ! kubectl get nodes; then
  echo "클러스터에 접속하지 못해 멈춥니다. 예전 클러스터의 설정이 남아 있다면 새 것으로 바꾸고 다시 실행하세요:"
  echo "  install -m 600 $ART/admin.conf ~/.kube/config"
  exit 1
fi
kubectl get storageclass local-path >/dev/null || echo "주의: local-path가 없어 Prometheus, Grafana, Loki, Tempo가 Pending이 됩니다 (local_path_provisioner_enabled 확인)"

kubectl apply -f 0-namespace.yaml

# 대시보드 JSON 2개를 ConfigMap으로 등록 (Grafana가 자동으로 불러옴)
kubectl -n monitoring delete configmap grafana-dashboards --ignore-not-found
kubectl -n monitoring create configmap grafana-dashboards --from-file=dashboard.json --from-file=dashboard-resources.json

kubectl apply -f 1-metrics/ -f 2-logs/ -f 3-traces/ -f 4-app/app.yaml -f 5-headlamp/
kubectl get pods -A

echo "Headlamp: http://192.168.0.236:30005  토큰: kubectl -n headlamp create token headlamp-admin --duration=24h"
```

`delete.sh`

```bash
#!/bin/bash
# 회수: 배포의 반대 순서. 저장된 지표와 로그도 없어짐
cd "$(dirname "$0")"
kubectl delete -f 5-headlamp/ -f 4-app/app.yaml -f 3-traces/ -f 2-logs/ -f 1-metrics/ --ignore-not-found
kubectl delete namespace monitoring logging tracing app headlamp --ignore-not-found
```

```bash
# 회수
[kevin@lb k8s-observability]$ ./delete.sh

# 네임스페이스가 지워졌는지 확인
[kevin@lb k8s-observability]$ kubectl get ns

# 배포
[kevin@lb k8s-observability]$ ./deploy.sh

# 모든 파드가 Running이 될 때까지 보기 (멈추려면 Ctrl+C)
[kevin@lb k8s-observability]$ watch kubectl get pods -A
```

<- 성공 기준 : `monitoring`, `logging`, `tracing`, `app`, `headlamp`의 파드가 모두 Running\
<- 회수하면 저장된 지표, 로그, 트레이스가 모두 지워짐\
<- Grafana도 처음 상태가 되므로 비밀번호를 다시 정해야 함. 대시보드 2개는 자동으로 등록됨

### 3) 시연 결과 기록

- ③은 12월 30일에 두 번 실행함. ①과 ②는 아직 실행하지 않아 비워 둠

| 시나리오 | 기대 결과 | 실제 결과 |
| --- | --- | --- |
| ① 배포 실패 | 문제 파드에 `ImagePullBackOff`, 기존 api1 3개는 그대로 응답 |  |
| ① 롤백 | 문제 파드가 사라짐 |  |
| ② api3 중지 | `/chain`이 500 오류, api2 로그에 api3 연결 실패 |  |
| ③ 마스터 1대 중지 | 노드 응답과 Ready 7 / 8, API 서버와 etcd 2 / 3, 리더 변경 | 두 번 모두 기대한 대로 바뀌고, 마스터를 켜자 팔로워로 돌아옴. 아래 표 참고 |
| ④ 회수와 재배포 | 모든 파드가 Running이 될 때까지 걸린 시간 | 12월 29일에 클러스터까지 지우고 `cluster-deploy.sh`로 다시 설치. 회수 4분 14초, 배포 14분 3초 |

- ③의 결과. 시각은 그래프에서 읽은 값이라 몇 초의 오차가 있음

| 항목 | 1회 (master2 중지) | 2회 (master3 중지) |
| --- | --- | --- |
| 노드 응답 7 / 8 | 09시 16분 45\~52초 | 14시 18분 01초 화면에서 확인 |
| 새 리더 | master3 (09시 17분 03\~10초) | master1 (14시 17분 15초쯤) |
| Ready 7 / 8 | 09시 17분 27\~34초 | 14시 18분 01\~18초 |
| API 서버 | 1 / 3과 2 / 3을 오감 (7장 2)의 (5)) | 2 / 3 그대로 유지 |
| 마스터를 켠 뒤 | 팔로워로 복귀, Ready 09시 26분 26\~33초 | 팔로워로 복귀 (14시 21분쯤) |

<- 1회에서 Ready는 응답보다 약 42초 늦게 바뀜. 쿠버네티스가 노드의 답을 40초 기다리는 것과 맞음

![master3을 끈 직후 대시보드. 응답은 7/8, Ready는 아직 8/8](../images/observability/fig-9-1.png)

그림 9-1. 2회, 14시 18분 01초. 응답만 7 / 8로 바뀌고 Ready는 아직 8 / 8

![약 17초 뒤 대시보드. 응답과 Ready 모두 7/8, 리더는 master1](../images/observability/fig-9-2.png)

그림 9-2. 2회, 14시 18분 18초. Ready도 7 / 8로 바뀌고 리더는 master1

### 4) 시연 후 정리

- 창 1의 `load.sh`를 Ctrl+C로 멈춤
- 중지했던 마스터가 켜져 있는지 확인

```bash
# 노드 8대가 모두 Ready인지 확인
[kevin@lb k8s-observability]$ kubectl get nodes

# 앱이 원래 개수와 버전으로 돌아왔는지 확인
[kevin@lb k8s-observability]$ kubectl -n app get deploy -o wide
```

<- 성공 기준 : nginx 2, api1 3, api2 1, api3 1이고 이미지 버전은 모두 1.0
