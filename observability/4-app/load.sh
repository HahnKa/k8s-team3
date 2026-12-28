#!/bin/bash
# 요청을 계속 보냄. 멈추려면 Ctrl+C.   예: ./load.sh http://192.168.0.230
n=0
while true; do
  n=$((n + 1)); path=/; [ $((n % 10)) = 0 ] && path=/chain
  echo "$(date +%T) $path $(curl -s -m 10 "$1$path" || echo 실패)"
  sleep 0.5
done
