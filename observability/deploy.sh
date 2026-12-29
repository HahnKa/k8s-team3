#!/bin/bash
# 배포: 손으로 실행한 kubectl 명령을 순서대로 모은 것. lb에서 클러스터 설치가 끝난 뒤 실행
# (api.team3, Kubespray 설정, lb의 node-exporter는 클러스터 설치 전에 kubespray/prepare.sh로)
cd "$(dirname "$0")"

# 새 클러스터라 lb에 kubectl이나 접속 설정이 없으면 Kubespray가 만든 것을 가져옴
ART=~/kubespray/inventory/team3-5w/artifacts
if ! command -v kubectl >/dev/null && [ -f $ART/kubectl ]; then
  sudo install -m 755 $ART/kubectl /usr/local/bin/kubectl
fi
if [ -z "$KUBECONFIG" ] && [ ! -f ~/.kube/config ] && [ -f $ART/admin.conf ]; then
  mkdir -p ~/.kube && install -m 600 $ART/admin.conf ~/.kube/config
fi
if ! kubectl get nodes; then
  echo "클러스터에 접속하지 못해 멈춥니다. 예전 클러스터의 설정이 남아 있다면 새 것으로 바꾸고 다시 실행하세요:"
  echo "  install -m 600 $ART/admin.conf ~/.kube/config"
  exit 1
fi
kubectl get storageclass local-path >/dev/null || echo "주의: local-path가 없어 Prometheus, Grafana, Loki, Tempo가 Pending이 됩니다 (local_path_provisioner_enabled 확인)"

kubectl apply -f 0-namespace.yaml

# 대시보드 JSON 2개를 ConfigMap으로 등록 (Grafana가 자동으로 불러옴)
kubectl -n monitoring delete configmap grafana-dashboards --ignore-not-found
kubectl -n monitoring create configmap grafana-dashboards --from-file=dashboard.json --from-file=dashboard-resources.json

kubectl apply -f 1-metrics/ -f 2-logs/ -f 3-traces/ -f 4-app/app.yaml -f 5-headlamp/
kubectl get pods -A

echo "Headlamp: http://192.168.0.236:30005  토큰: kubectl -n headlamp create token headlamp-admin --duration=24h"
