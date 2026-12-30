# k8s-team3

쿠버네티스 3팀 작업 기록입니다. control plane 3 + worker 5 + lb 1 (VM 9대), Kubespray v2.32.0.

| 폴더 | 내용 | 담당 |
|---|---|---|
| [infra/](infra/team3-vm-setup.md) | IP 배치, VM 사양, 만드는 순서, 배포 명령 | 시영 |
| [kubespray/](kubespray/) | 인벤토리, 설정 값, HAProxy 설정 | 예찬 |
| [observability/](observability/) | values 파일, 설치 명령 | 준영 |
| [docs/](docs/) | 설계도, 오류 해결 기록 | 함께 |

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

### 모니터링 구조도

메트릭은 Prometheus가 가져오고, 로그는 Alloy가, 트레이스는 테스트 앱이 보냅니다. Grafana 한 화면에서 모두 확인합니다.

![3팀 모니터링 구조도](observability/monitoring-architecture.png)

원본: [observability/monitoring-architecture.drawio](observability/monitoring-architecture.drawio), 자세한 설명: [관제 workbook](observability/workbook.md)
