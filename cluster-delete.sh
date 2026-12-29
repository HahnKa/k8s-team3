#!/bin/bash
# 회수: 테스트 앱, Headlamp, 관제 도구를 지우고 쿠버네티스 클러스터까지 없앰
# lb에서 kevin으로, SSH가 끊겨도 이어지게 tmux 안에서 실행: ~/k8s-team3/cluster-delete.sh   (-y: 확인 질문 생략)
# VM, lb의 HAProxy와 node-exporter, api.team3 이름은 남겨 두어 cluster-deploy.sh로 바로 다시 배포할 수 있음
set -euo pipefail
trap 'echo "실패: 위 오류를 확인하세요. 고친 뒤 다시 실행하면 이어서 지웁니다." >&2' ERR

REPO=$(cd "$(dirname "$0")" && pwd)
KS=${KUBESPRAY_DIR:-$HOME/kubespray}
INV=$KS/inventory/team3-5w/inventory.ini
ART=$KS/inventory/team3-5w/artifacts
export KUBECONFIG=$HOME/.kube/config

[ "$(id -u)" -ne 0 ] || { echo "sudo 없이 kevin으로 실행하세요."; exit 1; }
ls "$INV" "$KS/reset.yml" >/dev/null
source "${KUBESPRAY_VENV:-$HOME/kubespray-venv}/bin/activate"
cd "$KS"

if [ "${1:-}" != "-y" ]; then
  echo "노드 8대의 쿠버네티스와 저장된 데이터를 모두 지웁니다. 되돌리려면 스냅샷이 필요합니다."
  read -r -p "계속하려면 yes 입력: " answer
  [ "$answer" = yes ] || { echo "취소했습니다."; exit 1; }
fi
SECONDS=0

echo "== 1. 노드 접속 확인"
# 일부 노드만 지워지는 일을 막기 위해, 한 대라도 접속이 안 되면 여기서 멈춤
timeout 90 ansible -i "$INV" all -b -m ping -T 10 -o

echo "== 2. 앱, Headlamp, 관제 도구 회수"
# 이미 지웠거나 클러스터가 고장 나 접속이 안 돼도, 3번에서 클러스터째 지우므로 계속 진행
if kubectl --request-timeout=10s get nodes >/dev/null 2>&1; then
  timeout 180 "$REPO/observability/delete.sh" || echo "일부를 지우지 못했습니다. 클러스터째 지우므로 계속합니다."
else
  echo "클러스터에 접속할 수 없어 건너뜁니다."
fi

echo "== 3. 클러스터 삭제 (Kubespray reset.yml)"
ansible-playbook -i "$INV" -b reset.yml --flush-cache -e reset_confirmation=true 2>&1 | tee reset.log

echo "== 4. 남은 것 정리"
# reset.yml은 local-path가 워커 디스크에 저장한 데이터를 지우지 않음
ansible -i "$INV" kube_node -b -m file -a "path=/opt/local-path-provisioner state=absent" -o
# 없어진 클러스터의 접속 설정은 이름을 바꿔 둠 (다음 배포 때 새로 만들어짐)
for f in "$KUBECONFIG" "$ART/admin.conf"; do
  if [ -f "$f" ]; then mv "$f" "$f.old"; fi
done

echo "== 5. 확인"
ansible -i "$INV" all -b -m shell -a "test ! -e /etc/kubernetes && test ! -e /var/lib/etcd && ! systemctl is-active --quiet kubelet && echo 삭제됨" -o

echo "회수 끝 ($((SECONDS / 60))분 $((SECONDS % 60))초)"
