# observability (준영)

여기에 올려 주세요.

- values 파일
- 설치 명령 (순서대로)
- 접속 주소와 확인 방법

비밀번호와 API 키는 지우고 올립니다(예: `<비밀번호>`).

## 지금 클러스터에서 알아 둘 것

- lb(`ssh kevin@192.168.0.232`)에서 `kubectl`을 씁니다. helm은 한 번 가져옵니다.
  `scp kevin@192.168.0.233:/usr/local/bin/helm /tmp/helm && sudo install -m 755 /tmp/helm /usr/local/bin/helm`
- etcd 메트릭: master 3대(.233~.235)의 2381 포트, http
- StorageClass `local-path`(기본)와 metrics-server가 설치돼 있습니다.
- 외부 IP는 192.168.0.230 하나입니다.
- 재배포하면 지워지니 명령과 values 파일은 여기에 올립니다.
