# 3팀 설계도 모음

대표 그림(인프라 · 제어 흐름도, 모니터링 구조도)은 [README](../../README.md#설계도)에 있습니다.

## 네트워크 흐름도 (아이콘)

nginx 파드가 api1 서비스를 이름으로 불러 api1 파드에 닿기까지의 길을 노드와 네임스페이스 위에 그렸습니다 (예찬). Calico VXLAN, kube-proxy IPVS를 쓰며, 파드 위치는 12/30 확인 기준입니다.

![3팀 서비스 네트워크 흐름도](team3-network-flow-icons.png)

원본: [team3-network-flow-icons.drawio](team3-network-flow-icons.drawio)

## 네트워크 흐름도 (상자 그림)

같은 길을 단계별 설명과 함께 그린 처음 버전입니다.

![3팀 네트워크 흐름도](team3-network-flow-preview.png)

원본: [team3-architecture-with-network.drawio](team3-architecture-with-network.drawio) (2페이지)

## 초기 전체 설계도

12/29 리허설 시점의 그림입니다. PC별 VM 배치와 사양, IP 대역을 볼 수 있습니다.
VM 9대의 사양은 12/31에 다시 확인한 값과 같습니다. 그림의 harbor 디스크 64GB는 루트(/) 크기이고 디스크 전체는 100GB입니다.

![3팀 설계도](team3-architecture-preview.png)

원본: [team3-architecture-with-network.drawio](team3-architecture-with-network.drawio) (1페이지)
