# 3팀 워크북 모음

팀원이 쓴 워크북을 한곳에 묶은 문서입니다. VM 9대에 Ubuntu를 설치한 뒤 클러스터를 만든다면 위에서부터 따라 합니다. 각 문서의 원본은 담당자가 고칩니다.

| 순서 | 워크북 | 담당 | 다루는 내용 |
| --- | --- | --- | --- |
| 1 | [Kubespray 배포와 회수](workbooks/1-kubespray.md) | 예찬 | SSH 키, HAProxy, Kubespray 설정, 배포, 확인, 회수, 오류 |
| 2 | [관제(Observability)](workbooks/2-observability.md) | 준영 | 메트릭, 로그, 트레이스, 테스트 앱, 대시보드와 경보, 시연 |
| 3 | [Headlamp](workbooks/3-headlamp.md) | 시영 | Helm 설치, 로그인 계정, AI Assistant 플러그인 |
| 4 | [kubectl-ai](workbooks/4-kubectl-ai.md) | 시영 | lb에 설치, 설정, 쓰는 법 |
| 5 | [Raft 알고리즘](workbooks/5-raft.md) | 수호 | etcd 과반 저장, 리더 선출, 리더 전환 시연 |

`cluster-deploy.sh`로 배포하면 관제 도구, 테스트 앱, Headlamp(YAML 방식)까지 함께 설치됩니다. 3번은 Helm으로 설치할 때의 기록입니다.

VM을 만든 과정은 작업 기록의 [VM 구축 기록](work-logs/2026-12-28-vm-build.md)에 있습니다.
