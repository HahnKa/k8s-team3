#!/usr/bin/env bash
# Headlamp 재설치 스크립트. master1에서: sudo KUBECONFIG=/etc/kubernetes/admin.conf HOME=/home/kevin bash install.sh
# values.yaml, headlamp-admin.yaml 이 같은 폴더에 있어야 한다.
set -euo pipefail
cd "$(dirname "$0")"

helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/ 2>/dev/null || true
helm repo update headlamp

helm upgrade --install headlamp headlamp/headlamp --version 0.47.0 \
  -n headlamp --create-namespace -f values.yaml --wait --timeout 5m

kubectl apply -f headlamp-admin.yaml
kubectl -n headlamp get pods,svc -o wide

echo "접속: http://<아무 노드 IP>:30005  (예: http://192.168.0.236:30005)"
echo "토큰: kubectl -n headlamp create token headlamp-admin --duration=24h"
