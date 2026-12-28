# 오류 해결 기록

## 1. 192.168.0.235 IP 충돌 (2026-12-28)

- **증상:** master3용 `.235`에 이미 ping 응답이 있었습니다.
- **찾은 방법:** `arp -a 192.168.0.235`로 MAC을 확인했습니다(`08:00:27`은 VirtualBox VM). 그 MAC의 VM을 찾았습니다.
- **원인:** DHCP가 아니라 다른 Rocky VM에 `.235`가 고정 IP(`ipv4.method manual`)로 적혀 있었습니다. MAC을 새로 만들어도 그대로였습니다.
- **해결:** 그 VM의 어댑터를 NAT로 바꾸고 자동 할당으로 전환했습니다(`10.0.2.15`).

```bash
nmcli -f ipv4.method,ipv4.addresses con show enp0s3
nmcli con mod enp0s3 ipv4.method auto ipv4.gateway "" ipv4.addresses "" ipv4.dns ""
nmcli con down enp0s3 && nmcli con up enp0s3
```

## 2. 첫 배포 실패: `api.team3`를 찾지 못함 (2026-12-28)

```
dial tcp: lookup api.team3 on 127.0.0.53:53: no such host
```

- **증상:** 17분 49초 뒤 master1~3이 실패했습니다(join용 kubeadm 토큰 생성 단계).
- **원인:** 노드의 `/etc/hosts`에 `api.team3`가 없었습니다.
- **당시 해결:** 설정에서 이름을 빼고 IP로 다시 배포해 11분 28초에 성공했습니다(failed=0).
- **앞으로:** [infra 문서 8-1](../infra/team3-vm-setup.md)대로 노드 `/etc/hosts`에 등록하고 이름 방식을 씁니다. **리허설에서 검증 예정**입니다. 저장소의 설정은 이름 방식이라, 지금 떠 있는 클러스터의 설정(IP 방식)과 다릅니다.
- IP 방식으로 되돌리려면 `kubespray/team3-5w/group_vars/all/zz-team3.yml`에서 `apiserver_loadbalancer_domain_name` 줄을 지웁니다.

## 3. 스냅샷이 안 끝나고, 끈 VM이 다시 켜짐 (2026-12-28)

- **증상:** 라이브 스냅샷이 오래 걸렸고, 끈 VM이 다시 켜지거나 "세션 잠김"이 떴습니다.
- **추정 원인:** 다른 PC에서 명령어로 돌리던 스냅샷 작업이 VM을 끄고 찍은 뒤 다시 켠 것으로 보입니다(확정하지 않음).
- **해결:** 작업을 멈추고 9대를 모두 끈 상태에서 PC마다 `VBoxManage snapshot <VM> take before-deploy`를 실행했습니다.
- **앞으로:** 스냅샷과 배포는 한 사람만 만지고, 시작 전에 팀에 알립니다.
