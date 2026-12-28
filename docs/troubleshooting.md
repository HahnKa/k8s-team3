# 오류 해결 기록

## 1. 192.168.0.235 IP 충돌

- **원인:** 다른 Rocky VM에 `192.168.0.235`(master3의 IP)가 고정 IP로 적혀 있었습니다.
- **찾은 방법:** MAC 주소로 해당 VM을 찾았습니다.
- **해결:** 그 VM의 네트워크를 NAT와 자동 할당으로 바꿨습니다.

## 2. 첫 배포 실패: `api.team3`를 찾지 못함 (2026-12-28)

```
dial tcp: lookup api.team3 on 127.0.0.53:53: no such host
```

- **증상:** 17분 49초 뒤 master1~3이 실패했습니다(join용 kubeadm 토큰 생성 단계).
- **원인:** 노드의 `/etc/hosts`에 `api.team3`가 없었습니다.
- **당시 해결:** 설정에서 이름을 빼고 IP로 다시 배포해 11분 28초에 성공했습니다(failed=0).
- **앞으로:** [infra 문서 8-1](../infra/team3-vm-setup.md)대로 노드 `/etc/hosts`에 등록하고 이름 방식을 씁니다. **리허설에서 검증 예정**입니다. 저장소의 설정은 이름 방식이라, 지금 떠 있는 클러스터의 설정(IP 방식)과 다릅니다.
- IP 방식으로 되돌리려면 `kubespray/team3-5w/group_vars/all/zz-team3.yml`에서 `apiserver_loadbalancer_domain_name` 줄을 지웁니다.
