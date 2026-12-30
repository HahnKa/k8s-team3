# k8s-team3

쿠버네티스 3팀 작업 기록입니다. control plane 3 + worker 5 + lb 1 (VM 9대), Kubespray v2.32.0.

| 폴더 | 내용 | 담당 |
|---|---|---|
| [infra/](infra/team3-vm-setup.md) | IP 배치, VM 사양, 만드는 순서, 배포 명령 | 시영 |
| [kubespray/](kubespray/) | 인벤토리, 설정 값, HAProxy 설정 | 예찬 |
| [observability/](observability/) | 관제 도구·테스트 앱·Headlamp의 YAML, 설치·삭제 스크립트, 대시보드 | 준영 |
| [docs/](docs/) | 설계도, 오류 해결 기록 | 함께 |

## 처음 준비 (lb에서 한 번)

이 저장소에는 팀 설정만 있고, Kubespray 본체는 공식 저장소에서 따로 받습니다. 먼저 lb의 SSH 키와 HAProxy를 준비한 뒤([워크북 3-1, 3-2](kubespray/workbook.md#3-lb-준비)) 아래를 실행합니다(3-3).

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
cp -r ~/k8s-team3/kubespray/team3-5w/. inventory/team3-5w/   # 우리 설정 3개
```

## 배포와 회수

lb의 tmux 안에서 실행합니다. 자세한 설명은 [배포 순서](kubespray/deploy-guide.md)에 있습니다.

```bash
~/k8s-team3/cluster-deploy.sh   # 클러스터, 관제 도구, 테스트 앱, Headlamp를 모두 설치
~/k8s-team3/cluster-delete.sh   # 모두 지우고 클러스터까지 삭제
```

## 올릴 때 지킬 것

- 비밀번호, API 키, 토큰, SSH 개인 키, `admin.conf`는 올리지 않습니다.
- 각자 자기 폴더에 작업 내용을 올립니다. GitHub 웹에서 **Add file → Upload files**로 올려도 됩니다.

## 기록

- [워크북 모음](docs/workbooks.md)
  - [VM 구축 기록](infra/vm-build-2026-12-28/README.md) (시영)
  - [Kubespray 배포와 회수](kubespray/workbook.md) (예찬)
  - [관제(Observability)](observability/workbook.md) (준영)
  - [Headlamp](docs/headlamp-workbook.md) (시영)
  - [kubectl-ai](docs/kubectl-ai-workbook.md) (시영)
- [배포 순서 (리허설, 발표 당일)](kubespray/deploy-guide.md)
- [작업 기록 12/28](docs/work-log-2026-12-28.md)
- [작업 기록 12/29](docs/work-log-2026-12-29.md)
- [작업 기록 12/30](docs/work-log-2026-12-30.md)
- [오류 해결 기록](docs/troubleshooting.md)

## 설계도

![3팀 설계도](docs/team3-architecture-preview.png)

원본: [docs/team3-architecture-with-network.drawio](docs/team3-architecture-with-network.drawio) (1페이지)

### 네트워크 흐름도

nginx 파드가 api1 서비스를 이름으로 불러 api1 파드에 닿기까지의 길입니다 (Calico VXLAN, kube-proxy IPVS).

![3팀 네트워크 흐름도](docs/team3-network-flow-preview.png)

원본: [docs/team3-architecture-with-network.drawio](docs/team3-architecture-with-network.drawio) (2페이지)

네트워크 흐름을 아이콘으로 다시 그린 그림입니다 (예찬, 전체 설계도에 합칠 원본).

![3팀 서비스 네트워크 흐름도](docs/team3-network-flow-icons.png)

원본: [docs/team3-network-flow-icons.drawio](docs/team3-network-flow-icons.drawio)

### 인프라 · 제어 흐름도

노드(기둥)와 namespace(띠) 위에 설치부터 사용자 요청까지의 흐름을 번호로 그린 그림입니다 (시영).
⓪ Kubespray 설치(SSH) → ① kubectl → HAProxy → API 서버 → ② etcd 저장 → ③ Raft 복제 → ④ kubelet → API → ⑤ Pod 실행 → ⑥ 사용자 → VIP .230 → nginx → api1 → api2 → api3.
Pod 위치는 12/30 15시 실측 기준이라 다시 배포하면 달라질 수 있습니다.

![3팀 인프라 · 제어 흐름도](docs/team3-infra-control-flow.png)

원본: [docs/team3-infra-control-flow.drawio](docs/team3-infra-control-flow.drawio)

### 모니터링 구조도

메트릭은 Prometheus가 가져오고, 로그는 Alloy가, 트레이스는 테스트 앱이 보냅니다. Grafana 한 화면에서 모두 확인합니다.

![3팀 모니터링 구조도](observability/monitoring-architecture.png)

원본: [observability/monitoring-architecture.drawio](observability/monitoring-architecture.drawio), 자세한 설명: [관제 workbook](observability/workbook.md)
