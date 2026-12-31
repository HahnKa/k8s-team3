# 발표 피드백 2026-12-31

발표(14:00~14:50) 뒤에 남긴 기록입니다. 지적받은 부분은 MetalLB의 IP 공유 하나입니다.

## 내용

- **주제:** MetalLB는 포트를 다르게 하면 여러 서비스에 같은 외부 IP를 줄 수 있는지
- **강사님 의견 (전해 들은 요지):** MetalLB는 부하분산이 목적이라, IP 공유가 가능하더라도 큰 의미는 없습니다.

## 확인한 것 (MetalLB 공식 문서)

아래는 강사님 말씀이 아니라 발표 뒤에 팀이 문서로 확인한 내용입니다.

- **공유는 가능하지만 기본값은 아닙니다.** 서비스마다 `metallb.io/allow-shared-ip` annotation을 같은 값으로 붙여야 합니다.
- **조건:** 포트(프로토콜 포함)가 서로 달라야 합니다. `externalTrafficPolicy`는 둘 다 `Cluster`이거나, 두 서비스가 똑같은 파드를 가리켜야 합니다.
- **목적은 IP 절약입니다.** IP보다 서비스가 많을 때 씁니다. 분산이 더 되는 기능은 아닙니다.
- **L2 방식의 분산:** 서비스 IP의 트래픽은 노드 한 대가 모두 받고, kube-proxy가 파드로 나눕니다. 문서는 L2 방식을 부하분산보다 장애 전환(failover)에 가깝다고 설명합니다.

출처: [MetalLB Usage](https://metallb.io/usage/), [MetalLB in layer 2 mode](https://metallb.io/concepts/layer2/)

## 우리 클러스터

IP는 `192.168.0.230` 하나이고, LoadBalancer 서비스는 테스트 앱 nginx 하나입니다. 저장소 설정에는 IP 공유 annotation이 없으며, 바꾸지 않습니다.
