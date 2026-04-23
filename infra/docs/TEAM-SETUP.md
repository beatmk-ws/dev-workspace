# 팀원 설정 가이드 — LAN 서비스 접근 (DNS + HTTPS)

이 문서는 **팀원이 서버(192.168.20.11)의 LAN 서비스에 도메인으로 접근하고, HTTPS 환경에서 clipboard 등 secure context API를 사용**하기 위한 1회성 설정 가이드입니다.

**사용자 인터랙션을 요구하는 API (clipboard.read, getUserMedia, service worker 등)는 HTTPS 또는 `localhost`에서만 작동합니다.** 팀원 환경에서는 서비스가 LAN IP/도메인으로 접근되므로 HTTPS가 필수입니다.

## 🌐 접근 가능한 서비스

| URL | 서비스 | HTTPS |
|-----|--------|-------|
| `https://cir-forensic.internal:8443` | 포렌식 대시보드 (정적 빌드) | ✅ (이 문서 설정 필요) |
| `http://192.168.20.11:8888` | 포렌식 대시보드 (HTTP fallback) | ❌ clipboard API 미동작 |
| `http://192.168.20.11:8929` | GitLab | ❌ |
| `http://forensic.internal` | 포렌식 dev server (개발자만) | ❌ |

## 1단계 — DNS 설정 (1회)

자기 PC의 DNS 서버 목록에 **`192.168.20.11`** 을 추가합니다. 기존 DNS는 두고 우선순위만 앞에 둡니다.

### Windows 11/10

1. **설정** → **네트워크 및 인터넷** → **Wi-Fi** (또는 이더넷) → 현재 연결된 네트워크 클릭
2. **DNS 서버 할당** → **편집**
3. **수동** → **IPv4**: 켬
4. **기본 DNS**: `192.168.20.11`
5. **보조 DNS**: `1.1.1.1` (또는 기존 DNS)
6. **저장**

확인:
```powershell
nslookup cir-forensic.internal
# → Address: 192.168.20.11 이면 성공
```

### macOS

1. **시스템 설정** → **네트워크** → 현재 연결 → **자세히...** → **DNS**
2. **+** 버튼으로 `192.168.20.11` 추가 (기존 DNS 위로 이동)
3. **확인** → **적용**

확인:
```bash
scutil --dns | grep nameserver
# → nameserver[0] : 192.168.20.11
dig cir-forensic.internal
# → ANSWER SECTION에 192.168.20.11
```

### Linux (systemd-resolved)

```bash
# /etc/systemd/resolved.conf에 추가
sudo nano /etc/systemd/resolved.conf
# [Resolve] 섹션에:
#   DNS=192.168.20.11
#   FallbackDNS=1.1.1.1

sudo systemctl restart systemd-resolved
resolvectl query cir-forensic.internal
```

## 2단계 — Caddy Root CA 설치 (1회)

HTTPS 인증서는 서버의 Caddy 내장 CA가 발급합니다. 공용 CA가 아니므로 OS에 1회 신뢰 등록이 필요합니다.

서버 관리자에게 **`caddy-root-ca.crt`** 파일을 받아두세요.

### Windows

1. `caddy-root-ca.crt` 파일을 더블클릭
2. **인증서 설치...** 버튼 클릭
3. **저장 위치: 로컬 컴퓨터** 선택 → **다음** (관리자 권한 필요)
4. **인증서를 다음 저장소에 모두 배치**
5. **찾아보기...** → **신뢰할 수 있는 루트 인증 기관** 선택 → **확인**
6. **다음** → **마침**
7. 브라우저 재시작

### macOS

```bash
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain caddy-root-ca.crt
```
또는 Keychain Access.app에서:
1. **System** 키체인 선택
2. `caddy-root-ca.crt` 드래그 → 관리자 비밀번호
3. 더블클릭 → **Trust** 펼치기 → **When using this certificate: Always Trust**
4. 창 닫을 때 관리자 비밀번호

브라우저 재시작 필수.

### Linux (Ubuntu/Debian)

```bash
sudo cp caddy-root-ca.crt /usr/local/share/ca-certificates/
sudo update-ca-certificates
```

Firefox는 자체 trust store를 써서 별도 import 필요:
- Firefox 설정 → **Privacy & Security** → **View Certificates...** → **Authorities** → **Import** → `caddy-root-ca.crt` → "Trust this CA to identify websites" 체크

## 3단계 — 접속 테스트

```bash
# 1) DNS 확인
nslookup cir-forensic.internal    # 192.168.20.11로 답이 나와야 함

# 2) HTTPS 확인 (인증서 신뢰됨 확인)
curl -v https://cir-forensic.internal:8443/ 2>&1 | grep -E "subject|issuer|SSL"
# 인증서 검증 에러 없이 200 OK면 성공
```

브라우저에서 `https://cir-forensic.internal:8443/` 접속 → 🔒 자물쇠 표시 + 페이지 정상 로드 → **완료**. Ctrl+V로 이미지 붙여넣기 가능.

## 문제 해결

### DNS 해석이 안 됨 (`server can't find`)
- 서버 PC(192.168.20.11)의 CoreDNS가 기동 중인지 서버 관리자에게 확인
- 방화벽: 서버 관리자가 53/UDP, 53/TCP 허용했는지 확인
- 본인 PC에서 `ping 192.168.20.11` 가능한지 (LAN 연결 여부)

### HTTPS 인증서 경고 계속 뜸
- CA 설치 후 브라우저 **완전히 종료 후 재시작** 필요
- 시크릿 모드에서도 경고 뜨면 설치 위치가 잘못됨 (반드시 "로컬 컴퓨터" / "시스템 키체인")
- 브라우저가 시스템 trust store를 쓰지 않는 경우: Firefox는 자체 import, Chrome은 시스템 씀

### 특정 도메인만 안 됨
- CoreDNS `Corefile`에 해당 도메인이 등록됐는지 서버 관리자에게 확인
- 추가 요청: 관리자에게 "`xxx.internal` 도메인 추가 부탁" 전달

## 참고

- 이 DNS/CA 설정을 제거하려면: DNS 목록에서 `192.168.20.11` 삭제, 시스템 trust store에서 Caddy Root CA 삭제
- CA는 Caddy 내부에서 90일 갱신되지만 root CA 자체는 교체되지 않음 (한 번 설치하면 영구 유효)
