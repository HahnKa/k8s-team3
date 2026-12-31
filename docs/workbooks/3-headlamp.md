# Headlamp 설치 워크북 (2026-12-29)

클러스터를 웹 화면으로 보는 대시보드 Headlamp를 설치한 기록입니다. 실제로 친 명령을 순서대로 적었습니다. 시각은 한국 시간입니다.

지금은 `cluster-deploy.sh`가 `observability/5-headlamp/`의 YAML로 Headlamp를 함께 설치합니다(9절, 10절). 1~8절은 12/29 낮에 Helm으로 처음 설치한 기록이고, Headlamp만 따로 설치할 때는 [6. 다시 설치하기](#6-다시-설치하기)를 따라 합니다. 12/30 상태는 [11절](#11-1230-실측-상태)에 있습니다.

| 항목 | 값 |
|---|---|
| 차트 | `headlamp/headlamp` 0.47.0 (앱 v0.47.0) |
| namespace | `headlamp` |
| 접속 | `http://<노드 IP>:30005` (예: http://192.168.0.236:30005) |
| 로그인 계정 | ServiceAccount `headlamp-admin` (cluster-admin) |
| 설정 파일 | [5-headlamp/headlamp.yaml](../../observability/5-headlamp/headlamp.yaml), [5-headlamp/headlamp-monitor.yaml](../../observability/5-headlamp/headlamp-monitor.yaml) |
| AI 플러그인 | AI Assistant 0.5.0-alpha (12/29 저녁에 넣음, 9절). 처음 설치 때는 넣지 않았음 |
| 보기 전용 계정 | ServiceAccount `headlamp-monitor` (10절) |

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

`--set` 두 개는 지금 [5-headlamp/headlamp.yaml](../../observability/5-headlamp/headlamp.yaml)의 Service에 적힌 값과 같고, Helm values로 적으면 아래와 같습니다.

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

같은 내용은 [5-headlamp/headlamp.yaml](../../observability/5-headlamp/headlamp.yaml)의 `headlamp-admin` ServiceAccount와 ClusterRoleBinding에 들어 있습니다.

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

> `observability/deploy.sh`가 Headlamp까지 같은 구성으로 설치합니다. 그 스크립트를 썼다면 이 절은 건너뜁니다. 아래는 Headlamp만 따로 설치할 때의 방법입니다.

클러스터를 다시 올린 뒤 lb의 팀 저장소 폴더에서 [observability/5-headlamp/](../../observability/5-headlamp/)의 YAML을 적용합니다.

**서버: lb (192.168.0.232)**

```bash
cd ~/k8s-team3
kubectl apply -f observability/0-namespace.yaml
kubectl apply -f observability/5-headlamp/
```

## 7. 지우기

6절의 YAML로 설치했다면 `kubectl delete -f observability/5-headlamp/`로 지웁니다. 아래는 Helm으로 설치했을 때입니다.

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

## 9. AI Assistant 플러그인 붙이기 (2026-12-29 저녁)

클러스터를 다시 올린 뒤에는 Headlamp가 `observability/5-headlamp/headlamp.yaml`(deploy.sh가 적용)로 설치되므로, 그 파일에 플러그인을 넣었습니다.

| 항목 | 값 |
|---|---|
| 플러그인 | Headlamp AI Assistant `0.5.0-alpha` (알파 단계) |
| 받는 곳 | https://artifacthub.io/packages/headlamp/headlamp-plugins/headlamp_ai_assistant |
| AI | Anthropic Claude (Sonnet) |
| AI 키 | (보안상 생략). 클러스터에 넣지 않음 |

### 9-1. 바꾼 것 (`observability/5-headlamp/headlamp.yaml`)

차트의 `pluginsManager`를 켰을 때 생기는 것을 그대로 옮겼습니다. master1에서 `helm template`으로 켠 것과 끈 것을 비교해 확인했습니다.

- ConfigMap `headlamp-plugin-config`: 받을 플러그인 목록(`plugin.yml`)
- Deployment에 `headlamp-plugin` 컨테이너 추가(`node:lts-alpine`): `pluginctl`로 플러그인을 받아 `/headlamp/plugins`에 넣음
- 볼륨 `plugins-dir`, `plugin-config`, `headlamp-plugins-tmp` 추가
- Headlamp 실행 인자에 `-watch-plugins-changes` 추가

### 9-2. 적용과 확인

**서버: lb (192.168.0.232)**

```bash
kubectl apply --dry-run=server -f observability/5-headlamp/headlamp.yaml   # 미리 확인
kubectl apply -f observability/5-headlamp/headlamp.yaml
kubectl -n headlamp rollout status deploy/headlamp
kubectl -n headlamp get pods -o wide                                   # 2/2 Running
kubectl -n headlamp logs deploy/headlamp -c headlamp-plugin --tail=5   # Plugin installed successfully
```

**내 PC에서**

```bash
curl -s http://192.168.0.236:30005/plugins
# [{"path":"static-plugins/prometheus",...},{"path":"plugins/headlamp_ai_assistant",...}]
```

### 9-3. AI 키 넣기 (각자 브라우저에서)

이 플러그인은 AI 키를 서버가 아니라 **브라우저에 저장**하고, 브라우저가 Anthropic으로 직접 요청을 보냅니다. 플러그인 README에 "Provider credentials ... are never declared as administrator-delivered settings"라고 적혀 있어 Secret으로 미리 넣을 수 없습니다. 그래서 접속하는 PC마다 한 번씩 넣어야 하고, 그 PC는 인터넷이 돼야 합니다.

1. Headlamp에 로그인한다.
2. 설정 → 플러그인 → ai-assistant를 연다.
3. **Add Provider** → **Anthropic**을 고른다.
4. 모델은 `claude-sonnet-4-6`, API 키(보안상 생략)를 넣고 저장한다.
5. **Proactive Diagnosis**는 꺼 둔다. 켜 두면 경고 이벤트를 스스로 분석하면서 API를 계속 쓴다.

모델을 `claude-sonnet-5-5`로 하면 400 오류가 났습니다. 플러그인이 보내는 thinking 끄기(`disabled`) 방식을 이 모델이 받지 않아서입니다. `claude-sonnet-4-6`으로 바꾸니 대화가 됐습니다(시영 PC 브라우저에서 확인).

> 같은 PC의 같은 브라우저를 쓰는 사람은 저장된 키를 그대로 쓰게 됩니다. 공용 PC에서는 끝나고 키를 지웁니다. API 사용량만큼 돈이 듭니다.

### 9-4. 겪은 일

| 증상 | 원인 | 해결 |
|---|---|---|
| 플러그인 설치 로그는 성공인데 `/plugins` 목록에 prometheus만 나옴 | Headlamp가 먼저 뜬 뒤에 플러그인이 받아짐. 플러그인 감시가 꺼져 있어(`Watch Plugins Changes: false`) 목록에 안 잡힌 것으로 **추측** | 실행 인자에 `-watch-plugins-changes`를 넣으니 목록에 나옴 |

## 10. 모니터링 계정(보기 전용) 만들기 (2026-12-29 저녁)

`headlamp-admin`은 cluster-admin이라 무엇이든 고칠 수 있습니다. 보기만 하는 사람에게 줄 모니터링 계정 `headlamp-monitor`를 따로 만들었습니다. 파일은 `observability/5-headlamp/headlamp-monitor.yaml`이고, `deploy.sh`가 `5-headlamp/` 폴더를 통째로 적용하므로 재배포 때도 같이 생깁니다.

| 계정 | 권한 | 쓰는 사람 |
|---|---|---|
| `headlamp-admin` | cluster-admin (전부 가능) | 배포·수정하는 사람 |
| `headlamp-monitor` | 읽기 전용 | 보기만 하는 사람 |

`headlamp-monitor`의 권한은 두 가지를 묶은 것입니다.

- 쿠버네티스 기본 ClusterRole `view`: namespace 안 리소스(파드, 디플로이먼트, 서비스, 컨피그맵, 로그 등) 읽기. Secret은 못 봄
- `headlamp-monitor-cluster`(새로 만듦): `view`에 없는 노드, PV, 스토리지클래스, 인그레스클래스, CRD, 메트릭을 읽기만(get, list, watch). 이것이 없으면 Headlamp 개요 화면에서 노드가 안 보임

### 10-1. 만들기

**서버: lb (192.168.0.232)**

```bash
kubectl -n headlamp get sa                                   # 미리 확인: headlamp-monitor 없음
kubectl apply -f observability/5-headlamp/headlamp-monitor.yaml
```

### 10-2. 권한 확인

**서버: lb (192.168.0.232)**

```bash
U=system:serviceaccount:headlamp:headlamp-monitor
kubectl auth can-i get pods -A --as=$U                 # yes
kubectl auth can-i list nodes --as=$U                  # yes
kubectl auth can-i get pods/log -n app --as=$U         # yes
kubectl auth can-i get secrets -n app --as=$U          # no
kubectl auth can-i create deployments -n app --as=$U   # no
kubectl auth can-i update deployments -n app --as=$U   # no
kubectl auth can-i delete pods -n app --as=$U          # no
kubectl auth can-i create pods/exec -n app --as=$U     # no
kubectl auth can-i patch nodes --as=$U                 # no
kubectl auth can-i delete namespaces --as=$U           # no
```

실제 토큰으로도 API 서버를 불러 확인했습니다. 파드·노드 목록은 200, Secret 조회와 파드 삭제·디플로이먼트 수정(dry-run)은 403이었습니다.

### 10-3. 토큰 받기

**서버: lb (192.168.0.232)**

```bash
kubectl -n headlamp create token headlamp-monitor --duration=24h
# 출력: (보안상 생략)
```

Headlamp 로그인 화면에 이 토큰을 넣으면 보기 전용으로 들어갑니다. 화면에 수정·삭제 버튼이 보여도 누르면 권한 오류가 납니다(화면은 직접 확인하지 못했고, API가 403을 주는 것은 확인함).

## 11. 12/30 실측 상태

12/30 15시에 개인 PC에서 SSH로 읽기 명령만 써서 조회한 값입니다.

| 항목 | 값 |
|---|---|
| Headlamp | v0.47.0, namespace `headlamp`, Deployment 1개 |
| Pod | 컨테이너 2개(`headlamp`, `headlamp-plugin`), 그때는 worker4에 있었음 |
| 플러그인 | ai-assistant 0.5.0-alpha (Pod 안 `/headlamp/plugins`에서 확인) |
| 서비스 | NodePort 30005 (컨테이너 포트는 80으로 연결) |
| 계정 | `headlamp-admin` = cluster-admin, `headlamp-monitor` = view + headlamp-monitor-cluster |

- 브라우저가 Anthropic으로 직접 요청을 보내는 것은 플러그인 README와 9-3의 사용 기록으로만 알고 있고, 서버에서는 확인할 수 없습니다.
- 12/30 16시쯤 클러스터를 회수했습니다. 다시 배포하면 Pod가 놓이는 노드는 달라질 수 있고, 설치는 `cluster-deploy.sh`가 다시 합니다. 브라우저에 저장한 AI 키는 클러스터와 상관없이 브라우저에 남습니다.
- 전체 구성에서의 위치는 [인프라 · 제어 흐름도](../diagrams/team3-infra-control-flow.png)와 [VM 구축 기록 14절](../work-logs/2026-12-28-vm-build.md)에 있습니다.

## 12. AI를 Claude로 정한 이유

- Headlamp AI Assistant는 Anthropic을 제공자로 바로 고를 수 있습니다(9-3).
- Gemini 무료 키는 12/29 AI Studio 화면에서 본 한도가 상위 모델 0회, Flash급 하루 20회라서 시연과 연습에 모자랐습니다. 이 한도는 그날 화면 기준이고 바뀔 수 있습니다.
- lb의 kubectl-ai는 Gemini를 씁니다([kubectl-ai 워크북](4-kubectl-ai.md)). 두 도구가 서로 다른 키를 써서 한도를 나눠 쓰지 않습니다.
- `claude-sonnet-5-5`는 플러그인 알파판에서 400 오류가 나서 `claude-sonnet-4-6`을 씁니다(9-3).

## 출처

- Headlamp Helm 차트 저장소: https://kubernetes-sigs.github.io/headlamp/
- Headlamp 클러스터 안 설치 문서: https://headlamp.dev/docs/latest/installation/in-cluster/
- Kubernetes 블로그, Kubernetes Dashboard to Headlamp: https://kubernetes.io/blog/2026/07/13/kubernetes-dashboard-to-headlamp/
- AI Assistant 플러그인 README: https://github.com/headlamp-k8s/plugins/tree/main/ai-assistant
- Headlamp 차트 README (pluginsManager): https://github.com/kubernetes-sigs/headlamp/tree/main/charts/headlamp
- 쿠버네티스 RBAC 문서 (기본 역할 view): https://kubernetes.io/docs/reference/access-authn-authz/rbac/#user-facing-roles
