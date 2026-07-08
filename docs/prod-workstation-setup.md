---
title: "Prod 워크스테이션 셋업 가이드"
subtitle: "Windows 11 Pro for Workstations + RAID 0 + Docker + Caddy + dev-workspace 자동 셋업"
author: "leeseunghyeon-eralish"
date: "2026-07-08"
lang: "ko"
---

# 1. 개요

## 목적

현재 1대 워크스테이션에서 **개발 (worktree dev) + 배포 (worktree stable)** 를 동시 운영하다 보니:

- 메모리 OOB (Out-Of-Bounds) 자주 발생
- 서비스가 난잡하게 구동
- dev 작업 시 stable 트래픽 지연

**해결**: 동일 스펙 워크스테이션 1대 추가 → 정통 dev / prod 분리.

## 두 워크스테이션 역할

| 항목 | 기존 (Dev workstation) | 신규 (Prod workstation) |
|---|---|---|
| 이 문서의 대상 | X | ✅ |
| 역할 | 개발 (worktree, IDE, Claude Code) | 배포 (main branch pull → build → deploy) |
| 구동 프로젝트 | 다중 (본인 활용) | cir-forensic / cir-cti / cir-pentest / task-management (4개) |
| Caddy | dev 로컬만 | **LAN 팀 접근 + DNS 서버 겸용** |
| Docker | 개인 사용 | 24/7 stable 서비스 |
| Storage | 기본 | **D + E 드라이브 RAID 0** (포렌식 Disk IO 대비) |
| CI/CD | X | GitHub Actions build/deploy pipeline pull |
| SBOM/CVE | X | cir-devsecops-platform + GitHub Advisory 파이프라인 통합 |

## 배포 흐름

```
[Dev workstation]                     [GitHub]                    [Prod workstation]
   develop → feature branch                                              ↑
   commit + push  ──────────────→  branch          
   PR open        ──────────────→  main merge  ──→ GitHub Actions
                                                        │  build + SBOM + CVE scan
                                                        │  Docker image push OR
                                                        │  release artifact
                                                        ↓
                                                    Prod webhook / pull
                                                        └────────────→ docker compose pull + up
```

**팀 사용자** = Prod workstation 의 Caddy 로 접근 (`http://cir-forensic.internal`, `http://cir-cti.internal` 등).

---

# 2. 아키텍처 다이어그램

```
                        LAN (사무실 Wi-Fi)
                              │
        ┌─────────────────────┼──────────────────────┐
        │                     │                       │
   Dev workstation      Prod workstation         팀원 PC 3-N대
   (본인 개발)          (24/7 서비스)             (Prod 접근만)
        │                     │
        │                     │  Caddy :80 + :8443
        │                     │  ┌───────────────────────┐
        │                     ├──┤ CoreDNS :53 (LAN DNS) │
        │                     │  └───────────────────────┘
        │                     │
        │                     │  4 프로젝트 stable:
        │                     │   - cir-forensic (:8086)
        │                     │   - cir-cti      (:8089)
        │                     │   - cir-pentest  (:8087)
        │                     │   - task-management (:8085)
        │                     │
        │  git push origin    │
        └────────→ GitHub ────┘
                        (Actions build + SBOM + CVE, deploy)
```

**핵심 원칙**: Dev = 편집자, Prod = 서비스 제공자. 두 대의 역할이 겹치지 않음.

---

# 3. 사전 준비 체크리스트

이 문서를 프린트해서 옆에 두고 순서대로 진행하세요.

## 물리적 준비

- [ ] 신규 워크스테이션 (전원 케이블, 모니터, 키보드, 마우스, LAN 케이블 연결)
- [ ] USB 메모리 (8 GB 이상, Windows 11 부팅용)
- [ ] 유선 LAN 연결 (설치 중 Windows Update 다운로드 위해 권장. Wi-Fi 도 가능하지만 유선 안정적)

## 소프트웨어 준비

- [ ] **Windows 11 Pro for Workstations 라이선스 키** 확보
  - Home 대신 Pro for Workstations 권장 (RAM 6TB, CPU 코어 무제한, ReFS 지원, 원격 데스크톱 호스트 가능)
  - 라이센스 없으면 Pro 라이선스로도 진행 가능 (일부 기능 제약)
- [ ] Windows 11 ISO 파일 (Microsoft 공식 다운로드)
- [ ] **Rufus** (또는 Media Creation Tool) — USB 부팅 미디어 만들기 위해 Dev 워크스테이션에서 준비

## 정보 준비 (확정값)

- [x] Prod 워크스테이션의 **고정 IP**: **`10.77.90.3`**
- [x] Dev 워크스테이션 IP (참고): **`10.77.90.1`**
- [x] **컴퓨터 이름**: **`cirtech`**
- [ ] **관리자 계정 이름/암호** 결정 (설치 중 입력)
- [ ] LAN 게이트웨이 IP 확인 (예: `10.77.90.254` 또는 라우터 설정에 따라)
- [ ] Dev 워크스테이션의 사용자 정보 (GitHub 로그인용 SSH 키 or Personal Access Token) 준비

---

# 4. 하드웨어 사전 점검

## 4.1 드라이브 확인

Prod 워크스테이션의 드라이브 구성 (사용자 언급):

- **C 드라이브** — 부팅 (Windows 11 설치)
- **D 드라이브** — RAID 0 대상 (스트라이프)
- **E 드라이브** — RAID 0 대상 (스트라이프)

⚠ **RAID 0 원칙**: 부팅 드라이브 (C) 는 RAID 0 대상에서 **제외**. C 는 별도 Windows 부팅용, D+E 만 RAID 0 로 묶어서 **포렌식 데이터 저장 볼륨** 만들기.

## 4.1.1 ⚠ 자주 묻는 질문: C 드라이브도 포맷되는가?

**답: 아니오. Windows Storage Spaces 사용 시 C 드라이브는 절대 건드리지 않음.**

| RAID 방식 | C 드라이브 영향 | Windows 재설치 필요? |
|---|---|---|
| **★ Windows Storage Spaces (이 문서 선택)** | 안 건드림 | ❌ 불필요 |
| Intel RST (BIOS-level RAID) | SATA mode 변경 시 부팅 실패 | ✅ 필요 |
| 하드웨어 RAID 카드 | driver 설치 방식 따라 다름 | 케이스별 |

**절차 재확인**:

1. Windows 11 을 C 드라이브에 정상 설치 완료 (D/E 는 초기 부팅용으로 그대로 방치)
2. 부팅 후 **Storage Spaces GUI** 로 D+E 만 골라서 RAID 0 볼륨 (F:) 생성
3. C 드라이브는 이 과정에서 **한 번도 관여 안 함**. Windows OS + 개인 설정 완전 유지

**주의 사항 1개**: D 또는 E 에 이미 저장된 데이터가 있으면 Storage Spaces 편입 시 초기화됨. 새 드라이브 (빈 상태) 라면 문제 없음. 편입 전 확인.

## 4.2 드라이브 종류 확인 (Dev 워크스테이션에서 사전 조사)

Prod 워크스테이션의 D+E 가 **같은 성능** (같은 종류/용량/속도) 인지 확인. RAID 0 는 가장 느린 드라이브 속도에 맞춰짐.

권장:
- NVMe SSD 2개 — 최고 성능 (Disk IO 큰 포렌식 워크로드에 적합)
- SATA SSD 2개 — 중간
- HDD — 비추 (포렌식 IO 감당 불가)

만약 D+E 가 다른 종류 (NVMe + SATA) 라면 RAID 0 성능 병목. **같은 사양** 인지 확인.

## 4.3 RAM/CPU 확인 (참고)

Docker 컨테이너 4개 (Caddy + CoreDNS + Postgres + OpenSearch) + BE Spring bootRun 4개 = 최소 32GB RAM 권장, 64GB+ 여유. CPU 8코어 이상.

---

# 5. RAID 0 전략 결정

## 5.1 3가지 옵션 비교

| 옵션 | 방식 | 장점 | 단점 | 추천 |
|---|---|---|---|---|
| **A. Windows Storage Spaces** | OS-level (Windows 내장) | 셋업 간단 (GUI), 유연 (드라이브 추가/제거), CPU/칩셋 무관, ReFS 파일시스템 지원 | 약간의 CPU 오버헤드 (미미), Windows 만 인식 | **★ 추천** |
| **B. Intel Rapid Storage Technology (RST/VMD)** | BIOS-level (Intel 칩셋) | 성능 약간 우수 (BIOS driver), OS 변경해도 유지 | Intel 칩셋 전용, BIOS 재설정 복잡, 드라이버 수동 로드 | 하드웨어 지원 시만 |
| **C. AMD RAIDXpert** | BIOS-level (AMD 칩셋) | AMD 전용, 성능 우수 | AMD 칩셋 전용, 셋업 복잡 | AMD 칩셋만 |
| **D. 하드웨어 RAID 카드** | 별매 PCIe 카드 | 최고 성능, OS 무관 | 비쌈, 카드 하나 fail 시 데이터 접근 불가 | 대규모 서버용, 개인 워크스테이션 과잉 |

## 5.2 이 문서의 결정: **A. Windows Storage Spaces (Simple)**

이유:
1. Windows 11 표준 기능 — 추가 소프트웨어 X
2. Intel/AMD 상관없음
3. 셋업 GUI 로 5분
4. 데이터 손실 시 (RAID 0 특성) 진단 쉬움
5. 나중에 확장 유연 (드라이브 추가 or 볼륨 재구성)

**Simple resiliency** = RAID 0 스트라이프. 데이터 리던던시 없이 성능만 극대화.

## 5.3 ⚠ RAID 0 리스크 명시

**RAID 0 = 백업 없음 + 드라이브 1개 fail 시 전체 데이터 손실**.

Prod 워크스테이션의 F: 볼륨 (D+E RAID 0) 에는:
- ✅ **저장 OK**: 포렌식 컨테이너 임시 처리 데이터, docker volume 캐시, ephemeral 로그
- ❌ **저장 금지**: 유일한 사본이 F: 에만 있는 중요 데이터 (원본 사규, 유일 백업본, DB 라이브 데이터 원본)

**필수 백업 전략** (부록 A 참조):
- Postgres 데이터는 별도 백업 (docker volume 을 C: 또는 외부 NAS 로 정기 dump)
- 컨테이너 이미지는 GitHub Registry 에서 pull 가능 → 재빌드 손쉬움
- 포렌식 원본 evidence 는 반드시 F: 외부 (별도 NAS 또는 오프라인 백업)

---

# 6. BIOS/UEFI 사전 설정

Windows 11 설치 전 BIOS 진입 (부팅 시 `Delete` 또는 `F2` — 마더보드마다 다름):

## 6.1 필수 설정

- [ ] **Secure Boot** — Enabled (Windows 11 필수)
- [ ] **TPM 2.0** — Enabled (Windows 11 필수. Firmware TPM 또는 물리적 TPM)
- [ ] **UEFI mode** — Enabled (Legacy BIOS X)
- [ ] **SATA/NVMe Mode** — **AHCI** (Storage Spaces 사용 시). Intel RST 사용하려면 "RAID" 로 변경 후 별도 진행

## 6.2 성능 설정 (선택)

- [ ] **Intel Turbo Boost / AMD Boost** — Enabled
- [ ] **XMP (RAM overclock)** — Enabled (RAM 이 XMP profile 지원 시)
- [ ] **CPU C-states** — Auto (전력 절약)

## 6.3 저장 후 재부팅

`F10` 또는 "Save & Exit" → 재부팅 → USB (Windows 11 부팅) 로 진입.

---

# 7. Windows 11 Pro for Workstations 설치

## 7.1 USB 부팅 미디어 만들기 (Dev 워크스테이션에서 사전)

**Rufus 사용**:

1. Rufus 다운로드: <https://rufus.ie>
2. USB 삽입 (8GB+)
3. Rufus 실행:
   - Device: USB 선택
   - Boot selection: "Disk or ISO image (Please select)" → Windows 11 ISO 파일 선택
   - Partition scheme: **GPT**
   - Target system: **UEFI (non-CSM)**
   - File system: **NTFS**
4. START 클릭 → 5-10분 대기

## 7.2 Prod 워크스테이션에서 USB 부팅

1. USB 삽입 → 전원 켜기
2. 부팅 메뉴 진입 (`F12` / `F8` / `Esc` — 마더보드마다 다름)
3. USB 선택 → Windows 11 설치 시작

## 7.3 Windows 11 설치 절차

### 언어/키보드
- 언어: 한국어 (또는 English)
- 시간대: 대한민국
- 키보드: Microsoft IME (또는 원하는 것)

### 라이센스 키
- Pro for Workstations 키 입력 (없으면 "I don't have a product key" 선택 후 나중에 입력)

### 에디션 선택
- **Windows 11 Pro for Workstations** 선택

### 설치 유형
- **Custom: Install Windows only (advanced)** 선택 (Upgrade X)

### 드라이브 파티션
- **C 드라이브 (부팅용)** 선택
- ⚠ **D, E 드라이브는 건드리지 않음** — 나중에 Storage Spaces 에서 RAID 0 로 묶을 것
- 필요 시 C 를 포맷 후 설치

### 설치 진행
- 파일 복사 → 자동 재부팅 여러 번 → 10-20분 대기

### 초기 계정 설정
- **Microsoft 계정 사용 X** 권장 (로컬 관리자 계정)
  - 오프라인 계정 만드는 방법: 네트워크 연결 안 된 상태에서 진행 (LAN 케이블 잠시 빼기)
  - 또는 "I don't have internet" → "Continue with limited setup"
- 사용자 이름: `admin` 또는 원하는 이름
- 암호: 강한 암호 설정
- 보안 질문 3개 설정
- **개인정보 설정**: 모두 OFF 권장 (Diagnostic data, Advertising ID, Location, etc.)

## 7.4 최초 부팅 완료

바탕화면 도착. 다음 단계 진행.

---

# 8. 초기 셋업 (필수)

## 8.1 Windows Update

`Windows 설정 → Windows Update → 업데이트 확인 → 모두 설치 → 재부팅`

**전부 완료될 때까지 반복** (2-3회 재부팅 가능). 최신 상태로 유지가 안정성 핵심.

## 8.2 컴퓨터 이름 변경

`설정 → 시스템 → 정보 → 이 PC 이름 바꾸기`

이름: **`cirtech`** → 재부팅

## 8.3 고정 IP 할당

`설정 → 네트워크 및 인터넷 → 이더넷 → IP 할당 → 편집 → 수동`

- IP 주소: **`10.77.90.3`**
- 서브넷 마스크: `255.255.255.0`
- 게이트웨이: (라우터 IP, 예: `10.77.90.254` — 실제 값은 사무실 네트워크 담당자에게 확인)
- 기본 DNS: `1.1.1.1` (Cloudflare, 나중에 Caddy CoreDNS 로 자체 대체 가능)
- 보조 DNS: `8.8.8.8` (Google)

**설치 후 확인**:
```powershell
Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.InterfaceAlias -like "*Ethernet*" }
# → 10.77.90.3 확인

ping 10.77.90.1  # Dev workstation 도달 확인
```

## 8.4 원격 데스크톱 (RDP) 활성화

Prod 워크스테이션은 대부분 사무실 구석에 두고 원격으로 접속. Pro for Workstations 는 RDP 호스트 가능.

`설정 → 시스템 → 원격 데스크톱 → 사용`

방화벽에서 RDP 포트 (3389) 자동 열림. Dev 워크스테이션에서 `mstsc` 로 `10.77.90.3` 접속 확인.

## 8.5 전원 옵션

`제어판 → 전원 옵션 → 고성능` 선택 (24/7 서비스는 절전 모드 X).

`디스플레이 끄기`, `PC 절전 모드로 전환`: 둘 다 **해제** (Never).

## 8.6 알림 등 방해 요소 제거

- Windows Update 자동 재부팅 시간 지정 (야간 새벽 3-5시 권장)
- Focus assist: 항상 활성 (Do Not Disturb)

---

# 9. Storage Spaces RAID 0 구성 (D + E → F 볼륨)

Windows 설치 완료 + 초기 셋업 후 진행.

## 9.1 Storage Spaces 진입

`설정 → 시스템 → 저장소 → 저장소 공간 관리 → 저장소 공간 관리`

또는 검색: "Storage Spaces" 또는 "저장소 공간"

## 9.2 새 저장소 풀 만들기

1. **"새 풀 및 저장소 공간 만들기"** 클릭
2. UAC 승인
3. **드라이브 선택** — D 드라이브 + E 드라이브 체크
   - ⚠ **선택한 드라이브는 초기화됨** — 데이터 백업 필수 (D, E 는 아직 사용 안 한 새 드라이브라 문제 X)
4. "풀 만들기" → 몇 초 대기

## 9.3 저장소 공간 (볼륨) 만들기

풀 생성 후:

1. "저장소 공간 만들기" 클릭
2. 설정:
   - 이름: `cirtech-data` (컴퓨터 이름과 일치. 또는 `Forensic-RAID0` 등 원하는 이름)
   - 드라이브 문자: `F:`
   - 파일 시스템: **NTFS** (호환성) 또는 **ReFS** (데이터 무결성 우수, Pro for Workstations 전용)
     - Docker Desktop volume 은 NTFS 권장 (ReFS 는 Docker 이슈 있음)
   - **탄력성 유형: 단순 (Simple)** — RAID 0 스트라이프
   - 최대 크기: (기본값 = D + E 총합, 예: 2TB + 2TB = 4TB)
3. "만들기" → 몇 초 대기

## 9.4 F: 볼륨 확인

`탐색기 → 내 PC → F: 볼륨 표시 확인`. 용량 = D + E 합계 (예: 4TB).

성능 테스트 (선택):
```powershell
# CrystalDiskMark 또는:
winsat disk -drive F
```

## 9.5 포렌식 데이터 저장 경로 결정

```
F:\forensic-data\
F:\docker-volumes\        # Docker Desktop 의 volume 이동 (선택)
F:\workspaces\            # dev-workspace 및 4 프로젝트 clone 위치
```

**Docker Desktop의 volume 위치를 F: 로 이동** (섹션 10 에서).

---

# 10. 필수 소프트웨어 설치

Windows 11 부팅 완료 + Storage Spaces RAID 0 준비 후. **winget** (Windows Package Manager) 로 일괄 설치.

## 10.1 winget 최신화

```powershell
# 관리자 PowerShell
winget upgrade --all
```

## 10.2 필수 4개 (사용자 수동 설치 필요 명시)

### Docker Desktop

```powershell
winget install --id Docker.DockerDesktop
```

설치 후 최초 실행:

- WSL2 활성화 (자동)
- Docker Desktop 설정 → Resources → **Advanced**:
  - CPUs: 8 (또는 사용 가능 절반)
  - Memory: 32 GB (RAM 총량의 절반)
  - Disk image location: `F:\docker-data\` (Storage Spaces RAID 0 볼륨으로 이동)
- Docker Desktop 재시작

### Git for Windows

```powershell
winget install --id Git.Git
```

기본 설정 그대로. 완료 후 SSH 키 생성:

```powershell
ssh-keygen -t ed25519 -C "prod-workstation@yourdomain"
# → 기본 위치 (%USERPROFILE%\.ssh\id_ed25519) 저장, passphrase 없음 (자동화 위해)
cat ~/.ssh/id_ed25519.pub
```

출력된 pub key 를 GitHub 에 등록: `Settings → SSH and GPG keys → New SSH key`. 이름은 `prod-workstation-01`.

### PowerShell 7

```powershell
winget install --id Microsoft.PowerShell
```

Windows Terminal 열고 default profile 을 PowerShell 7 로 변경.

### Claude Code CLI

```powershell
# npm 이 필요 → Node.js 먼저
winget install --id OpenJS.NodeJS.LTS
# 새 터미널 후:
npm install -g @anthropic-ai/claude-code
```

또는 공식 문서 따라. 완료 후:

```powershell
claude --version
```

`claude auth login` 으로 로그인. Anthropic API 키 or Claude Pro 계정.

## 10.3 선택 소프트웨어 (필요 시)

- **VSCode**: `winget install --id Microsoft.VisualStudioCode`
- **Java 21+** (Kotlin/Spring Boot 실행용, gradle bootRun 대신 Docker 컨테이너로 배포하면 불필요)
- **7-Zip**: `winget install --id 7zip.7zip`
- **Wireshark** (네트워크 진단): `winget install --id WiresharkFoundation.Wireshark`

---

# 11. 자동 셋업 시작 — dev-workspace clone + Claude Code

수동 필요 부분 (OS + Docker + Git + Claude) 은 여기까지. 나머지는 자동.

## 11.1 dev-workspace clone

```powershell
mkdir F:\workspaces
cd F:\workspaces
git clone git@github.com:leeseunghyeon-eralish/dev-workspace.git
cd dev-workspace
```

## 11.2 Claude Code 세션 시작

```powershell
cd F:\workspaces\dev-workspace
claude
```

새 세션 시작 시 CLAUDE.md 자동 로드. 이 문서의 뒷부분 (부록 C) 의 셋업 지시 사항 그대로 붙여넣기:

```
prod 워크스테이션 셋업 진행. dev-workspace 의 CLAUDE.md 다 읽고:

1. .env 파일 만들기 (dev-workspace/infra/.env.example 참조 + 위 계획된 값)
2. Caddy + CoreDNS profile 로 인프라 기동 (docker compose --profile proxy --profile dns up -d)
3. 4개 프로젝트 (cir-forensic-ai-be / cir-cti-* / cir-pentest-* / task-management) clone 
   in F:\workspaces\
4. 각 프로젝트의 stable branch checkout + build (gradle build)
5. 각 프로젝트의 GitHub Actions 로 CI/CD 파이프라인 안내
6. LAN 방화벽 열기 (80, 443, 8443, 8888)
7. 검증: 팀원 PC 에서 http://cir-forensic.internal 접속 테스트
```

Claude Code 가 순차적으로 진행하며 확인 필요할 때 질문.

---

# 12. 네트워크 구성 (LAN 팀 접근)

## 12.1 Windows 방화벽 열기

Prod 워크스테이션에 팀원 PC 들이 HTTP/HTTPS 접속 가능해야:

```powershell
# 관리자 PowerShell
New-NetFirewallRule -Name "Caddy-HTTP" -DisplayName "Caddy HTTP :80" -Direction Inbound -Protocol TCP -LocalPort 80 -Action Allow
New-NetFirewallRule -Name "Caddy-HTTPS" -DisplayName "Caddy HTTPS :443" -Direction Inbound -Protocol TCP -LocalPort 443 -Action Allow
New-NetFirewallRule -Name "Caddy-Team-8443" -DisplayName "Caddy Team HTTPS :8443" -Direction Inbound -Protocol TCP -LocalPort 8443 -Action Allow
New-NetFirewallRule -Name "Caddy-Team-8888" -DisplayName "Caddy Team HTTP :8888" -Direction Inbound -Protocol TCP -LocalPort 8888 -Action Allow
New-NetFirewallRule -Name "CoreDNS" -DisplayName "CoreDNS :53" -Direction Inbound -Protocol UDP -LocalPort 53 -Action Allow
```

## 12.2 팀원 PC 의 DNS 설정 안내

팀원들에게 배포할 안내:

**Windows**:
```
설정 → 네트워크 및 인터넷 → 어댑터 옵션 변경 → Wi-Fi/이더넷 우클릭 → 속성 →
IPv4 → 속성 → "다음 DNS 서버 주소 사용":
  기본 DNS: 10.77.90.3  (← Prod 워크스테이션 IP)
  보조 DNS: 8.8.8.8
```

**macOS**:
```
시스템 설정 → 네트워크 → Wi-Fi → 세부 정보 → DNS →
DNS 서버 추가: 10.77.90.3
```

**팀원 PC 에서 확인**:
```
nslookup cir-forensic.internal
→ 10.77.90.3 응답 예상

curl http://cir-forensic.internal/
→ Caddy 응답 (팀 정적 dist)
```

## 12.3 Caddy tls internal (self-signed cert for HTTPS)

팀원이 HTTPS 로 접근하려면 Caddy 의 self-signed CA cert 를 각 PC 에 신뢰 등록. Caddyfile 이 이미 `tls internal` 명시 되어 있으므로 Caddy 가 자동으로 root cert 발급/저장.

Root cert 위치 (Prod 워크스테이션 Caddy 컨테이너 안):
```
/data/caddy/pki/authorities/local/root.crt
```

이 파일을 팀원 PC 에 복사 → 신뢰된 루트 인증 기관에 등록. 자세한 방법은 팀원별 안내 별도 문서.

---

# 13. GitHub Actions CI/CD 파이프라인 (자동 배포)

## 13.1 개요

Dev 워크스테이션에서 → feature branch → PR → **main merge** → GitHub Actions 트리거 → **build + SBOM + CVE** 진단 → **Docker image push** to GitHub Container Registry → Prod 워크스테이션이 **webhook 또는 pull** 해서 자동 배포.

## 13.2 필요 GitHub Actions workflows (각 프로젝트 repo 에)

- `.github/workflows/build.yml` — build + test
- `.github/workflows/sbom.yml` — SBOM 생성 (Syft) + cir-devsecops-platform 의 CVE enrichment
- `.github/workflows/deploy.yml` — image push + Prod 알림

기존 프로젝트에 없다면 dev-workspace 의 templates/github/workflows/ 참조 (신규 프로젝트에 자동 복사됨).

## 13.3 Prod 워크스테이션의 배포 방법 3 옵션

### 옵션 A — pull 방식 (Cron 스케줄)

```powershell
# Task Scheduler 로 5분마다 실행
cd F:\workspaces\cir-forensic-ai-be
git pull origin main
docker compose pull
docker compose up -d
```

단순. 변경 감지 늦음 (5분 지연).

### 옵션 B — webhook 방식 (GitHub → Prod)

GitHub 의 webhook 설정 → Prod 워크스테이션의 receiver (예: **Adnan Hodzic/github-webhook-listener** or 간단한 Node script) → git pull + docker restart.

즉시 반영. Prod 에 webhook receiver 서비스 필요.

### 옵션 C — GitHub Actions self-hosted runner

Prod 워크스테이션에 GitHub Actions self-hosted runner 설치. GitHub 에서 workflow trigger → runner 가 Prod 에서 직접 실행. 가장 flexible.

**추천**: 옵션 C — self-hosted runner. 이유:
- Prod 방화벽 안 열어도 됨 (runner 가 outbound 만)
- GitHub Actions UI 에서 배포 상태 확인
- Failure retry / secret 관리 GitHub 표준 활용

Self-hosted runner 설치:
```
GitHub → dev-workspace repo → Settings → Actions → Runners → New self-hosted runner (Windows)
→ 안내대로 진행 (PowerShell 스크립트 실행)
```

## 13.4 SBOM + CVE 파이프라인 (cir-devsecops-platform 통합)

cir-devsecops-platform 이 이미 만들어진 도구 — GitHub Actions workflow 에 통합:

```yaml
# .github/workflows/sbom-cve.yml
name: SBOM + CVE Scan
on: [push, pull_request]
jobs:
  scan:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install devsecops CLI
        run: |
          # cir-devsecops-platform 의 pre-built binary 다운로드 or build
          ./gradlew installDist
      - name: SBOM generate (Syft)
        run: syft . -o cyclonedx-json=sbom.json
      - name: CVE enrich (CISA KEV + NVD)
        run: |
          devsecops enrich \
            --sbom sbom.json \
            --feed cisa-kev --feed nvd \
            --output findings.json
      - name: Create GitHub issue for high severity CVEs
        run: devsecops gitlab-issue-create --findings findings.json --severity high
```

자세한 config 는 cir-devsecops-platform 의 README 참조.

---

# 14. 검증 시나리오

## 14.1 Prod 워크스테이션 자체

- [ ] `docker ps` → Caddy, CoreDNS, Postgres, OpenSearch 등 모두 running
- [ ] `curl http://localhost:80` → Caddy 응답
- [ ] `curl http://localhost:53` (DNS query) → 응답

## 14.2 Prod 안의 4 프로젝트

- [ ] `curl http://cir-forensic.internal/api/v1/rules` → 200 OK (BE stable 응답)
- [ ] `curl http://cir-cti.internal/` → cir-cti-fe-stable dist 응답
- [ ] `curl http://cir-pentest.internal/` → cir-pentest-ai-dashboard dist 응답
- [ ] `curl http://taskman.internal/` (or 팀 정책에 따라)

## 14.3 팀원 PC 접근

- [ ] 팀원 PC 의 DNS 를 Prod IP 로 설정
- [ ] 팀원 PC 브라우저에서 `http://cir-forensic.internal` → dashboard 정상 로드
- [ ] HTTPS 는 Caddy root cert 신뢰 등록 후 `https://cir-forensic.internal:8443`

## 14.4 CI/CD

- [ ] Dev 워크스테이션에서 test PR → main merge → GitHub Actions build 실행
- [ ] SBOM 생성 확인 (`sbom.json` artifact)
- [ ] CVE 발견 → GitHub Issue 자동 생성
- [ ] Prod 워크스테이션 자동 pull + docker restart (옵션에 따라)
- [ ] Prod 의 새 image 로 서비스 재구동 확인

---

# 15. 트러블슈팅

## 15.1 Storage Spaces RAID 0 관련

**Q: RAID 0 볼륨 (F:) 이 다시 부팅 시 자동 mount 안 됨**

A: Storage Spaces 정상. 자동 mount 되어야 함. 만약 안 되면:
- 이벤트 뷰어 → Windows 로그 → 시스템 → "Storage Spaces" 관련 오류 확인
- 저장소 공간 관리 UI 에서 상태 확인 (Healthy 여야)
- 드라이브 하나라도 fail 이면 RAID 0 전체 fail (RAID 0 특성)

**Q: 드라이브 하나가 fail 됨. 복구 방법**

A: RAID 0 는 **복구 불가**. 백업에서 복원. F: 볼륨의 데이터는 모두 손실.

Prevention: 부록 A 의 백업 전략 준수.

## 15.2 Docker 관련

**Q: Docker Desktop 이 안 켜짐 / WSL2 오류**

A:
1. `wsl --update` (관리자 PowerShell)
2. `wsl --set-default-version 2`
3. Docker Desktop 재시작
4. 여전히 실패 시 Windows Update 최신인지 확인 (Hyper-V 필요)

**Q: Docker volume 이 C: 에 쌓임 → Storage Spaces 로 이동**

A: Docker Desktop → Settings → Resources → Advanced → Disk image location → `F:\docker-data\`. Docker 재시작.

## 15.3 Caddy 관련

**Q: 팀원이 `http://cir-forensic.internal` 접속 못 함**

A:
1. Prod IP 로 ping 통과? → 방화벽 확인
2. DNS 조회: `nslookup cir-forensic.internal` → Prod IP 응답?
   - No → 팀원 PC 의 DNS 서버 설정 재확인
   - Yes → 방화벽 포트 80 열려있나?
3. Caddy 로그: `docker logs caddy` → 요청 도달했나?

## 15.4 GitHub Actions runner 관련

**Q: self-hosted runner 가 offline**

A:
1. `Get-Service actions.runner*` → 상태 확인
2. `Restart-Service actions.runner.<repo>.<runner-name>`
3. `%LOCALAPPDATA%\actions-runner\_diag\` 로그 확인

---

# 부록 A. RAID 0 대비 백업 전략

RAID 0 는 데이터 손실 위험 → 정기 백업 필수.

## A.1 Docker volume 백업 (Postgres 등)

```powershell
# 매일 새벽 3시 (Task Scheduler)
docker exec postgres pg_dump -U postgres -F c forensic > \
  C:\backups\postgres-forensic-$(Get-Date -Format 'yyyyMMdd').dump

# 오래된 백업 30일 이상 삭제
Get-ChildItem C:\backups\*.dump | 
  Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | 
  Remove-Item
```

## A.2 별도 NAS 백업

Prod 워크스테이션의 F: 볼륨 데이터를 별도 NAS (Synology / QNAP) 또는 외부 USB 드라이브로 정기 rsync.

```powershell
# robocopy (Windows 표준)
robocopy F:\workspaces\dev-workspace\infra\out \\NAS\backups\dev-workspace-out /MIR /R:3 /W:5
```

## A.3 원본 evidence 는 F: 저장 금지

포렌식 원본 데이터는 반드시 F: 외부 (오프라인 백업 or NAS).

---

# 부록 B. Windows 11 edition 비교

| 기능 | Home | Pro | **Pro for Workstations** |
|---|---|---|---|
| 최대 RAM | 128 GB | 2 TB | 6 TB |
| 최대 CPU 코어 | 64 | 128 | 무제한 |
| ReFS 지원 | X | X | ✅ |
| Storage Spaces | ✅ | ✅ | ✅ (더 많은 옵션) |
| RDP 호스트 | X | ✅ | ✅ |
| BitLocker | X | ✅ | ✅ |
| Hyper-V | X | ✅ | ✅ |
| Group Policy | X | ✅ | ✅ |
| ECC RAM 지원 | X | X | ✅ |
| 성능 (SMB Direct) | 표준 | 표준 | 우수 |

Prod 워크스테이션은 **Pro for Workstations** 강력 추천. 없으면 Pro 로 대체 가능 (일부 기능 제약).

---

# 부록 C. 자동 셋업 스크립트 초안

Windows 설치 + 필수 소프트웨어 (Docker/Git/Claude) 설치 완료 후 실행.

```powershell
# prod-bootstrap.ps1
# 관리자 PowerShell 에서 실행

$WORKSPACE_ROOT = "F:\workspaces"

# 1. dev-workspace clone
New-Item -ItemType Directory -Force -Path $WORKSPACE_ROOT | Out-Null
cd $WORKSPACE_ROOT
git clone git@github.com:leeseunghyeon-eralish/dev-workspace.git
cd dev-workspace

# 2. .env 설정 (samples 복사)
Copy-Item infra/.env.example infra/.env

# 3. Docker Desktop 이미 실행 중이어야 함
docker info 2>&1 | Select-String "Server Version"

# 4. Docker 네트워크 + 공용 인프라 기동
cd infra
docker compose --profile proxy --profile dns --profile db --profile cache --profile search up -d

# 5. 4 프로젝트 clone
cd $WORKSPACE_ROOT
$projects = @(
    "cir-forensic-ai-be",
    "cir-forensic-ai-dashboard",  # dist 서빙용
    "cir-cti-be",
    "cir-cti-fe",
    "cir-pentest-ai-be",
    "cir-pentest-ai-dashboard",
    "task-management-be",
    "task-management-dashboard"
)
foreach ($p in $projects) {
    if (-not (Test-Path $p)) {
        git clone "git@github.com:leeseunghyeon-eralish/$p.git"
        cd $p
        git checkout main
        cd ..
    }
}

# 6. 각 BE 프로젝트 build + docker image
# (project 별 상세는 각 CLAUDE.md 참조)

# 7. LAN 방화벽 열기
New-NetFirewallRule -DisplayName "Caddy HTTP" -Direction Inbound -Protocol TCP -LocalPort 80 -Action Allow -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName "Caddy HTTPS" -Direction Inbound -Protocol TCP -LocalPort 443 -Action Allow -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName "Caddy Team HTTPS" -Direction Inbound -Protocol TCP -LocalPort 8443 -Action Allow -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName "Caddy Team HTTP" -Direction Inbound -Protocol TCP -LocalPort 8888 -Action Allow -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName "CoreDNS" -Direction Inbound -Protocol UDP -LocalPort 53 -Action Allow -ErrorAction SilentlyContinue

# 8. Claude Code 세션 시작 안내
Write-Host "`n=== 다음 단계: Claude Code 로 자동화 ==="
Write-Host "cd F:\workspaces\dev-workspace"
Write-Host "claude"
Write-Host "→ '이 워크스테이션 prod 셋업 완료. 각 BE 프로젝트 stable build + deploy 진행해줘.'"

Write-Host "`n검증: docker compose ps"
docker compose --profile proxy ps
```

이 스크립트를 `dev-workspace/scripts/prod-bootstrap.ps1` 로 저장 (미래에 재사용).

---

# 부록 D. Cheat sheet

## 자주 쓸 명령

```powershell
# Prod 서비스 상태
cd F:\workspaces\dev-workspace\infra
docker compose ps

# 특정 profile 만 재시작
docker compose --profile forensic restart

# Caddy 재로드 (Caddyfile 편집 후)
docker compose --profile proxy restart caddy

# 로그 확인
docker compose logs -f caddy
docker compose logs -f postgres

# 4 프로젝트 stable branch 업데이트
foreach ($p in "cir-forensic-ai-be", "cir-cti-be", "cir-pentest-ai-be", "task-management-be") {
    Write-Host "=== $p ==="
    cd F:\workspaces\$p
    git pull origin main
    ./gradlew build
    docker compose up -d --force-recreate
}
```

## RDP 접속 (Dev 워크스테이션 → Prod)

Dev 워크스테이션에서:
```powershell
mstsc /v:10.77.90.3 /f
```

## Prod IP 확인

Prod 워크스테이션에서:
```powershell
Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.InterfaceAlias -like "*Ethernet*" -or $_.InterfaceAlias -like "*Wi-Fi*" } | Select-Object InterfaceAlias, IPAddress
```

---

# 부록 E. 다음 단계 체크리스트

이 문서로 Prod 워크스테이션 초기 셋업 완료 후 진행할 것들:

- [ ] cir-devsecops-platform 의 GitHub Actions 통합 (SBOM+CVE)
- [ ] 자동 백업 스크립트 Task Scheduler 등록
- [ ] 팀원 PC 의 DNS 설정 배포 안내 문서 별도 작성
- [ ] Caddy root cert 팀원 배포 안내
- [ ] 모니터링 대시보드 (Grafana 등) 활성화 검토
- [ ] 알림 (Slack/Discord) 연동 검토 (Docker 헬스체크 fail, GitHub Actions 실패 등)
- [ ] AWS sentinel-cti destroy (이전 요청 pending)

---

**문서 끝** — 프린트해서 옆에 두고 순서대로 진행하세요. 각 섹션의 체크박스 (☐) 를 채우며 완료 확인.

문의: 이 문서에 없는 문제 발생 시 dev-workspace 의 `docs/prod-workstation-issues.md` 에 기록해서 다음 셋업 시 참고.
