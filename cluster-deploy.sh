#!/bin/bash
# 배포: 준비 → 쿠버네티스 클러스터 → 관제 도구, 테스트 앱, Headlamp를 한 번에 설치
# lb에서 kevin으로, SSH가 끊겨도 이어지게 tmux 안에서 실행: ~/k8s-team3/cluster-deploy.sh
# 중간에 실패해 이어서 할 때: ~/k8s-team3/cluster-deploy.sh --again
set -euo pipefail
trap 'echo "실패: 위 오류를 고친 뒤 cluster-deploy.sh --again 으로 이어서 하세요." >&2' ERR

REPO=$(cd "$(dirname "$0")" && pwd)
KS=${KUBESPRAY_DIR:-$HOME/kubespray}
INV=$KS/inventory/team3-5w/inventory.ini
ART=$KS/inventory/team3-5w/artifacts
API=${API_URL:-https://192.168.0.232:6443}
export KUBECONFIG=$HOME/.kube/config

[ "$(id -u)" -ne 0 ] || { echo "sudo 없이 kevin으로 실행하세요."; exit 1; }
# 떠 있는 클러스터에 덮어 설치하지 않도록 막음
if [ "${1:-}" != "--again" ] && curl -ks -m 5 "$API/healthz" | grep -q '^ok'; then
  echo "이미 클러스터가 떠 있습니다. 새로 배포하려면 cluster-delete.sh를 먼저, 실패한 배포를 이어서 하려면 --again을 붙여 실행하세요."
  exit 1
fi
SECONDS=0

echo "=== 1/3 준비 (api.team3, Kubespray 설정, lb node-exporter)"
bash "$REPO/kubespray/prepare.sh"

echo "=== 2/3 클러스터 설치 (Kubespray cluster.yml)"
source "${KUBESPRAY_VENV:-$HOME/kubespray-venv}/bin/activate"
cd "$KS"
ansible-playbook -i "$INV" -b cluster.yml --flush-cache 2>&1 | tee install.log
# 예전 클러스터의 접속 설정이 있으면 이름을 바꿔 두고 새 것을 씀
mkdir -p ~/.kube
if [ -f "$KUBECONFIG" ] && ! cmp -s "$ART/admin.conf" "$KUBECONFIG"; then mv "$KUBECONFIG" "$KUBECONFIG.old"; fi
install -m 600 "$ART/admin.conf" "$KUBECONFIG"
echo "클러스터 설치까지 $((SECONDS / 60))분 $((SECONDS % 60))초"

echo "=== 3/3 관제 도구, 테스트 앱, Headlamp 설치"
"$REPO/observability/deploy.sh"
echo "파드가 뜰 때까지 기다립니다 (최대 10분)"
kubectl wait --for=condition=Available deployment --all -A --timeout=600s

echo "배포 끝 ($((SECONDS / 60))분 $((SECONDS % 60))초)"
