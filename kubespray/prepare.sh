#!/bin/bash
# 클러스터 설치(cluster.yml) 전 준비. lb에서 kevin으로 실행: bash ~/k8s-team3/kubespray/prepare.sh
# 여러 번 실행해도 됩니다. 마지막에 "준비 끝"이 나오면 성공입니다.
set -euo pipefail

LB_IP=192.168.0.232
NAME=api.team3
KS=${KUBESPRAY_DIR:-$HOME/kubespray}
INV=$KS/inventory/team3-5w/inventory.ini
ALL=$KS/inventory/team3-5w/group_vars/all/zz-team3.yml
K8S=$KS/inventory/team3-5w/group_vars/k8s_cluster/zz-team3.yml
trap 'echo "실패: 위 오류를 고치고 다시 실행하세요." >&2' ERR

[ "$(id -u)" -ne 0 ] || { echo "sudo 없이 kevin으로 실행하세요."; exit 1; }
ls "$INV" "$ALL" "$K8S" >/dev/null
source "${KUBESPRAY_VENV:-$HOME/kubespray-venv}/bin/activate"
cd "$KS"

echo "== 1. $NAME 이름 등록 (노드 8대 + lb)"
# 첫 배포는 노드가 이 이름을 찾지 못해 실패했음. 다른 IP로 적힌 줄이 있으면 바꿈
ansible -i "$INV" all -b -m lineinfile -a "path=/etc/hosts regexp='\s${NAME//./\\.}\s*$' line='$LB_IP $NAME'"
sudo sed -i "/[[:space:]]${NAME//./\\.}[[:space:]]*$/d" /etc/hosts
echo "$LB_IP $NAME" | sudo tee -a /etc/hosts >/dev/null

echo "== 2. Kubespray 설정"
# 값이 다르면 바꾸고, 없으면 끝에 추가
set_line() {  # 파일, 키, 값
  if grep -q "^$2:" "$1"; then
    sed -i "s|^$2:.*|$2: $3|" "$1"
  else
    printf '\n%s: %s\n' "$2" "$3" >> "$1"
  fi
  grep -H "^$2:" "$1"
}
set_line "$ALL" apiserver_loadbalancer_domain_name "\"$NAME\""
set_line "$ALL" etcd_metrics_port 2381                  # etcd 상태 수집
set_line "$K8S" local_path_provisioner_enabled true     # 관제 데이터 저장소

echo "== 3. lb에 node-exporter 설치"
# lb는 클러스터 밖이라 deploy.sh의 DaemonSet이 뜨지 않음
if ! dpkg -s prometheus-node-exporter 2>/dev/null | grep -q '^Status: install ok installed'; then
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y prometheus-node-exporter
fi

echo "== 4. 확인"
ansible -i "$INV" all -m shell -a "getent hosts $NAME | grep '^$LB_IP '"
getent hosts "$NAME" | grep "^$LB_IP "
curl -sf --retry 5 --retry-connrefused -o /dev/null http://localhost:9100/metrics
systemctl is-active haproxy

echo "준비 끝"
