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
| 역할 | 개발 (dev worktree + stable worktree 병행) | 배포 전용 (stable worktree 만) |
| 구동 프로젝트 | 다중 (본인 활용) | cir-forensic / cir-cti / cir-pentest / task-management (4개) stable |
| BE 실행 방식 | gradle bootRun (host 프로세스) | **Docker image build → container 실행** |
| Caddy | dev 로컬만 | **LAN 팀 접근 + DNS 서버 겸용** |
| Docker | 개인 사용 | 24/7 stable 서비스 (BE 도 컨테이너) |
| Storage | 기본 | **D + E 드라이브 RAID 0** (포렌식 Disk IO 대비) |
| 배포 흐름 | dev worktree ↔ stable worktree 동거 | main push → self-hosted runner → 자동 재배포 |
| CI/CD | X | GitHub Actions self-hosted runner (배포 전용, outbound only) |

## 배포 흐름 (webhook = self-hosted runner)

```
[Dev workstation]              [GitHub]                    [Prod workstation]
 git push origin main  ────→  main branch update                 │
                              GitHub Actions "deploy"            │
                              workflow queued                    │
                                        │                        │
                              (Prod 의 runner service 가 outbound polling)
                                        │                        │
                                        └──── trigger ──────────→│
                                                                  ▼
                                                          runner 실행:
                                                          - git pull
                                                          - ./gradlew bootBuildImage
                                                          - docker compose -f
                                                            docker-compose.prod.yml
                                                            up -d --force-recreate
                                                                  ▼
                                                          Caddy → 새 BE 컨테이너
                                                          팀원 → cir-*.internal
                                                          (30초-2분 내 반영)
```

**팀 사용자** = Prod workstation 의 Caddy 로 접근 (`http://cir-forensic.internal`, `http://cir-cti.internal` 등).

**핵심 원칙 (2가지)**:

1. **관리 범위 분리** (dev-workspace CLAUDE.md 준수):
   - `dev-workspace` = 공용 인프라 컨테이너 (Caddy/CoreDNS/Postgres/OpenSearch/Redis/MinIO/RabbitMQ) + Caddyfile + `.env`
   - **각 BE 프로젝트** = 자기 `docker-compose.prod.yml` (BE 컨테이너 정의) + DB init + Flyway
   - Prod 워크스테이션에 dev-workspace + 각 BE + 각 FE 모두 clone

2. **자동 배포 = GitHub Actions self-hosted runner** (webhook 실질 구현):
   - Prod 에 runner service 설치 (Windows service, outbound only — 방화벽 안 열어도 됨)
   - 각 repo (BE/FE) 에 `.github/workflows/deploy.yml`
   - `main` push → runner 가 잡아서 자동 실행 → 30초-2분 내 재배포
   - GitHub Actions UI 에서 배포 로그 / 실패 알림 표준

---

## 🚀 시작 지점 (중요)

Prod 워크스테이션의 **현재 Windows 상태**에 따라 시작 섹션이 다름:

### 케이스 A — Windows 이미 설치되어 있음 (완제품 PC or 기존 사용) ← **본 셋업**

**섹션 4-7 (USB 부팅, BIOS 재설정, Windows 설치) 은 SKIP.**

바로 진행:
- 섹션 4 (하드웨어 확인 — D/E 드라이브 상태만 점검)
- 섹션 5 (RAID 0 전략 — 결정 사항만 재확인)
- **섹션 8 부터 실제 셋업 시작** (초기 셋업 → Storage Spaces → 소프트웨어 설치 → 자동 셋업 순)

USB 부팅 미디어 만들 필요 없음. BIOS 재설정 필요 없음. Storage Spaces 는 OS-level 이라 Windows 실행 중에 GUI 로 D+E RAID 0 생성 가능 (5분 작업, 재부팅 X).

### 케이스 B — Windows 없음 (백지 상태)

섹션 3 → 4 → 5 → 6 → 7 → 8 → … 순서대로 전부 진행. USB 부팅 미디어 필요.

---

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
        │  git push origin    │  self-hosted runner
        └────────→ GitHub ────┘  (outbound only, no port open)
                        (Actions deploy workflow)
```

**핵심 원칙**: Dev = 편집자, Prod = 서비스 제공자. 두 대의 역할이 겹치지 않음.

---

# 3. 사전 준비 체크리스트

이 문서를 프린트해서 옆에 두고 순서대로 진행하세요.

## 물리적 준비

- [ ] Prod 워크스테이션 (전원, 모니터, 키보드, 마우스, LAN 케이블 연결)
- [ ] 유선 LAN 연결 (Wi-Fi 도 가능하지만 유선 안정적)
- [ ] (**케이스 B 만**) USB 메모리 8GB+ (Windows 11 부팅용)

## 소프트웨어 준비

- [ ] (**케이스 A 만**) 기존 Windows 상태 확인:
  - Windows Update 최신인지
  - 사용자 계정 관리자 권한 있는지
  - D/E 드라이브에 지워도 되는 데이터인지 (RAID 편입 시 초기화)
- [ ] (**케이스 B 만**) Windows 11 Pro for Workstations 라이센스 키
- [ ] (**케이스 B 만**) Windows 11 ISO 파일 + Rufus (dev workstation 에서 USB 부팅 미디어 제작)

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

# 6. BIOS/UEFI 사전 설정 (케이스 B 만 — Windows 재설치 시)

> ⚠ **케이스 A (Windows 이미 설치) 는 이 섹션 SKIP.** Storage Spaces 사용은 BIOS 재설정 불필요.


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

# 7. Windows 11 Pro for Workstations 설치 (케이스 B 만)

> ⚠ **케이스 A (Windows 이미 설치) 는 이 섹션 SKIP** — 섹션 8 부터.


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

# 8. 초기 셋업 (필수)  ← **케이스 A 시작 지점**

> 케이스 A (Windows 이미 설치) 는 여기부터 순차 진행. 기존 계정으로 로그인 → 이 섹션의 각 항목이 이미 되어있는지 확인 후 미비한 것만 조치.

## 8.0 (케이스 A) 기존 상태 점검 — 시작 전 5분

이미 Windows 있는 상황에서 다음 상태 확인 후 진행:

```powershell
# 관리자 PowerShell
whoami                                    # 관리자 계정인지
Get-ComputerInfo | Select CsName, OSVersion, WindowsProductName
Get-Disk | Format-Table Number, FriendlyName, HealthStatus, PartitionStyle, Size
Get-Volume | Format-Table DriveLetter, FileSystemLabel, SizeRemaining, Size, HealthStatus
```

**확인 사항**:
- OS: Windows 11 Pro / Pro for Workstations (Home 이면 Storage Spaces 기본 기능은 되지만 ReFS X)
- Disk 3개 (C 부팅 + D/E RAID 대상) 인식 상태 healthy
- D/E 에 지워도 되는 데이터인지 (필요 시 백업 먼저)

**D/E 에 데이터 있으면**: 다른 위치로 backup 후 진행. RAID 편입 시 초기화됨.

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

- **VSCode**: `winget install --id Microsoft.VisualStudioCode` (로그 편집/트러블슈팅 용)
- **7-Zip**: `winget install --id 7zip.7zip`
- **Wireshark** (네트워크 진단): `winget install --id WiresharkFoundation.Wireshark`

## 10.4 Prod 에서 설치 X (Dev workstation 과 다른 점)

Dev workstation 은 gradle bootRun 위해 JDK 필요. **Prod 는 BE 를 Docker 컨테이너로 실행**하므로:

- ❌ JDK (Liberica/OpenJDK) — 컨테이너 안에서 build 시 다운로드, host 에 불필요. 단 `./gradlew bootBuildImage` 로 build 하려면 gradle 이 JDK 필요 — **Docker Desktop 기반 buildpacks 방식이므로 host JDK 는 여전히 필요** (하나 예외).
  - **결론**: Liberica JDK 25 or OpenJDK 21 필요 (bootBuildImage 실행 위해). `winget install --id BellSoft.LibericaJDK.21.Full` 정도.
- ❌ IntelliJ / Eclipse — IDE 는 Dev workstation 만
- ❌ Node.js (프로젝트 FE 개발용) — 정적 dist 만 Caddy 로 서빙, host 에 Node 불필요. **Claude Code CLI 위해서만** Node 필요 (10.2 참조).

## 10.5 재배포용 JDK 설치

```powershell
winget install --id BellSoft.LibericaJDK.21.Full
# 또는 프로젝트가 Java 25 요구 시:
winget install --id BellSoft.LibericaJDK.25.Full
```

프로젝트별 요구 버전은 각 프로젝트의 `build.gradle.kts` 의 `jvmToolchain` 확인. cir-forensic 은 25.

## 10.6 GitHub Actions self-hosted runner (배포 자동화 핵심)

**설치는 dev-workspace clone 후**. 각 repo (BE 4개 + FE 4개) 마다 runner 하나씩 등록 → Windows service 로 등록되어 재부팅 후 자동 시작.

구체 절차는 **섹션 13.6 참조**. 자동 등록 스크립트는 부록 C 의 `install-github-runners.ps1` 참조.

Runner 설치 후 Windows 방화벽 열 필요 없음 (outbound only). `pat` 은 매 repo 마다 각각.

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

새 세션 시작 시 CLAUDE.md 자동 로드. Prod 셋업 지시:

```
prod 워크스테이션 셋업 진행. dev-workspace 의 CLAUDE.md 다 읽고:

1. .env 파일 만들기 (dev-workspace/infra/.env.example 참조)
   - Prod 컴퓨터: cirtech (IP 10.77.90.3). Dev workstation 은 10.77.90.1.

2. 공유 인프라 컨테이너 기동:
   docker compose --profile proxy --profile dns \
                  --profile db --profile cache --profile search \
                  up -d
   (Caddy + CoreDNS + Postgres + Redis + OpenSearch)

3. 4개 프로젝트 clone (main branch, F:\workspaces\ 하위):
   - cir-forensic-ai-be, cir-forensic-ai-dashboard
   - cir-cti-be, cir-cti-fe
   - cir-pentest-ai-be, cir-pentest-ai-dashboard
   - task-management-be, task-management-dashboard

4. 각 BE 프로젝트 Docker 이미지 build:
   ./gradlew bootBuildImage --imageName=<project-name>:stable

5. 각 FE 프로젝트 정적 dist build:
   npm ci && npm run build
   → dist/ 를 Caddy volume mount 로 연결

6. docker-compose.yml 의 prod-be profile 로 BE 컨테이너 기동:
   docker compose --profile prod-be up -d

7. LAN 방화벽 열기 (80, 443, 8443, 8888, 53 UDP)

8. 검증: 로컬 curl → 팀원 PC 에서 http://cir-forensic.internal 접속 테스트
```

Claude Code 가 순차 진행하며 결정 필요 시 질문.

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

# 13. 배포 파이프라인 (GitHub Actions self-hosted runner)

## 13.1 개요

`git push origin main` → **즉시 자동 재배포** (webhook 효과). 구현: **GitHub Actions self-hosted runner** 를 Prod 워크스테이션에 설치.

**왜 self-hosted runner** (순수 webhook receiver 대신):

| 항목 | Raw webhook | ★ **self-hosted runner** |
|---|---|---|
| 방화벽 | Inbound port 필요 | **Outbound only** — 안 열어도 됨 |
| 배포 로그 | 자체 파일 | GitHub Actions UI |
| 실패 알림 | 자체 구현 | GitHub 이 이메일 발송 |
| Secret 관리 | 자체 구현 | GitHub 표준 (Actions secrets) |
| Retry | 자체 구현 | GitHub 표준 |
| 셋업 난이도 | 중 | **낮음** (PowerShell 스크립트 1개) |

## 13.2 관리 범위 분리 (재확인)

- **`dev-workspace/infra/docker-compose.yml`** — 공용 인프라만: Caddy, CoreDNS, Postgres, Redis, OpenSearch, MinIO, RabbitMQ. **BE 컨테이너 정의 X**.
- **각 BE 프로젝트에 `docker-compose.prod.yml`** — 자기 BE 컨테이너 정의 (Paketo 이미지, port, env, depends_on).
- **각 FE 프로젝트에 `.github/workflows/deploy.yml`** — main push 시 `npm run build` → Caddy volume 위치에 `dist/` sync.

## 13.3 BE 프로젝트별 `docker-compose.prod.yml` (예시: cir-forensic-ai-be)

각 BE repo 의 루트에 신설:

```yaml
# cir-forensic-ai-be/docker-compose.prod.yml
services:
  cir-forensic-be:
    image: cir-forensic-be:stable      # Paketo 가 build 한 이미지
    container_name: cir-forensic-be
    ports:
      - "8086:8080"                    # Caddy 가 host.docker.internal:8086 로 proxy
    environment:
      SPRING_PROFILES_ACTIVE: local,stable
      # 공용 인프라는 host.docker.internal 로 접근 (dev-workspace 컨테이너 network 와 분리)
      SPRING_DATASOURCE_URL: jdbc:postgresql://host.docker.internal:5432/forensic
      SPRING_DATASOURCE_USERNAME: forensic
      SPRING_DATASOURCE_PASSWORD: forensic_dev
      SPRING_REDIS_HOST: host.docker.internal
      SPRING_ELASTICSEARCH_URIS: http://host.docker.internal:9200
    extra_hosts:
      - "host.docker.internal:host-gateway"   # Linux/WSL2 호환
    restart: unless-stopped
```

**주의**:
- Caddy 는 dev workstation 과 동일하게 `host.docker.internal:8086` 로 proxy → **Caddyfile 편집 불필요**
- BE 컨테이너에서 postgres 등 공용 인프라도 `host.docker.internal:5432` 로 접근 (dev-workspace 의 postgres 는 host port 5432 publish 됨)

동일 패턴 3 BE 반복: `cir-cti-be` (:8089), `cir-pentest-ai-be` (:8087), `task-management-be` (:8085).

## 13.4 각 BE repo 의 `.github/workflows/deploy.yml`

```yaml
# cir-forensic-ai-be/.github/workflows/deploy.yml
name: Deploy to Prod (cirtech)
on:
  push:
    branches: [main]
  workflow_dispatch:            # 수동 트리거도 가능

jobs:
  deploy:
    runs-on: [self-hosted, Windows, prod-cirtech]   # runner label
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Build image (Paketo bootBuildImage)
        shell: pwsh
        run: |
          .\gradlew.bat bootBuildImage `
            --imageName=cir-forensic-be:stable

      - name: Recreate container
        shell: pwsh
        run: |
          docker compose -f docker-compose.prod.yml up -d --force-recreate
          docker compose -f docker-compose.prod.yml logs --tail 30

      - name: Health check
        shell: pwsh
        run: |
          Start-Sleep -Seconds 30
          $r = Invoke-WebRequest http://localhost:8086/actuator/health -UseBasicParsing -TimeoutSec 10
          if ($r.StatusCode -ne 200) { throw "Health check failed: $($r.StatusCode)" }
          Write-Host "✅ cir-forensic-be healthy"
```

동일 패턴 3 BE + FE 반복.

## 13.5 FE 프로젝트 workflow (Caddy volume 로 dist sync)

```yaml
# cir-forensic-ai-dashboard/.github/workflows/deploy.yml
name: Deploy dist to Prod (cirtech)
on:
  push:
    branches: [main]
  workflow_dispatch:

jobs:
  deploy:
    runs-on: [self-hosted, Windows, prod-cirtech]
    steps:
      - uses: actions/checkout@v4
      - name: npm ci + build
        shell: pwsh
        run: |
          npm ci
          npm run build
      - name: Sync dist to Caddy volume
        shell: pwsh
        run: |
          # Caddy volume mount 대상 위치 (docker-compose.yml 의 volumes 참조)
          $CADDY_DIST = "F:\workspaces\cir-forensic-ai-dashboard-stable\dist"
          New-Item -ItemType Directory -Force -Path $CADDY_DIST | Out-Null
          Copy-Item -Recurse -Force "dist\*" $CADDY_DIST
          # Caddy 는 volume 변경 감지 (재시작 불필요)
```

## 13.6 self-hosted runner Prod 워크스테이션 설치

각 repo (BE 4개 + FE 4개 = 8개) 마다 runner 등록.

### 13.6.1 GitHub 에서 registration token 받기

각 repo → **Settings** → **Actions** → **Runners** → **New self-hosted runner** → OS: Windows, Architecture: x64

**⚠ 이 페이지의 registration token 은 1시간 유효**. Prod 에서 실행할 때 아직 유효한지 확인.

### 13.6.2 Prod 워크스테이션에서 runner 설치 (repo 마다)

```powershell
# 관리자 PowerShell
$OWNER = "leeseunghyeon-eralish"
$REPO  = "cir-forensic-ai-be"             # 각 repo 마다
$TOKEN = "AXXXXXXXXXXXXXXXXX"              # GitHub 페이지에서 복사 (1시간 유효)
$RUNNER_VERSION = "2.328.0"                # 최신 확인: github.com/actions/runner/releases
$RUNNER_DIR = "C:\actions-runner-$REPO"

New-Item -ItemType Directory -Force -Path $RUNNER_DIR | Out-Null
Set-Location $RUNNER_DIR

# 다운로드 + 압축 해제
Invoke-WebRequest -Uri "https://github.com/actions/runner/releases/download/v$RUNNER_VERSION/actions-runner-win-x64-$RUNNER_VERSION.zip" `
  -OutFile "runner.zip"
Expand-Archive -Path runner.zip -DestinationPath . -Force
Remove-Item runner.zip

# Configure (Windows service 로 등록)
.\config.cmd `
  --url "https://github.com/$OWNER/$REPO" `
  --token $TOKEN `
  --name "cirtech-$REPO" `
  --labels "self-hosted,Windows,prod-cirtech" `
  --runasservice `
  --unattended

# Service 시작
.\svc install
.\svc start

# 상태 확인
Get-Service "actions.runner.$OWNER-$REPO.cirtech-$REPO"
```

8 repo 반복. `scripts/install-github-runners.ps1` 로 automation (부록 C 참조).

### 13.6.3 Runner 상태 확인

GitHub → 각 repo → Settings → Actions → Runners → `cirtech-<repo>` 가 **Idle** 상태여야 정상.

## 13.7 첫 배포 트리거

Runner 설치 완료 후, 각 repo 에서 workflow 를 처음 한 번 트리거:

**방법 A** — GitHub UI 에서 Actions → Deploy workflow → **Run workflow** (workflow_dispatch)

**방법 B** — main 에 빈 커밋:
```powershell
cd F:\workspaces\cir-forensic-ai-be
git commit --allow-empty -m "chore: trigger initial prod deploy"
git push origin main
```

이후 main 에 push 하면 자동으로 재배포됨.

## 13.8 Caddy routing 재사용

Dev workstation 의 Caddyfile 그대로 사용. Caddy 는 `host.docker.internal:8086` 로 proxy 하는데, Prod 에서도 BE 컨테이너의 published port 가 `:8086` → **Caddyfile 편집 불필요**.

## 13.9 트러블슈팅

- **Runner offline**: `Get-Service actions.runner.*` 확인, `Restart-Service` 로 재시작
- **bootBuildImage 실패**: Docker daemon running 상태 확인, Paketo builder image 다운로드 완료 여부
- **컨테이너 즉시 종료**: `docker compose -f docker-compose.prod.yml logs` — DB 접속 (`host.docker.internal:5432`) 되는지, profile 활성 여부, 공용 인프라 컨테이너 up 여부
- **Registration token expired**: GitHub 에서 새로 발급 후 `config.cmd remove` → 재등록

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

## 14.4 자동 배포 (self-hosted runner)

- [ ] 각 repo GitHub Settings → Actions → Runners 에 `cirtech-<repo>` **Idle** 상태 확인
- [ ] Dev workstation 에서 test 커밋 → `git push origin main`
- [ ] GitHub Actions UI 에서 workflow 자동 실행 확인 (queued → in progress → success)
- [ ] 재구동 완료 후 curl 재확인 (14.2 재실행)
- [ ] Health check step 통과 확인 (log 에 `✅ cir-forensic-be healthy`)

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

## 15.4 self-hosted runner 관련

**Q: Runner offline**

A:
1. `Get-Service actions.runner.*` → `Status` 확인
2. `Start-Service actions.runner.<owner>-<repo>.<name>` 로 시작
3. `%USERPROFILE%\actions-runner-<repo>\_diag\Runner_*.log` 로그 확인
4. Prod 재부팅 후 자동 시작 안 되면 `Set-Service ... -StartupType Automatic`

**Q: `./gradlew bootBuildImage` 가 실패 (Docker daemon 관련)**

A:
1. Docker Desktop 실행 중인지 확인
2. `docker version` 정상 응답 여부
3. gradle wrapper 권한 (Windows 는 `.\gradlew.bat`)
4. Paketo builder 이미지 pull 실패 시 network 확인

**Q: 컨테이너 즉시 종료 (Exit 1)**

A: `docker compose -f docker-compose.prod.yml logs <service>` → Spring startup 오류 확인:
- `SPRING_PROFILES_ACTIVE=local,stable` 설정됐는지
- `SPRING_DATASOURCE_URL` 이 `host.docker.internal:5432` 인지 (Prod 는 host gateway 사용)
- 공용 인프라 컨테이너 (postgres, redis, opensearch) 가 up 상태인지 (`docker compose -f dev-workspace/infra/docker-compose.yml ps`)

**Q: Registration token expired**

A: GitHub 페이지에서 새 token 발급 → Prod 에서:
```powershell
cd C:\actions-runner-<repo>
.\config.cmd remove --token OLD_TOKEN
.\config.cmd --url ... --token NEW_TOKEN --labels self-hosted,Windows,prod-cirtech --runasservice --unattended
.\svc install; .\svc start
```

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

Windows 설치 + 필수 소프트웨어 (Docker/Git/JDK/Node/Claude Code) 설치 완료 후 실행.

## C.1 prod-bootstrap.ps1 — 인프라 + repo clone + 방화벽

```powershell
# scripts/prod-bootstrap.ps1
# 관리자 PowerShell 에서 실행

$ErrorActionPreference = "Stop"
$WORKSPACE_ROOT = "F:\workspaces"
$GH_USER = "leeseunghyeon-eralish"

# 1. dev-workspace clone
New-Item -ItemType Directory -Force -Path $WORKSPACE_ROOT | Out-Null
Set-Location $WORKSPACE_ROOT
if (-not (Test-Path dev-workspace)) {
    git clone "git@github.com:$GH_USER/dev-workspace.git"
}

# 2. .env 설정
Set-Location "$WORKSPACE_ROOT\dev-workspace"
if (-not (Test-Path infra/.env)) {
    Copy-Item infra/.env.example infra/.env
    Write-Host "⚠ infra/.env 생성됨. 필요 시 수정 (default 값으로 시작 가능)."
}

# 3. Docker Desktop 확인
docker info | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Docker Desktop 이 실행 중이 아님" }

# 4. 공용 인프라만 기동 (BE 컨테이너는 각 repo 의 workflow 가 배포)
Set-Location "$WORKSPACE_ROOT\dev-workspace\infra"
docker compose `
    --profile proxy --profile dns `
    --profile db --profile cache --profile search `
    up -d
Write-Host "✅ 공용 인프라 up"

# 5. 8 프로젝트 clone (main branch)
Set-Location $WORKSPACE_ROOT
$repos = @(
    "cir-forensic-ai-be", "cir-forensic-ai-dashboard",
    "cir-cti-be", "cir-cti-fe",
    "cir-pentest-ai-be", "cir-pentest-ai-dashboard",
    "task-management-be", "task-management-dashboard"
)
foreach ($r in $repos) {
    if (-not (Test-Path $r)) {
        git clone "git@github.com:$GH_USER/$r.git"
    }
    Set-Location $r
    git checkout main
    git pull
    Set-Location $WORKSPACE_ROOT
}

# 6. LAN 방화벽 열기 (Caddy inbound only. Runner 는 outbound 라 방화벽 X)
$rules = @(
    @{Name="Caddy-HTTP";       Port=80;   Protocol="TCP"},
    @{Name="Caddy-HTTPS";      Port=443;  Protocol="TCP"},
    @{Name="Caddy-Team-8443";  Port=8443; Protocol="TCP"},
    @{Name="Caddy-Team-8888";  Port=8888; Protocol="TCP"},
    @{Name="Caddy-Team-8889";  Port=8889; Protocol="TCP"},
    @{Name="CoreDNS";          Port=53;   Protocol="UDP"}
)
foreach ($r in $rules) {
    Get-NetFirewallRule -Name $r.Name -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
    New-NetFirewallRule -Name $r.Name -DisplayName $r.Name `
        -Direction Inbound -Protocol $r.Protocol -LocalPort $r.Port -Action Allow | Out-Null
}
Write-Host "✅ 방화벽 rule 등록"

Write-Host "`n=== 다음 단계 ==="
Write-Host "1. .\scripts\install-github-runners.ps1  (각 repo runner 설치 — 부록 C.2)"
Write-Host "2. 각 repo GitHub UI 에서 Actions → Deploy workflow → Run workflow (첫 배포 트리거)"
Write-Host "3. 검증: docker compose ps + curl http://localhost:80"
```

## C.2 install-github-runners.ps1 — 8 repo self-hosted runner 등록

**주의**: GitHub 페이지에서 각 repo 마다 registration token 을 미리 받아야 함 (1시간 유효). 아래 스크립트 실행 전에 8개 token 준비.

```powershell
# scripts/install-github-runners.ps1
# 관리자 PowerShell 에서 실행

$ErrorActionPreference = "Stop"
$OWNER = "leeseunghyeon-eralish"
$RUNNER_VERSION = "2.328.0"   # https://github.com/actions/runner/releases 최신

# 각 repo 별 registration token (GitHub Settings → Actions → Runners → New)
$REGISTRATIONS = @{
    "cir-forensic-ai-be"        = "AXXX..."
    "cir-forensic-ai-dashboard" = "AXXX..."
    "cir-cti-be"                = "AXXX..."
    "cir-cti-fe"                = "AXXX..."
    "cir-pentest-ai-be"         = "AXXX..."
    "cir-pentest-ai-dashboard"  = "AXXX..."
    "task-management-be"        = "AXXX..."
    "task-management-dashboard" = "AXXX..."
}

# 공용 runner 바이너리 (한 번 다운로드 후 각 repo 폴더에 압축해제)
$RUNNER_ZIP = "$env:TEMP\actions-runner-win-x64-$RUNNER_VERSION.zip"
if (-not (Test-Path $RUNNER_ZIP)) {
    Invoke-WebRequest -Uri "https://github.com/actions/runner/releases/download/v$RUNNER_VERSION/actions-runner-win-x64-$RUNNER_VERSION.zip" `
        -OutFile $RUNNER_ZIP
}

foreach ($repo in $REGISTRATIONS.Keys) {
    $token = $REGISTRATIONS[$repo]
    $dir = "C:\actions-runner-$repo"

    if (Test-Path "$dir\.runner") {
        Write-Host "→ $repo runner already configured, skip"
        continue
    }

    Write-Host "`n=== Installing runner: $repo ==="
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Set-Location $dir
    Expand-Archive -Path $RUNNER_ZIP -DestinationPath . -Force

    .\config.cmd `
        --url "https://github.com/$OWNER/$repo" `
        --token $token `
        --name "cirtech-$repo" `
        --labels "self-hosted,Windows,prod-cirtech" `
        --runasservice `
        --unattended
    if ($LASTEXITCODE -ne 0) { throw "config.cmd failed for $repo" }

    .\svc install
    .\svc start
    Write-Host "✅ $repo runner installed + started"
}

Write-Host "`n=== 최종 확인 ==="
Get-Service "actions.runner.*" | Format-Table Name, Status, StartType
```

## C.3 dev-workspace 안 저장 위치

- `dev-workspace/scripts/prod-bootstrap.ps1` — 초기 인프라 셋업
- `dev-workspace/scripts/install-github-runners.ps1` — runner 8개 일괄 설치
- `dev-workspace/scripts/deploy-templates/` — 각 프로젝트에 복사할 workflow YAML + docker-compose.prod.yml 템플릿 (issue #26 후속 작업)

각 BE/FE 프로젝트에 workflow 파일 배포는 **각 repo 에 PR 로 추가** (`.github/workflows/deploy.yml` + `docker-compose.prod.yml`). 이것도 issue #26 checklist 항목.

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

- [ ] 각 BE repo 에 `docker-compose.prod.yml` PR 로 추가 (4개)
- [ ] 각 BE repo 에 `.github/workflows/deploy.yml` PR 로 추가 (4개)
- [ ] 각 FE repo 에 `.github/workflows/deploy.yml` PR 로 추가 (4개)
- [ ] `scripts/prod-bootstrap.ps1` + `scripts/install-github-runners.ps1` 파일화 (부록 C 를 실제 파일로)
- [ ] 8 repo self-hosted runner 실전 등록
- [ ] 첫 배포 트리거 후 GitHub Actions UI 검증
- [ ] 자동 백업 스크립트 Task Scheduler 등록 (부록 A)
- [ ] 팀원 PC 의 DNS 설정 배포 안내 문서 별도 작성
- [ ] Caddy root cert 팀원 배포 안내
- [ ] 모니터링 대시보드 (Grafana 등) 활성화 검토
- [ ] AWS sentinel-cti destroy (이전 요청 pending)

**스코프 밖** (필요해지면 별도 검토):
- SBOM/CVE 파이프라인 (cir-devsecops-platform 통합)
- GitLab self-hosted (dev-workspace 의 dormant `--profile gitlab`)
- 모니터링/알림 통합 (Slack/Discord)

---

**문서 끝** — 프린트해서 옆에 두고 순서대로 진행하세요. 각 섹션의 체크박스 (☐) 를 채우며 완료 확인.

문의: 이 문서에 없는 문제 발생 시 dev-workspace 의 `docs/prod-workstation-issues.md` 에 기록해서 다음 셋업 시 참고.
