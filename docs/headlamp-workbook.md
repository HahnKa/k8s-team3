# Headlamp 설치 워크북 (2026-12-29)

클러스터를 웹 화면으로 보는 대시보드 Headlamp를 설치한 기록입니다. 실제로 친 명령을 순서대로 적었습니다. 시각은 한국 시간입니다.

클러스터를 내렸다 다시 올린 뒤에는 [6. 다시 설치하기](#6-다시-설치하기)만 따라 하면 됩니다.

| 항목 | 값 |
|---|---|
| 차트 | `headlamp/headlamp` 0.47.0 (앱 v0.47.0) |
| namespace | `headlamp` |
| 접속 | `http://<노드 IP>:30005` (예: http://192.168.0.236:30005) |
| 로그인 계정 | ServiceAccount `headlamp-admin` (cluster-admin) |
| 설정 파일 | [headlamp/values.yaml](headlamp/values.yaml), [headlamp/headlamp-admin.yaml](headlamp/headlamp-admin.yaml), [headlamp/install.sh](headlamp/install.sh) |
| AI 플러그인 | 넣지 않음 (보류) |

## 1. 설치 전 상태 확인

**서버: lb (192.168.0.232), 계정 kevin**

```bash
kubectl get nodes -o wide
kubectl get pods -A -o wide
kubectl get svc -A
kubectl get ipaddresspools -A
kubectl top nodes
```

확인한 것:

- 노드 8대 모두 Ready (v1.36.4, containerd 2.3.5)
- MetalLB 풀 `primary`는 `192.168.0.230/32` 하나뿐이고 `app/nginx`가 쓰고 있음 → Headlamp는 LoadBalancer를 못 받으므로 **NodePort**로 결정
- 이미 쓰는 NodePort: 30080(nginx), 30003(prometheus), 30004(grafana) → Headlamp는 **30005**
- `helm`은 master1에만 있음 (v3.22.0). lb에는 `kubectl`만 있음

## 2. 차트 확인

**서버: master1 (192.168.0.233), 계정 kevin**

```bash
helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
helm repo update
helm search repo headlamp/headlamp      # 0.47.0
helm show values headlamp/headlamp      # 기본값 확인
```

기본값에서 본 것:

- `service.type`은 기본 `ClusterIP` → NodePort로 바꿔야 밖에서 접속됨
- `clusterRoleBinding.create`는 기본 `null`이라 **권한 연결을 만들지 않음** → 로그인용 계정을 따로 만들어야 함

## 3. 설치

**서버: master1 (192.168.0.233)**

master1의 kevin에게는 kubeconfig가 없어서 `sudo`와 `/etc/kubernetes/admin.conf`를 썼습니다. `sudo`로 실행하면 helm이 root의 저장소 목록을 보기 때문에 kevin의 저장소 경로를 같이 알려 줍니다.

```bash
sudo helm install headlamp headlamp/headlamp --version 0.47.0 \
  -n headlamp --create-namespace \
  --set service.type=NodePort --set service.nodePort=30005 \
  --kubeconfig /etc/kubernetes/admin.conf \
  --repository-config /home/kevin/.config/helm/repositories.yaml \
  --repository-cache /home/kevin/.cache/helm/repository \
  --wait --timeout 5m
```

`--set` 두 개는 [headlamp/values.yaml](headlamp/values.yaml)과 같은 내용입니다.

```yaml
service:
  type: NodePort
  nodePort: 30005
```

## 4. 로그인용 계정 만들기

**서버: master1 (192.168.0.233)**

```bash
sudo kubectl --kubeconfig /etc/kubernetes/admin.conf -n headlamp create serviceaccount headlamp-admin
sudo kubectl --kubeconfig /etc/kubernetes/admin.conf create clusterrolebinding headlamp-admin \
  --clusterrole=cluster-admin --serviceaccount=headlamp:headlamp-admin
```

같은 내용을 YAML로 적은 것이 [headlamp/headlamp-admin.yaml](headlamp/headlamp-admin.yaml)입니다.

> 이 계정은 cluster-admin 권한입니다. 주소와 토큰을 아는 사람은 클러스터를 전부 바꿀 수 있으니 토큰을 채팅이나 문서에 적지 않습니다.

## 5. 확인과 로그인

**서버: master1 (192.168.0.233)**

```bash
sudo kubectl --kubeconfig /etc/kubernetes/admin.conf -n headlamp get pods,svc -o wide
```

```
pod/headlamp-5cf977cbd5-7jzvn   1/1   Running   0   13s   10.233.105.136   worker1
service/headlamp   NodePort   10.233.17.235   <none>   80:30005/TCP
```

**내 PC에서**

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://192.168.0.236:30005/     # 200
```

**토큰 받기 — 서버: lb (192.168.0.232)**

```bash
kubectl -n headlamp create token headlamp-admin --duration=24h
# 출력: (보안상 생략)
```

브라우저에서 `http://192.168.0.236:30005`를 열고 "ID 토큰" 칸에 붙여 넣은 뒤 **인증**을 누릅니다. 토큰은 24시간 뒤 만료되므로 그때 같은 명령으로 다시 받습니다.

로그인 뒤 개요 화면에서 노드 8/8, 파드 77/77을 확인했습니다.

## 6. 다시 설치하기

> `observability/deploy.sh`가 Headlamp까지 같은 구성으로 설치합니다. 그 스크립트를 썼다면 이 절은 건너뜁니다. 아래는 Headlamp만 Helm으로 따로 설치할 때의 방법입니다.

클러스터를 다시 올린 뒤 `docs/headlamp/` 폴더의 파일 3개를 master1에 복사하고 실행합니다.

**서버: master1 (192.168.0.233)**

```bash
sudo KUBECONFIG=/etc/kubernetes/admin.conf HOME=/home/kevin bash install.sh
```

[install.sh](headlamp/install.sh)는 `helm upgrade --install`(values.yaml 사용)과 `kubectl apply -f headlamp-admin.yaml`을 차례로 실행합니다. 이 스크립트는 12/29 설치에 쓴 명령을 묶어 둔 것이고, 스크립트 자체를 실행해 보지는 않았습니다.

## 7. 지우기

```bash
helm uninstall headlamp -n headlamp
kubectl delete clusterrolebinding headlamp-admin
kubectl delete ns headlamp
```

## 8. 겪은 일

| 증상 | 원인 | 해결 |
|---|---|---|
| 설치 직후 이벤트에 `Readiness probe failed ... 4466: connection refused` 1번 | 컨테이너가 뜨는 동안 한 번 실패한 것 | 그대로 둠. 바로 Ready가 됨 |
| 처음 로그인에서 "인증 오류", 로그인 뒤 `Cluster main is not healthy: Unauthorized` 배너 | 토큰은 정상(API 서버 3대 직접 호출 모두 200). 같은 시각 Headlamp 로그에 API 서버 연결이 끊겼다 다시 붙는 `GOAWAY` 기록이 있어 일시적인 오류로 **추측** | 인증을 한 번 더 누르고, 배너의 "다시 시도"를 누르니 정상 |

## 출처

- Headlamp Helm 차트 저장소: https://kubernetes-sigs.github.io/headlamp/
- Headlamp 클러스터 안 설치 문서: https://headlamp.dev/docs/latest/installation/in-cluster/
- Kubernetes 블로그, Kubernetes Dashboard to Headlamp: https://kubernetes.io/blog/2026/07/13/kubernetes-dashboard-to-headlamp/
