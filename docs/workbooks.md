# 3팀 워크북 모음

팀원이 쓴 워크북을 한곳에 묶은 문서입니다. 클러스터를 처음부터 만든다면 위에서부터 따라 합니다. 각 문서의 원본은 담당자가 고칩니다.

| 순서 | 워크북 | 담당 | 다루는 내용 |
| --- | --- | --- | --- |
| 0 | [VM 구축 기록](../infra/vm-build-2026-12-28/README.md) | 시영 | VM 9대 생성, Ubuntu 자동 설치, 기본 설정, 고정 IP, 스냅샷 |
| 1 | [Kubespray 배포와 회수](../kubespray/workbook.md) | 예찬 | SSH 키, HAProxy, Kubespray 설정, 배포, 확인, 회수, 오류 |
| 2 | [관제(Observability)](../observability/workbook.md) | 준영 | 메트릭, 로그, 트레이스, 테스트 앱, 대시보드와 경보, 시연 |
| 3 | [Headlamp](headlamp-workbook.md) | 시영 | Helm 설치, 로그인 계정, AI Assistant 플러그인 |
| 4 | [kubectl-ai](kubectl-ai-workbook.md) | 시영 | lb에 설치, 설정, 쓰는 법 |

`cluster-deploy.sh`로 배포하면 관제 도구, 테스트 앱, Headlamp(YAML 방식)까지 함께 설치됩니다. 3번은 Helm으로 설치할 때의 기록입니다.
