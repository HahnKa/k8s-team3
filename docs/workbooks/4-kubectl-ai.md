# kubectl-ai 설치 워크북 (2026-12-29)

터미널에서 말로 물으면 kubectl 명령을 대신 만들어 실행해 주는 도구 kubectl-ai를 lb에 설치한 기록입니다. 실제로 친 명령을 순서대로 적었습니다.

| 항목 | 값 |
|---|---|
| 설치한 서버 | lb (192.168.0.232), 계정 kevin |
| 버전 | v0.0.31 (`/usr/local/bin/kubectl-ai`) |
| AI | Gemini, 모델 `gemini-3.5-flash-lite` |
| AI 키 | (보안상 생략). lb의 `~/.config/kubectl-ai/gemini.env` (권한 600), 저장소에는 없음 |
| 설정 파일 | lb의 `~/.config/kubectl-ai/config.yaml` |

Claude는 키로 직접 연결할 수 없습니다. 공식 README의 제공자는 gemini, vertexai, azopenai, openai, grok, bedrock, ollama, llama.cpp이고 Claude는 AWS Bedrock을 거칠 때만 됩니다.

## 1. 설치 전 확인

**서버: lb (192.168.0.232)**

```bash
which kubectl-ai                 # 없음
ls ~/.config/kubectl-ai          # 없음
uname -m                         # x86_64
```

## 2. 설치

**서버: lb (192.168.0.232)**

공식 한 줄 설치를 먼저 해 봤지만 실패했습니다.

```bash
curl -sSL https://raw.githubusercontent.com/GoogleCloudPlatform/kubectl-ai/main/install.sh | bash
# Failed to fetch latest release tag.
```

그래서 릴리스 파일을 직접 받아 설치했습니다. 설치 스크립트가 하는 일(받기, 풀기, `/usr/local/bin`에 넣기)과 같습니다.

```bash
cd $(mktemp -d)
curl -fsSLO https://github.com/gke-labs/kubectl-ai/releases/download/v0.0.31/kubectl-ai_Linux_x86_64.tar.gz
tar --no-same-owner -xzf kubectl-ai_Linux_x86_64.tar.gz
sudo install -m 0755 kubectl-ai /usr/local/bin/
kubectl-ai version
# version: 0.0.31
```

체크섬 파일은 `checksums.txt`라는 이름으로는 릴리스에 없어서(404) 대조하지 못했습니다.

## 3. 설정

**서버: lb (192.168.0.232)**

설정 파일 `~/.config/kubectl-ai/config.yaml`:

```yaml
llmProvider: gemini
model: gemini-3.5-flash-lite
```

키 파일 `~/.config/kubectl-ai/gemini.env` (권한 600):

```bash
export GEMINI_API_KEY=(보안상 생략)
```

로그인할 때 키를 읽도록 `~/.bashrc` 끝에 두 줄을 추가했습니다.

```bash
# kubectl-ai Gemini 키 (2026-12-29)
[ -f ~/.config/kubectl-ai/gemini.env ] && . ~/.config/kubectl-ai/gemini.env
```

친 명령:

```bash
mkdir -p ~/.config/kubectl-ai
vi ~/.config/kubectl-ai/config.yaml      # 위 내용
vi ~/.config/kubectl-ai/gemini.env       # 위 내용
chmod 600 ~/.config/kubectl-ai/gemini.env
vi ~/.bashrc                             # 끝에 두 줄 추가
```

실제로는 파일 내용을 SSH로 넘겨서 만들었고, 결과는 위와 같습니다. 모델 이름은 키로 Gemini 모델 목록을 조회해 `gemini-3.5-flash-lite`가 있는 것을 확인하고 정했습니다.

## 4. 동작 확인

**서버: lb (192.168.0.232)**

```bash
kubectl-ai --quiet "app 네임스페이스의 파드 목록을 보여줘"
```

```
  Running: kubectl get pods --namespace=app

  app 네임스페이스에 실행 중인 파드 목록입니다:
   api1-5975cb9c57-6wrlq | Running | 1/1
   api1-5975cb9c57-7cktm | Running | 1/1
   api1-5975cb9c57-zfxmx | Running | 1/1
   api2-6fc56878b5-mjnh6 | Running | 1/1
   api3-5d99896697-xpwx2 | Running | 1/1
   nginx-877fc8855-58nbj | Running | 1/1
   nginx-877fc8855-l8gff | Running | 1/1
  모든 파드가 정상적으로 Running 상태에 있습니다!
```

`kubectl get pods -n app`으로 직접 센 것과 같은 7개였습니다. 새 로그인 셸에서 키가 읽히는 것도 확인했습니다.

## 5. 쓰는 법

```bash
kubectl-ai                                        # 대화 모드
kubectl-ai --quiet "monitoring 파드 상태 알려줘"   # 한 번만 묻기
```

- lb에 kevin으로 들어오는 사람은 모두 같은 키를 씁니다. 무료 한도는 키 하나에 묶여 있습니다.
- 클러스터를 다시 올려도 lb VM을 지우지 않으면 그대로 남습니다. lb를 새로 만들면 2~3번을 다시 합니다.

### Gemini를 쓰는 이유와 한도

- kubectl-ai는 Claude를 키로 직접 연결할 수 없습니다(맨 위 설명). Ollama 같은 로컬 모델은 lb 메모리가 2GB라서 올리지 않았습니다.
- `gemini-3.5-flash-lite`의 무료 한도는 12/29 AI Studio 화면에서 하루 500회로 보였습니다. 그날 화면 기준이고 바뀔 수 있습니다.
- Headlamp의 AI Assistant는 Claude를 씁니다([Headlamp 워크북 12절](3-headlamp.md)). 서로 다른 키라서 한도를 나눠 쓰지 않습니다.

### 12/30 상태

- 12/30 15시 실측에서 lb에 kubectl-ai 0.0.31과 설정(`gemini-3.5-flash-lite`)이 그대로 있었습니다.
- kubectl-ai는 lb의 kubeconfig로 클러스터에 접속합니다. 12/30 16시쯤 클러스터를 회수했으므로, 다시 배포해 lb의 kubectl이 될 때 kubectl-ai도 다시 됩니다. 재배포 뒤에 직접 돌려 보지는 않았습니다.
- lb가 전체 구성에서 어디에 있는지는 [인프라 · 제어 흐름도](../diagrams/team3-infra-control-flow.png)에 있습니다.

## 6. 지우기

```bash
sudo rm /usr/local/bin/kubectl-ai
rm -rf ~/.config/kubectl-ai
vi ~/.bashrc      # 끝의 kubectl-ai 두 줄 삭제
```

## 7. 겪은 일

| 증상 | 원인 | 해결 |
|---|---|---|
| 공식 설치 스크립트가 `Failed to fetch latest release tag.` | 저장소가 `GoogleCloudPlatform/kubectl-ai`에서 `gke-labs/kubectl-ai`로 옮겨져, 스크립트가 부르는 GitHub API가 "Moved Permanently"를 돌려줌(직접 호출해 확인). 스크립트의 curl이 옮겨진 주소를 따라가지 않는 것으로 추측 | 옮겨진 저장소의 릴리스 파일을 직접 받아 설치 |

## 출처

- kubectl-ai 공식 저장소: https://github.com/GoogleCloudPlatform/kubectl-ai (지금은 https://github.com/gke-labs/kubectl-ai 로 연결됨)
- v0.0.31 릴리스: https://github.com/gke-labs/kubectl-ai/releases/tag/v0.0.31
