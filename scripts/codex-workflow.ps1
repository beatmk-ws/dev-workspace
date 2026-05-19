param(
  [Parameter(Position = 0)]
  [ValidateSet("status", "start", "branch", "issue", "commit", "finish", "release-check")]
  [string]$Command = "status",

  [string]$Title,
  [string]$Body,
  [string]$Repo,
  [string]$Milestone,
  [string]$Label,
  [string]$Priority,
  [string]$Slug,
  [int]$Issue,
  [string]$Message,
  [switch]$All,
  [switch]$Close,
  [switch]$NoProject,
  [switch]$NoContextWrite
)

$ErrorActionPreference = "Stop"

function Fail($Message) {
  Write-Error $Message
  exit 1
}

function Need-Command($Name) {
  if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
    Fail "$Name is required but was not found in PATH."
  }
}

function Get-RepoRoot {
  $root = git rev-parse --show-toplevel 2>$null
  if (-not $root) { Fail "Not inside a git repository." }
  return $root.Trim()
}

function Get-RemoteRepo {
  $origin = git config --get remote.origin.url 2>$null
  if (-not $origin) { return $null }
  if ($origin -match "[:/]([^/:]+/[^/\.]+)(\.git)?$") {
    return $Matches[1]
  }
  return $null
}

function Read-JsonFile($Path) {
  if (-not (Test-Path -LiteralPath $Path)) { return $null }
  return Get-Content -Raw -Encoding UTF8 -LiteralPath $Path | ConvertFrom-Json
}

function Get-CurrentMilestone {
  if ($Milestone) { return $Milestone }
  $plan = Read-JsonFile ".context/plan.json"
  if ($plan -and $plan.currentMilestone) { return [string]$plan.currentMilestone }
  return $null
}

function Get-MilestoneFile($MilestoneName) {
  if (-not $MilestoneName) { return $null }
  $plan = Read-JsonFile ".context/plan.json"
  if ($plan -and $plan.milestones -and $plan.milestones.$MilestoneName) {
    $file = $plan.milestones.$MilestoneName.file
    if ($file) { return Join-Path ".context" $file }
  }
  if ($MilestoneName -match "^(v\d+\.\d+)\.") {
    $series = "$($Matches[1]).x"
    return ".context/milestones/$series.json"
  }
  return $null
}

function Get-ProjectInfo {
  $cache = Read-JsonFile ".claude/hooks/.project-cache.json"
  if ($cache) {
    $number = $cache.projectNumber
    if (-not $number) { $number = $cache.project_number }
    $owner = $cache.projectOwner
    if (-not $owner) { $owner = $cache.owner }
    if ($number -and $owner) {
      return @{ Number = [string]$number; Owner = [string]$owner }
    }
  }

  $services = Read-JsonFile ".context/services.json"
  if ($services -and $services.projectNumber) {
    $owner = $services.projectOwner
    if (-not $owner) {
      $remote = Get-RemoteRepo
      if ($remote -and $remote.Contains("/")) { $owner = $remote.Split("/")[0] }
    }
    if ($owner) {
      return @{ Number = [string]$services.projectNumber; Owner = [string]$owner }
    }
  }
  return $null
}

function Assert-BranchSafe {
  $branch = (git rev-parse --abbrev-ref HEAD).Trim()
  if ($branch -eq "main" -or $branch -eq "master") {
    Fail "Refusing to commit on $branch. Create a milestone branch first."
  }
}

function New-Slug($Text) {
  if ($Slug) { return $Slug }
  if (-not $Text) { return "work" }
  $s = $Text.ToLowerInvariant()
  $s = $s -replace "[^a-z0-9\s-]", ""
  $s = $s -replace "\s+", "-"
  $s = $s -replace "-+", "-"
  $s = $s.Trim("-")
  if ($s.Length -gt 40) { $s = $s.Substring(0, 40).Trim("-") }
  if (-not $s) { $s = "work" }
  return $s
}

function Assert-BranchName($Name) {
  if ($Name -notmatch "^v\d+\.\d+\.\d+(-[a-z][a-z0-9-]*)?$") {
    Fail "Invalid branch name '$Name'. Use vX.Y.Z-meaningful-slug, for example v0.9.0-codex-harness."
  }
  if ($Name -match "^v\d+\.\d+\.\d+-issue-\d+") {
    Fail "Branch slug must describe the work, not start with issue number. Put issue numbers in commit messages."
  }
}

function Add-IssueToMilestoneFile($IssueNumber, $IssueTitle, $RepoName, $MilestoneName) {
  if ($NoContextWrite) { return }
  $file = Get-MilestoneFile $MilestoneName
  if (-not $file -or -not (Test-Path -LiteralPath $file)) { return }

  $json = Read-JsonFile $file
  if (-not $json) { return }
  if (-not $json.issues) {
    $json | Add-Member -NotePropertyName issues -NotePropertyValue @()
  }

  $items = @($json.issues)
  $entry = [ordered]@{
    n = $IssueNumber
    repo = $RepoName
    title = $IssueTitle
    status = "open"
  }
  if ($Priority) { $entry.priority = $Priority }

  $updated = $false
  for ($i = 0; $i -lt $items.Count; $i++) {
    if ([string]$items[$i].n -eq [string]$IssueNumber -and [string]$items[$i].repo -eq [string]$RepoName) {
      $items[$i] = [pscustomobject]$entry
      $updated = $true
    }
  }
  if (-not $updated) { $items += [pscustomobject]$entry }
  $json.issues = $items
  $json | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $file -Encoding UTF8
}

function Add-IssueToProject($IssueUrl) {
  if ($NoProject) { return }
  $project = Get-ProjectInfo
  if (-not $project) {
    Write-Warning "Project number not found. Issue was created, project add skipped."
    return
  }
  gh project item-add $project.Number --owner $project.Owner --url $IssueUrl | Out-Null
}

function Set-IssueProjectStatus($IssueUrl, $StatusName) {
  $project = Get-ProjectInfo
  if (-not $project) { return }
  $cache = Read-JsonFile ".claude/hooks/.project-cache.json"
  if (-not $cache) { return }

  $projectId = $cache.project_id
  $statusFieldId = $cache.status_field_id
  if (-not $projectId -or -not $statusFieldId) { return }

  $optionId = $null
  if ($StatusName -eq "Done" -and $cache.status_options.done) {
    $optionId = $cache.status_options.done
  } elseif ($StatusName -eq "In Progress" -and $cache.status_options.in_progress) {
    $optionId = $cache.status_options.in_progress
  }
  if (-not $optionId) { return }

  $itemsJson = gh project item-list $project.Number --owner $project.Owner --format json --limit 1000 2>$null
  if (-not $itemsJson) { return }
  $items = $itemsJson | ConvertFrom-Json
  $item = @($items.items) | Where-Object { $_.content.url -eq $IssueUrl } | Select-Object -First 1
  if (-not $item -or -not $item.id) { return }

  gh project item-edit --id $item.id --project-id $projectId --field-id $statusFieldId --single-select-option-id $optionId --format json | Out-Null
}

function New-Issue($IssueTitle, $IssueBody, $TargetRepo, $MilestoneName) {
  Need-Command gh
  if (-not $IssueTitle) { Fail "-Title is required for issue creation." }
  if (-not $TargetRepo) { $TargetRepo = Get-RemoteRepo }
  if (-not $TargetRepo) { Fail "-Repo OWNER/REPO is required when origin cannot be parsed." }
  if (-not $IssueBody) { $IssueBody = "Created from Codex workflow command." }

  $args = @("issue", "create", "--repo", $TargetRepo, "--title", $IssueTitle, "--body", $IssueBody)
  if ($MilestoneName) { $args += @("--milestone", $MilestoneName) }
  if ($Label) { $args += @("--label", $Label) }
  $url = (& gh @args | Select-Object -Last 1).Trim()
  if (-not $url) { Fail "gh issue create did not return a URL." }
  Add-IssueToProject $url
  Set-IssueProjectStatus $url "In Progress"
  $num = [regex]::Match($url, "(\d+)$").Groups[1].Value
  Add-IssueToMilestoneFile ([int]$num) $IssueTitle $TargetRepo $MilestoneName
  return @{ Url = $url; Number = [int]$num; Repo = $TargetRepo }
}

function New-WorkflowBranch($MilestoneName, $BranchTitle) {
  Need-Command git
  if (-not $MilestoneName) { Fail "Milestone is required. Pass -Milestone vX.Y.Z or configure .context/plan.json." }
  if ($MilestoneName -notmatch "^v\d+\.\d+\.\d+$") {
    if ($MilestoneName -match "^(v\d+\.\d+)\.x$") { $MilestoneName = "$($Matches[1]).0" }
    else { Fail "Branch creation needs concrete milestone vX.Y.Z, got '$MilestoneName'." }
  }
  $name = "$MilestoneName-$(New-Slug $BranchTitle)"
  Assert-BranchName $name
  git checkout -b $name
  return $name
}

function Show-Status {
  $root = Get-RepoRoot
  $remote = Get-RemoteRepo
  $ms = Get-CurrentMilestone
  $branch = (git rev-parse --abbrev-ref HEAD).Trim()
  Write-Output "repoRoot: $root"
  Write-Output "remote:   $remote"
  Write-Output "branch:   $branch"
  Write-Output "milestone:$ms"
  $project = Get-ProjectInfo
  if ($project) { Write-Output "project:  $($project.Owner) #$($project.Number)" }
  else { Write-Output "project:  not configured" }
  git status --short
}

switch ($Command) {
  "status" {
    Show-Status
  }

  "start" {
    Need-Command git
    Need-Command gh
    if (-not $Title) { Fail "-Title is required for start." }
    $ms = Get-CurrentMilestone
    if (-not $ms) { Fail "Milestone is required. Pass -Milestone vX.Y.Z or configure .context/plan.json." }
    $targetRepo = $Repo
    if (-not $targetRepo) { $targetRepo = Get-RemoteRepo }

    $issueNum = $Issue
    $issueUrl = $null
    if ($issueNum -le 0) {
      $created = New-Issue $Title $Body $targetRepo $ms
      $issueNum = $created.Number
      $issueUrl = $created.Url
    }

    $branch = New-WorkflowBranch $ms $Title
    Write-Output "Started work"
    if ($issueUrl) { Write-Output "issue:  $issueUrl" }
    else { Write-Output "issue:  #$issueNum" }
    Write-Output "branch: $branch"
    Write-Output "commit: .\scripts\codex-workflow.ps1 commit -Issue $issueNum -Message `"type(scope): summary`""
    Write-Output "finish: .\scripts\codex-workflow.ps1 finish -Issue $issueNum -All -Message `"type(scope): complete summary`""
  }

  "branch" {
    Need-Command git
    $ms = Get-CurrentMilestone
    $name = New-WorkflowBranch $ms $Title
    Write-Output "Created branch $name"
  }

  "issue" {
    $targetRepo = $Repo
    $ms = Get-CurrentMilestone
    $created = New-Issue $Title $Body $targetRepo $ms
    Write-Output "Created issue $($created.Url)"
  }

  "commit" {
    Need-Command git
    Assert-BranchSafe
    if (-not $Message) { Fail "-Message is required." }
    if ($Issue -le 0 -and $Message -notmatch "(Refs|Closes|Fixes|Resolves)( [a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+)?\s*#[0-9]+") {
      Fail "-Issue is required unless -Message already contains an issue reference."
    }
    if ($Issue -gt 0 -and $Message -notmatch "(Refs|Closes|Fixes|Resolves)") {
      $verb = "Refs"
      if ($Close) { $verb = "Closes" }
      $Message = "$Message`n`n$verb #$Issue"
    }
    if ($All) { git add -A }
    git commit -m $Message
  }

  "finish" {
    Need-Command git
    Need-Command gh
    Assert-BranchSafe
    if ($Issue -le 0) { Fail "-Issue is required for finish." }
    if (-not $Message) { $Message = "finish issue #$Issue" }
    if ($Message -notmatch "(Closes|Fixes|Resolves)") {
      $Message = "$Message`n`nCloses #$Issue"
    }
    if ($All) { git add -A }
    git commit -m $Message
    $remote = Get-RemoteRepo
    if ($remote) {
      Set-IssueProjectStatus "https://github.com/$remote/issues/$Issue" "Done"
    }
    gh issue close $Issue --comment "Closed by Codex workflow after linked commit."
  }

  "release-check" {
    Need-Command gh
    $ms = Get-CurrentMilestone
    if ($Milestone) { $ms = $Milestone }
    if (-not $ms) { Fail "Milestone is required." }
    $remote = Get-RemoteRepo
    Write-Output "release milestone: $ms"
    Write-Output "repo: $remote"
    if ($remote) {
      Write-Output "open issues:"
      gh issue list --repo $remote --milestone $ms --state open --limit 100
    }
    $services = Read-JsonFile ".context/services.json"
    if ($services -and $services.services) {
      foreach ($svc in $services.services) {
        if ($svc.gh) {
          Write-Output ""
          Write-Output "open issues: $($svc.gh)"
          gh issue list --repo $svc.gh --milestone $ms --state open --limit 100
        }
      }
    }
    Write-Output ""
    Write-Output "If all issue lists are empty, merge release branches through PR/main according to the workspace release flow."
  }
}
