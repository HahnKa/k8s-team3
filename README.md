# k8s-team3

쿠버네티스 3팀 작업 기록입니다. control plane 3 + worker 5 + lb 1 (VM 9대), Kubespray v2.32.0.

| 폴더 | 내용 | 담당 |
|---|---|---|
| [infra/](infra/team3-vm-setup.md) | IP 배치와 VM 사양 계획, VM 생성 스크립트와 실행 결과 | 시영 |
| [kubespray/](kubespray/) | 인벤토리, 설정 값, HAProxy 설정, 준비 스크립트, 배포 순서 | 예찬 |
| [observability/](observability/) | 관제 도구·테스트 앱·Headlamp의 YAML, 설치·삭제 스크립트, 대시보드 | 준영 |
| [docs/workbooks/](docs/workbooks.md) | 워크북 5개 | 함께 |
| [docs/work-logs/](docs/work-logs/) | 날짜별 작업 기록 | 함께 |
| [docs/diagrams/](docs/diagrams/README.md) | 설계도 그림과 drawio 원본 | 함께 |
| [docs/images/](docs/images/) | 워크북 그림, 화면 캡처 | 함께 |
| [docs/headlamp/](docs/headlamp/) | Helm으로 설치할 때 쓰는 파일 | 시영 |

## 처음 준비 (lb에서 한 번)

이 저장소에는 팀 설정만 있고, Kubespray 본체는 공식 저장소에서 따로 받습니다. 먼저 lb의 SSH 키와 HAProxy를 준비한 뒤([워크북 3-1, 3-2](docs/workbooks/1-kubespray.md#3-lb-준비)) 아래를 실행합니다(3-3).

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
  - [Kubespray 배포와 회수](docs/workbooks/1-kubespray.md) (예찬)
  - [관제(Observability)](docs/workbooks/2-observability.md) (준영)
  - [Headlamp](docs/workbooks/3-headlamp.md) (시영)
  - [kubectl-ai](docs/workbooks/4-kubectl-ai.md) (시영)
  - [Raft 알고리즘](docs/workbooks/5-raft.md) (수호)
- [VM 구축 기록 12/28](docs/work-logs/2026-12-28-vm-build.md) (시영)
- 작업 기록: [12/28](docs/work-logs/2026-12-28.md), [12/29](docs/work-logs/2026-12-29.md), [12/30](docs/work-logs/2026-12-30.md)
- [배포 순서 (리허설, 발표 당일)](kubespray/deploy-guide.md)
- [오류 해결 기록](docs/troubleshooting.md)
- [발표 피드백 12/31](docs/presentation-feedback.md)

## 설계도

### 인프라 · 제어 흐름도

설치(Kubespray)부터 API 요청, etcd 저장, Pod 실행, 사용자 요청까지를 번호로 그렸습니다 (시영). Pod 위치는 12/30 15시 실측 기준입니다.

![3팀 인프라 · 제어 흐름도](docs/diagrams/team3-infra-control-flow.png)

원본: [docs/diagrams/team3-infra-control-flow.drawio](docs/diagrams/team3-infra-control-flow.drawio)

### 모니터링 구조도

Prometheus가 메트릭을 가져오고, Alloy가 로그를, 테스트 앱이 트레이스를 보내며, Grafana에서 확인합니다. 자세한 설명은 [관제 workbook](docs/workbooks/2-observability.md)에 있습니다.

![3팀 모니터링 구조도](docs/diagrams/monitoring-architecture.png)

원본: [docs/diagrams/monitoring-architecture.drawio](docs/diagrams/monitoring-architecture.drawio)

### 네트워크 흐름도

nginx 파드가 api1 서비스를 이름으로 불러 api1 파드에 닿기까지의 길을 노드와 네임스페이스 위에 그렸습니다 (예찬). Pod 위치는 12/30 확인 기준입니다.

![3팀 서비스 네트워크 흐름도](docs/diagrams/team3-network-flow-icons.png)

원본: [docs/diagrams/team3-network-flow-icons.drawio](docs/diagrams/team3-network-flow-icons.drawio)

세 그림을 탭으로 묶은 제출용 파일: [docs/diagrams/3팀_설계도.drawio](docs/diagrams/3팀_설계도.drawio)

초기 전체 설계도와 네트워크 흐름도(상자 그림)는 [설계도 모음](docs/diagrams/README.md)에 있습니다.
