---
name: 🚑 Hotfix
about: 릴리즈된 시리즈의 회귀 fix (vX.Y.Z-hotfix 분기 패턴)
title: "[vX.Y.Z-hotfix] "
labels: ["hotfix"]
---

<!-- memory/feedback-cross-version-fix-branching.md 의 hotfix 분기 패턴 따름. -->
<!-- 브랜치명 = 태그명 = vX.Y.Z-hotfix (memory/feedback-branch-naming-version-suffix.md). -->

## 회귀가 발생한 릴리즈
- 릴리즈 태그: `vX.Y.Z`
- 발견 시점: 

## 증상
<!-- 사용자가 본 것. 스크린샷 OK. -->


## 근본 원인
<!-- 발견 후 채움. 어느 commit / 어느 PR 에서 들어왔는지 git log/blame 으로. -->


## Fix 방향


## 영향 범위
- [ ] Dashboard (FE)
- [ ] BE
- [ ] Container
- [ ] CDK

## Release ritual
- [ ] `vX.Y.Z-hotfix` 브랜치 분기 (4 repo 동명, no `feature/` prefix)
- [ ] commit + push
- [ ] 사용자 검증 시나리오 통과
- [ ] main `--no-ff` merge + tag `vX.Y.Z-hotfix`
- [ ] `release-all.sh vX.Y.Z-hotfix` (container retag + Caddy + stable worktree)
- [ ] stable BE 재시작 (사용자 manual)
- [ ] 현재 작업 브랜치에도 main merge 반영 (rebase 또는 merge)

## 검증 시나리오
- [ ]
- [ ]
