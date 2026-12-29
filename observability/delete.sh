#!/bin/bash
# 회수: 배포의 반대 순서. 저장된 지표와 로그도 없어짐
cd "$(dirname "$0")"
kubectl delete -f 5-headlamp/ -f 4-app/app.yaml -f 3-traces/ -f 2-logs/ -f 1-metrics/ --ignore-not-found
kubectl delete namespace monitoring logging tracing app headlamp --ignore-not-found
