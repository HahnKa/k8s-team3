#!/bin/bash
# 배포: 손으로 실행한 kubectl 명령을 순서대로 모은 것
cd "$(dirname "$0")"
kubectl apply -f 0-namespace.yaml

# 대시보드 JSON 2개를 ConfigMap으로 등록 (Grafana가 자동으로 불러옴)
kubectl -n monitoring delete configmap grafana-dashboards --ignore-not-found
kubectl -n monitoring create configmap grafana-dashboards --from-file=dashboard.json --from-file=dashboard-resources.json

kubectl apply -f 1-metrics/ -f 2-logs/ -f 3-traces/ -f 4-app/app.yaml
kubectl get pods -A
