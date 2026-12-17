<#
.SYNOPSIS
    Helper for LocalPass GitHub Projects v2 Kanban, Milestones, and Issue Dependency DAG (Windows PowerShell 5.1 compatible).

.PARAMETER Action
    'next'     : Compute critical path over native GitHub blocked_by dependencies and list READY vs BLOCKED issues for the active Phase/Milestone.
    'graph'    : Display topological dependency layers, critical path chains, and cycle check (pass -Mermaid for Mermaid flowchart syntax).
    'depend'   : Add native GitHub blocked_by dependencies: -Issue <N> -BlockedBy 102,67
    'undepend' : Remove native GitHub blocked_by dependencies: -Issue <N> -BlockedBy 102
    'board'    : List Kanban Project #1 items sorted by Priority (P0 > P1 > P2) and Issue number, plus open issues missing from the board.
    'add'      : Ensure Issue #<Issue> is on Project #1 and optionally set Status / Priority / Track / Area / Milestone.
    'set'      : Update Status / Priority / Track / Area / Milestone for Issue #<Issue>.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action next
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action next -AllPhases
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action graph
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action depend -Issue 89 -BlockedBy 66,116,118
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action board
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action set -Issue 102 -Status "In Progress"
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action add -Issue 119 -Status "Todo" -Priority "P1" -Track "Threat Model & Pentest" -Area "Cross-Cutting" -Milestone 2
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("next", "graph", "depend", "undepend", "board", "add", "set")]
    [string]$Action,

    [int]$Issue = 0,
    [int[]]$BlockedBy = @(),
    [string]$Status = "",
    [string]$Priority = "",
    [string]$Track = "",
    [string]$Area = "",
    [string]$Milestone = "",
    [switch]$AllPhases,
    [switch]$Mermaid,
    [string]$Owner = "heishi1HUMANITY",
    [string]$Repo = "heishi1HUMANITY/local-pass",
    [int]$ProjectNumber = 1
)

$ErrorActionPreference = "Stop"

$ghCmd = Get-Command gh -ErrorAction SilentlyContinue
$gh = if ($ghCmd) { $ghCmd.Source } else { "C:\Program Files\GitHub CLI\gh.exe" }
if (-not (Test-Path $gh)) {
    throw "GitHub CLI (gh.exe) not found."
}

$repoParts = $Repo -split "/"
if ($repoParts.Count -ne 2) {
    throw "Invalid -Repo '$Repo'. Expected 'owner/name'."
}
$RepoOwner = $repoParts[0]
$RepoName = $repoParts[1]

function Invoke-GhGraphQL {
    param(
        [string]$Query,
        [hashtable]$Variables = @{}
    )
    $payloadObj = @{ query = $Query }
    if ($Variables.Count -gt 0) {
        $payloadObj["variables"] = $Variables
    }
    $json = $payloadObj | ConvertTo-Json -Depth 10 -Compress
    $raw = $json | & $gh api graphql --input - 2>&1
    if ($LASTEXITCODE -ne 0) {
        return $null
    }
    $parsed = ($raw -join "`n") | ConvertFrom-Json
    if ($parsed.errors) {
        return $null
    }
    return $parsed.data
}

function Get-OpenIssuesWithDependencies {
    $query = @'
query($owner: String!, $name: String!, $cursor: String) {
  repository(owner: $owner, name: $name) {
    milestones(first: 20, states: OPEN, orderBy: {field: NUMBER, direction: ASC}) {
      nodes {
        number
        title
        openIssues: issues(states: OPEN) { totalCount }
        closedIssues: issues(states: CLOSED) { totalCount }
      }
    }
    issues(first: 100, states: OPEN, after: $cursor) {
      pageInfo { hasNextPage endCursor }
      nodes {
        number
        databaseId
        title
        milestone { number title }
        labels(first: 20) { nodes { name } }
        blockedBy(first: 50) { nodes { number state } }
      }
    }
  }
}
'@

    $nodes = New-Object System.Collections.ArrayList
    $milestones = @()
    $cursor = $null
    $gqlOk = $true

    do {
        $vars = @{ owner = $RepoOwner; name = $RepoName }
        if ($cursor) { $vars["cursor"] = $cursor }
        $data = Invoke-GhGraphQL -Query $query -Variables $vars
        if (-not $data -or -not $data.repository) {
            $gqlOk = $false
            break
        }
        if ($milestones.Count -eq 0 -and $data.repository.milestones -and $data.repository.milestones.nodes) {
            $milestones = @($data.repository.milestones.nodes)
        }
        foreach ($n in @($data.repository.issues.nodes)) {
            [void]$nodes.Add($n)
        }
        $hasNext = [bool]$data.repository.issues.pageInfo.hasNextPage
        $cursor = $data.repository.issues.pageInfo.endCursor
    } while ($hasNext)

    if (-not $gqlOk) {
        Write-Warning "GraphQL dependency query unavailable (rate limit or error); falling back to REST API."
        $msRest = & $gh api -X GET "repos/$Repo/milestones" -f state=open -f per_page=50 | ConvertFrom-Json
        $milestones = @($msRest | Sort-Object number | ForEach-Object {
            [PSCustomObject]@{
                number       = [int]$_.number
                title        = $_.title
                openIssues   = [PSCustomObject]@{ totalCount = [int]$_.open_issues }
                closedIssues = [PSCustomObject]@{ totalCount = [int]$_.closed_issues }
            }
        })
        $restIssues = & $gh api --paginate -X GET "repos/$Repo/issues" -f state=open -f per_page=100 | ConvertFrom-Json
        foreach ($ri in @($restIssues)) {
            if ($ri.PSObject.Properties['pull_request']) { continue }
            $bRaw = & $gh api -X GET "repos/$Repo/issues/$($ri.number)/dependencies/blocked_by" 2>$null
            $bNodes = @()
            if ($LASTEXITCODE -eq 0 -and $bRaw) {
                $bParsed = $bRaw | ConvertFrom-Json
                $bNodes = @($bParsed | ForEach-Object {
                    [PSCustomObject]@{ number = [int]$_.number; state = $_.state.ToUpper() }
                })
            }
            $lblNodes = @($ri.labels | ForEach-Object { [PSCustomObject]@{ name = $_.name } })
            $msObj = if ($ri.milestone) { [PSCustomObject]@{ number = [int]$ri.milestone.number; title = $ri.milestone.title } } else { $null }
            [void]$nodes.Add([PSCustomObject]@{
                number     = [int]$ri.number
                databaseId = [int64]$ri.id
                title      = $ri.title
                milestone  = $msObj
                labels     = [PSCustomObject]@{ nodes = $lblNodes }
                blockedBy  = [PSCustomObject]@{ nodes = $bNodes }
            })
        }
    }

    return [PSCustomObject]@{
        Milestones = @($milestones)
        Issues     = @($nodes)
    }
}

function Build-DependencyModel {
    param([array]$Issues)

    $prioRankMap = @{ "P0" = 0; "P1" = 1; "P2" = 2 }
    $byNum = @{}
    $openSet = @{}

    foreach ($iss in $Issues) {
        $num = [int]$iss.number
        $openSet[$num] = $true
        $lbls = @($iss.labels.nodes | ForEach-Object { $_.name })
        $prio = "-"
        foreach ($l in $lbls) {
            if ($l -match '^priority:(p[012])$') {
                $prio = $Matches[1].ToUpper()
                break
            }
        }
        $pRank = if ($prioRankMap.ContainsKey($prio)) { $prioRankMap[$prio] } else { 9 }
        $areas = @($lbls | Where-Object { $_ -like "area:*" } | ForEach-Object { $_.Substring(5) })
        $primaryArea = if ($areas.Count -eq 0) {
            "general"
        } elseif ($areas.Count -eq 1) {
            $areas[0]
        } else {
            $nonSec = @($areas | Where-Object { $_ -ne "security" })
            if ($nonSec.Count -eq 1) { $nonSec[0] } else { "cross-cutting" }
        }
        $msNum = if ($iss.milestone) { [int]$iss.milestone.number } else { 999 }
        $msTitle = if ($iss.milestone) { $iss.milestone.title } else { "<Unassigned>" }

        $byNum[$num] = [PSCustomObject]@{
            Number            = $num
            DatabaseId        = [int64]$iss.databaseId
            Title             = $iss.title
            Priority          = $prio
            PRank             = $pRank
            Labels            = $lbls
            Areas             = $areas
            PrimaryArea       = $primaryArea
            MilestoneNum      = $msNum
            MilestoneTitle    = $msTitle
            IsCheckpoint      = ($iss.title -match '(?i)\bcheckpoint\b')
            OpenBlockers      = New-Object System.Collections.ArrayList
            DirectUnblocks    = New-Object System.Collections.ArrayList
            CriticalPathLen   = 1
            CriticalNext      = 0
            TransitiveUnlocks = 0
            Layer             = 0
        }
    }

    foreach ($iss in $Issues) {
        $num = [int]$iss.number
        $node = $byNum[$num]
        foreach ($b in @($iss.blockedBy.nodes)) {
            $bNum = [int]$b.number
            if ($openSet.ContainsKey($bNum) -and $bNum -ne $num) {
                if (-not $node.OpenBlockers.Contains($bNum)) {
                    [void]$node.OpenBlockers.Add($bNum)
                }
                if (-not $byNum[$bNum].DirectUnblocks.Contains($num)) {
                    [void]$byNum[$bNum].DirectUnblocks.Add($num)
                }
            }
        }
    }

    # Cycle detection (0 = unvisited, 1 = visiting, 2 = visited)
    $color = @{}
    $cycles = New-Object System.Collections.ArrayList
    foreach ($num in $byNum.Keys) { $color[$num] = 0 }

    function Visit-CycleCheck {
        param([int]$u, [System.Collections.ArrayList]$stack)
        $color[$u] = 1
        [void]$stack.Add($u)
        foreach ($v in $byNum[$u].DirectUnblocks) {
            if ($color[$v] -eq 1) {
                $idx = $stack.IndexOf($v)
                $cyc = @($stack[$idx..($stack.Count - 1)]) + $v
                [void]$cycles.Add(($cyc | ForEach-Object { "#$_" }) -join " -> ")
            } elseif ($color[$v] -eq 0) {
                Visit-CycleCheck -u $v -stack $stack
            }
        }
        $stack.RemoveAt($stack.Count - 1)
        $color[$u] = 2
    }

    foreach ($num in ($byNum.Keys | Sort-Object)) {
        if ($color[$num] -eq 0) {
            Visit-CycleCheck -u $num -stack (New-Object System.Collections.ArrayList)
        }
    }

    if ($cycles.Count -eq 0) {
        # Topological order (Kahn's algorithm) & layer assignment
        $inDeg = @{}
        $queue = New-Object System.Collections.Queue
        foreach ($num in ($byNum.Keys | Sort-Object)) {
            $deg = $byNum[$num].OpenBlockers.Count
            $inDeg[$num] = $deg
            if ($deg -eq 0) {
                $byNum[$num].Layer = 0
                $queue.Enqueue($num)
            }
        }
        $topo = New-Object System.Collections.ArrayList
        while ($queue.Count -gt 0) {
            $u = [int]$queue.Dequeue()
            [void]$topo.Add($u)
            foreach ($v in ($byNum[$u].DirectUnblocks | Sort-Object)) {
                $candLayer = $byNum[$u].Layer + 1
                if ($candLayer -gt $byNum[$v].Layer) {
                    $byNum[$v].Layer = $candLayer
                }
                $inDeg[$v] = $inDeg[$v] - 1
                if ($inDeg[$v] -eq 0) {
                    $queue.Enqueue($v)
                }
            }
        }

        # Reverse topological pass for CriticalPathLen and TransitiveUnlocks
        $descSets = @{}
        for ($i = $topo.Count - 1; $i -ge 0; $i--) {
            $u = [int]$topo[$i]
            $bestChildLen = 0
            $bestChild = 0
            $desc = @{}
            foreach ($v in ($byNum[$u].DirectUnblocks | Sort-Object)) {
                $desc[$v] = $true
                if ($descSets.ContainsKey($v)) {
                    foreach ($d in $descSets[$v].Keys) { $desc[$d] = $true }
                }
                $cLen = $byNum[$v].CriticalPathLen
                if ($cLen -gt $bestChildLen -or ($cLen -eq $bestChildLen -and $bestChild -gt 0 -and $byNum[$v].PRank -lt $byNum[$bestChild].PRank)) {
                    $bestChildLen = $cLen
                    $bestChild = $v
                }
            }
            $descSets[$u] = $desc
            $byNum[$u].CriticalPathLen = 1 + $bestChildLen
            $byNum[$u].CriticalNext = $bestChild
            $byNum[$u].TransitiveUnlocks = $desc.Count
        }
    }

    return [PSCustomObject]@{
        ByNum  = $byNum
        Cycles = @($cycles)
    }
}

function Resolve-MilestoneNumber {
    param([string]$InputValue)
    if (-not $InputValue) { return $null }
    if ($InputValue -match '^\d+$') { return [int]$InputValue }
    $msList = & $gh api -X GET "repos/$Repo/milestones" -f state=all -f per_page=100 | ConvertFrom-Json
    $match = $msList | Where-Object { $_.title -ieq $InputValue -or $_.title -ilike "*$InputValue*" } | Select-Object -First 1
    if (-not $match) {
        $valid = ($msList | ForEach-Object { "#$($_.number): $($_.title)" }) -join "; "
        throw "Milestone '$InputValue' not found. Available: $valid"
    }
    return [int]$match.number
}

function Set-IssueMilestone {
    param([int]$IssueNum, [string]$MilestoneArg)
    if (-not $MilestoneArg) { return }
    $msNum = Resolve-MilestoneNumber -InputValue $MilestoneArg
    $payload = @{ milestone = $msNum } | ConvertTo-Json -Compress
    $payload | & $gh api -X PATCH "repos/$Repo/issues/$IssueNum" --input - | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Failed setting Milestone #$msNum on Issue #$IssueNum."
    }
    Write-Host "Updated Milestone -> #$msNum"
}

function Get-ProjectMeta {
    param([bool]$IncludeItems = $true)
    $metaQuery = @'
query($owner: String!, $num: Int!) {
  user(login: $owner) {
    projectV2(number: $num) {
      id
      title
      fields(first: 30) {
        nodes {
          ... on ProjectV2SingleSelectField {
            id
            name
            options { id name }
          }
        }
      }
    }
  }
}
'@
    $gql = Invoke-GhGraphQL -Query $metaQuery -Variables @{ owner = $Owner; num = $ProjectNumber }
    if ($gql -and $gql.user -and $gql.user.projectV2) {
        $proj = $gql.user.projectV2
        $fields = @($proj.fields.nodes | Where-Object { $_ -and $_.name })
        $items = @()
        if ($IncludeItems) {
            $itemsRaw = & $gh project item-list $ProjectNumber --owner $Owner --limit 200 --format json
            if ($LASTEXITCODE -ne 0) {
                throw "Failed to read items for Project #$ProjectNumber."
            }
            $items = @((($itemsRaw | ConvertFrom-Json).items) | Where-Object { $_ -ne $null })
        }
        return [PSCustomObject]@{
            ProjectId = $proj.id
            Title     = $proj.title
            Fields    = $fields
            Items     = $items
        }
    }

    $projListRaw = & $gh project list --owner $Owner --format json 2>&1
    if ($LASTEXITCODE -ne 0) {
        return $null
    }
    $projList = $projListRaw | ConvertFrom-Json
    $proj = $projList.projects | Where-Object { $_.number -eq $ProjectNumber } | Select-Object -First 1
    if (-not $proj) {
        throw "Project #$ProjectNumber not found for owner '$Owner'."
    }
    $fieldsRaw = & $gh project field-list $ProjectNumber --owner $Owner --format json
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to read fields for Project #$ProjectNumber."
    }
    $fields = ($fieldsRaw | ConvertFrom-Json).fields
    $items = @()
    if ($IncludeItems) {
        $itemsRaw = & $gh project item-list $ProjectNumber --owner $Owner --limit 200 --format json
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to read items for Project #$ProjectNumber."
        }
        $items = @((($itemsRaw | ConvertFrom-Json).items) | Where-Object { $_ -ne $null })
    }
    return [PSCustomObject]@{
        ProjectId = $proj.id
        Title     = $proj.title
        Fields    = $fields
        Items     = $items
    }
}

function Set-SingleSelectField {
    param(
        [string]$ProjectId,
        [string]$ItemId,
        [array]$Fields,
        [string]$FieldName,
        [string]$OptionName
    )
    if (-not $OptionName) { return }
    $field = $Fields | Where-Object { $_.name -eq $FieldName } | Select-Object -First 1
    if (-not $field) {
        throw "Field '$FieldName' not found on Project #$ProjectNumber."
    }
    $opt = $field.options | Where-Object { $_.name -ieq $OptionName } | Select-Object -First 1
    if (-not $opt) {
        $valid = ($field.options | ForEach-Object { $_.name }) -join ", "
        throw "Invalid option '$OptionName' for field '$FieldName'. Valid options: $valid"
    }
    & $gh project item-edit --project-id $ProjectId --id $ItemId --field-id $field.id --single-select-option-id $opt.id | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to update $FieldName='$($opt.name)' on item $ItemId."
    }
    Write-Host "Updated $FieldName -> $($opt.name)"
}

# ==============================================================================
# ACTION: depend / undepend (Native GitHub blocked_by REST API)
# ==============================================================================
if ($Action -eq "depend" -or $Action -eq "undepend") {
    if ($Issue -le 0) { throw "-Issue <number> is required for action '$Action'." }
    if (-not $BlockedBy -or $BlockedBy.Count -eq 0) { throw "-BlockedBy <num1,num2,...> is required for action '$Action'." }

    if ($Action -eq "depend") {
        $snapshot = Get-OpenIssuesWithDependencies
        $dag = Build-DependencyModel -Issues $snapshot.Issues
        foreach ($b in $BlockedBy) {
            if ($b -eq $Issue) { throw "Issue #$Issue cannot depend on itself." }
            # Prevent introducing a cycle if #b already depends transitively on #Issue
            if ($dag.ByNum.ContainsKey($Issue) -and $dag.ByNum.ContainsKey($b)) {
                $seen = @{}
                $q = New-Object System.Collections.Queue
                $q.Enqueue($Issue)
                while ($q.Count -gt 0) {
                    $cur = [int]$q.Dequeue()
                    foreach ($nxt in $dag.ByNum[$cur].DirectUnblocks) {
                        if ($nxt -eq $b) {
                            throw "Refusing to add #$Issue blocked_by #${b}: would create a dependency cycle (#$b already depends on #$Issue)."
                        }
                        if (-not $seen.ContainsKey($nxt)) {
                            $seen[$nxt] = $true
                            $q.Enqueue($nxt)
                        }
                    }
                }
            }
        }
    }

    foreach ($b in $BlockedBy) {
        $bMeta = & $gh api -X GET "repos/$Repo/issues/$b" | ConvertFrom-Json
        if ($LASTEXITCODE -ne 0) { throw "Failed to look up blocker issue #$b." }
        $bId = [int64]$bMeta.id
        if ($Action -eq "depend") {
            $body = "{`"issue_id`":$bId}"
            $res = $body | & $gh api -X POST "repos/$Repo/issues/$Issue/dependencies/blocked_by" --input - 2>&1
            if ($LASTEXITCODE -ne 0) {
                if (($res -join "`n") -match 'already|422') {
                    Write-Host "EXISTS  #$Issue already blocked_by #$b"
                    continue
                }
                throw "Failed adding dependency #$Issue blocked_by #$b : $res"
            }
            Write-Host "ADDED   #$Issue blocked_by #$b (id=$bId)"
        } else {
            & $gh api -X DELETE "repos/$Repo/issues/$Issue/dependencies/blocked_by/$bId" | Out-Null
            if ($LASTEXITCODE -ne 0) {
                throw "Failed removing dependency #$Issue blocked_by #$b (id=$bId)"
            }
            Write-Host "REMOVED #$Issue blocked_by #$b (id=$bId)"
        }
    }
    exit 0
}

# ==============================================================================
# ACTION: next (Critical-path ordered READY queue for active Milestone)
# ==============================================================================
if ($Action -eq "next") {
    $snapshot = Get-OpenIssuesWithDependencies
    $dag = Build-DependencyModel -Issues $snapshot.Issues
    if ($dag.Cycles.Count -gt 0) {
        Write-Warning "Dependency cycle(s) detected:"
        foreach ($c in $dag.Cycles) { Write-Warning "  CYCLE: $c" }
    }

    $allNodes = @($dag.ByNum.Values)
    if ($allNodes.Count -eq 0) {
        Write-Host "No open issues found in $Repo."
        exit 0
    }

    # Check open PRs to avoid collisions
    $openPrs = @()
    $prRaw = & $gh api -X GET "repos/$Repo/pulls" -f state=open -f per_page=50 2>$null
    if ($LASTEXITCODE -eq 0 -and $prRaw) {
        $prParsed = $prRaw | ConvertFrom-Json
        $openPrs = @($prParsed | Where-Object { $_ -and $_.number })
    }

    Write-Host "=== LocalPass Delivery Queue & Critical Path ($Repo) ==="
    if ($snapshot.Milestones.Count -gt 0) {
        Write-Host "Milestones:"
        foreach ($m in ($snapshot.Milestones | Sort-Object number)) {
            $mOpen = [int]$m.openIssues.totalCount
            $mClosed = [int]$m.closedIssues.totalCount
            $mTotal = $mOpen + $mClosed
            $pct = if ($mTotal -gt 0) { [math]::Round(($mClosed * 100.0) / $mTotal) } else { 100 }
            Write-Host ("  [M{0}] {1,-42} : {2,2}/{3,-2} done ({4,3}%) | {5} open" -f $m.number, $m.title, $mClosed, $mTotal, $pct, $mOpen)
        }
    }
    if ($openPrs.Count -gt 0) {
        Write-Host ("Open PRs ({0}): {1}" -f $openPrs.Count, (($openPrs | ForEach-Object { "PR #$($_.number) ($($_.head.ref))" }) -join ", "))
    }

    # Determine active phase/milestone filter
    $scopedNodes = $allNodes
    $activeScopeLabel = "All Phases"
    if ($Milestone) {
        $targetMs = Resolve-MilestoneNumber -InputValue $Milestone
        $scopedNodes = @($allNodes | Where-Object { $_.MilestoneNum -eq $targetMs })
        $msTitle = ($snapshot.Milestones | Where-Object { [int]$_.number -eq $targetMs } | Select-Object -First 1).title
        $activeScopeLabel = "[M$targetMs] $msTitle"
    } elseif (-not $AllPhases) {
        $activeMs = $snapshot.Milestones | Where-Object { [int]$_.openIssues.totalCount -gt 0 } | Sort-Object number | Select-Object -First 1
        if ($activeMs) {
            $targetMs = [int]$activeMs.number
            $scopedNodes = @($allNodes | Where-Object { $_.MilestoneNum -eq $targetMs })
            $activeScopeLabel = "[M$targetMs] $($activeMs.title)"
        }
    }

    $ready = @($scopedNodes | Where-Object { $_.OpenBlockers.Count -eq 0 } | Sort-Object `
        @{ Expression = { $_.MilestoneNum }; Ascending = $true },
        @{ Expression = { $_.PRank }; Ascending = $true },
        @{ Expression = { $_.CriticalPathLen }; Descending = $true },
        @{ Expression = { $_.TransitiveUnlocks }; Descending = $true },
        @{ Expression = { $_.Number }; Ascending = $true })

    $blocked = @($scopedNodes | Where-Object { $_.OpenBlockers.Count -gt 0 } | Sort-Object `
        @{ Expression = { $_.MilestoneNum }; Ascending = $true },
        @{ Expression = { $_.Layer }; Ascending = $true },
        @{ Expression = { $_.PRank }; Ascending = $true },
        @{ Expression = { $_.Number }; Ascending = $true })

    Write-Host "`nActive Scope: $activeScopeLabel ($($ready.Count) READY, $($blocked.Count) BLOCKED)"

    Write-Host "`n--- READY NOW (Unblocked, Critical-Path Ordered) ---"
    if ($ready.Count -eq 0) {
        Write-Host "  (none in active scope; inspect blockers below or run with -AllPhases)"
    } else {
        $rankIdx = 1
        foreach ($r in $ready) {
            $tag = if ($r.IsCheckpoint) { " [CHECKPOINT]" } else { "" }
            $unblocksTxt = if ($r.DirectUnblocks.Count -gt 0) {
                " -> unblocks " + (($r.DirectUnblocks | Sort-Object | ForEach-Object { "#$_" }) -join ",")
            } else { "" }
            Write-Host ("  {0,2}. #{1,-3} [{2}] [CP={3,-2} | Unlocks={4,-2}] [{5,-13}]{6} {7}{8}" -f `
                $rankIdx, $r.Number, $r.Priority, $r.CriticalPathLen, $r.TransitiveUnlocks, $r.PrimaryArea, $tag, $r.Title, $unblocksTxt)
            $rankIdx++
        }
    }

    # Suggest Wave bundles if 2+ READY P1 or P2 issues share the same Priority and PrimaryArea
    $waveCandidates = @($ready | Where-Object { ($_.Priority -in @("P1", "P2")) -and -not $_.IsCheckpoint })
    if ($waveCandidates.Count -ge 2) {
        $groups = $waveCandidates | Group-Object { "$($_.Priority):$($_.PrimaryArea)" } | Where-Object { $_.Count -ge 2 }
        if ($groups) {
            Write-Host "`n--- SUGGESTED WAVE BUNDLES (Same-Priority & Same-Area Cohesive PRs) ---"
            foreach ($g in ($groups | Sort-Object Count -Descending)) {
                $ids = ($g.Group | Sort-Object Number | ForEach-Object { "#$($_.Number)" }) -join ", "
                Write-Host ("  Wave [{0}] ({1} issues): {2}" -f $g.Name, $g.Count, $ids)
            }
        }
    }

    if ($blocked.Count -gt 0) {
        Write-Host "`n--- BLOCKED IN SCOPE ---"
        foreach ($b in $blocked) {
            $bList = ($b.OpenBlockers | Sort-Object | ForEach-Object { "#$_" }) -join ", "
            Write-Host ("  #{0,-3} [{1}] [L{2} | CP={3,-2}] Blocked by: {4,-16} | {5}" -f `
                $b.Number, $b.Priority, $b.Layer, $b.CriticalPathLen, $bList, $b.Title)
        }
    }

    # Warn about unassigned milestones
    $unassigned = @($allNodes | Where-Object { $_.MilestoneNum -eq 999 })
    if ($unassigned.Count -gt 0) {
        Write-Host "`n--- WARNING: Open issues WITHOUT Milestone ---"
        foreach ($u in ($unassigned | Sort-Object Number)) {
            Write-Host ("  #{0}: {1}" -f $u.Number, $u.Title)
        }
    }

    if (-not $AllPhases -and -not $Milestone) {
        $hiddenCount = $allNodes.Count - $scopedNodes.Count
        if ($hiddenCount -gt 0) {
            Write-Host "`n($hiddenCount issue(s) in later Milestones / Icebox hidden. Pass -AllPhases to view all, or -Action graph for the full DAG.)"
        }
    }
    exit 0
}

# ==============================================================================
# ACTION: graph (Full DAG layers & Critical Path visualization)
# ==============================================================================
if ($Action -eq "graph") {
    $snapshot = Get-OpenIssuesWithDependencies
    $dag = Build-DependencyModel -Issues $snapshot.Issues
    $allNodes = @($dag.ByNum.Values)

    if ($dag.Cycles.Count -gt 0) {
        Write-Host "DAG STATUS: INVALID ($($dag.Cycles.Count) cycle(s) detected)" -ForegroundColor Red
        foreach ($c in $dag.Cycles) { Write-Host "  CYCLE: $c" -ForegroundColor Red }
        exit 1
    }

    if ($Mermaid) {
        Write-Output "flowchart LR"
        foreach ($n in ($allNodes | Sort-Object MilestoneNum, Layer, Number)) {
            $safeTitle = ($n.Title -replace '"', "'" )
            if ($safeTitle.Length -gt 52) { $safeTitle = $safeTitle.Substring(0, 49) + "..." }
            Write-Output ('  I{0}["#{0} {1}"]' -f $n.Number, $safeTitle)
        }
        foreach ($n in ($allNodes | Sort-Object Number)) {
            foreach ($child in ($n.DirectUnblocks | Sort-Object)) {
                Write-Output ("  I{0} --> I{1}" -f $n.Number, $child)
            }
        }
        exit 0
    }

    $maxCp = ($allNodes | Measure-Object -Property CriticalPathLen -Maximum).Maximum
    $cpRoots = @($allNodes | Where-Object { $_.OpenBlockers.Count -eq 0 -and $_.CriticalPathLen -eq $maxCp } | Sort-Object PRank, Number)
    $cpNodes = @{}

    Write-Host "=== LocalPass Dependency DAG & Critical Path ($Repo) ==="
    Write-Host "DAG Status: OK (0 cycles, $($allNodes.Count) open issues, max critical-path length = $maxCp)"
    Write-Host "`nCritical Path Chain(s):"
    foreach ($root in $cpRoots) {
        $chain = New-Object System.Collections.ArrayList
        $cur = $root.Number
        while ($cur -gt 0 -and $dag.ByNum.ContainsKey($cur)) {
            $cpNodes[$cur] = $true
            [void]$chain.Add("#$cur")
            $cur = $dag.ByNum[$cur].CriticalNext
        }
        Write-Host ("  * " + ($chain -join " -> "))
    }

    $maxLayer = ($allNodes | Measure-Object -Property Layer -Maximum).Maximum
    Write-Host "`nTopological Layers (* = on critical path):"
    for ($l = 0; $l -le $maxLayer; $l++) {
        $layerNodes = @($allNodes | Where-Object { $_.Layer -eq $l } | Sort-Object MilestoneNum, PRank, Number)
        if ($layerNodes.Count -eq 0) { continue }
        $label = if ($l -eq 0) { "Layer 0 (READY NOW)" } else { "Layer $l" }
        Write-Host "`n  [$label]"
        foreach ($n in $layerNodes) {
            $star = if ($cpNodes.ContainsKey($n.Number)) { "*" } else { " " }
            $msTag = if ($n.MilestoneNum -lt 999) { "M$($n.MilestoneNum)" } else { "M-" }
            $outs = if ($n.DirectUnblocks.Count -gt 0) {
                " -> " + (($n.DirectUnblocks | Sort-Object | ForEach-Object { "#$_" }) -join ",")
            } else { "" }
            Write-Host ("  {0} #{1,-3} [{2}] [{3}] [CP={4,-2}] {5}{6}" -f $star, $n.Number, $n.Priority, $msTag, $n.CriticalPathLen, $n.Title, $outs)
        }
    }
    exit 0
}

# ==============================================================================
# ACTION: board / add / set (GitHub Projects v2 Kanban)
# ==============================================================================
$meta = Get-ProjectMeta -IncludeItems:($Action -eq "board")

if ($Action -eq "board") {
    $openIssuesRaw = & $gh issue list -R $Repo --state open --limit 100 --json number,title,labels
    if ($LASTEXITCODE -ne 0) { throw "gh issue list failed." }
    $openIssues = $openIssuesRaw | ConvertFrom-Json
    $openNums = @{}
    foreach ($iss in $openIssues) { $openNums[[int]$iss.number] = $iss }

    if (-not $meta) {
        Write-Warning "Project board unavailable (missing read:project scope or rate-limited). Falling back to gh issue list:"
        foreach ($iss in ($openIssues | Sort-Object number)) {
            $lbls = ($iss.labels | ForEach-Object { $_.name }) -join ", "
            Write-Host ("#{0} [{1}] {2}" -f $iss.number, $lbls, $iss.title)
        }
        exit 0
    }

    Write-Host "=== $($meta.Title) (Project #$ProjectNumber | $($meta.ProjectId)) ==="
    $statusField = $meta.Fields | Where-Object { $_.name -eq "Status" } | Select-Object -First 1
    if ($statusField) {
        $cols = ($statusField.options | ForEach-Object { $_.name }) -join " -> "
        Write-Host "Columns: $cols"
    }

    $prioRank = @{ "P0" = 0; "P1" = 1; "P2" = 2 }
    $boardNums = @{}
    $activeItems = @()
    foreach ($it in $meta.Items) {
        $num = if ($it.content -and $it.content.number) { [int]$it.content.number } else { 0 }
        if ($num -gt 0) { $boardNums[$num] = $true }
        if ($it.status -ne "Done" -or $openNums.ContainsKey($num)) {
            $pRank = if ($it.priority -and $prioRank.ContainsKey($it.priority)) { $prioRank[$it.priority] } else { 9 }
            $activeItems += [PSCustomObject]@{
                Number   = $num
                Status   = if ($it.status) { $it.status } else { "<unset>" }
                Priority = if ($it.priority) { $it.priority } else { "-" }
                Track    = if ($it.track) { $it.track } else { "-" }
                Area     = if ($it.area) { $it.area } else { "-" }
                Title    = $it.title
                ItemId   = $it.id
                PRank    = $pRank
            }
        }
    }

    foreach ($row in ($activeItems | Sort-Object PRank, Number)) {
        Write-Host ("#{0,-3} [{1,-11}] [{2}] [{3} | {4}] {5}" -f $row.Number, $row.Status, $row.Priority, $row.Track, $row.Area, $row.Title)
    }

    $untracked = $openIssues | Where-Object { -not $boardNums.ContainsKey([int]$_.number) }
    if ($untracked) {
        Write-Host "`n--- Open issues NOT yet on Project #$ProjectNumber ---"
        foreach ($u in ($untracked | Sort-Object number)) {
            Write-Host ("#{0}: {1}" -f $u.number, $u.title)
        }
    }
    exit 0
}

if ($Issue -le 0) {
    throw "-Issue <number> is required for action '$Action'."
}
if ($Milestone) {
    Set-IssueMilestone -IssueNum $Issue -MilestoneArg $Milestone
}
if (-not $meta) {
    throw "Project #$ProjectNumber could not be loaded. Check 'gh auth status' for 'project' scope."
}

$issueUrl = "https://github.com/$Repo/issues/$Issue"
$addedRaw = & $gh project item-add $ProjectNumber --owner $Owner --url $issueUrl --format json
if ($LASTEXITCODE -ne 0) {
    throw "Failed to resolve/add $issueUrl on Project #$ProjectNumber."
}
$added = $addedRaw | ConvertFrom-Json
$itemId = $added.id
Write-Host "Resolved Issue #$Issue on Project #$ProjectNumber (ItemId: $itemId)"

Set-SingleSelectField -ProjectId $meta.ProjectId -ItemId $itemId -Fields $meta.Fields -FieldName "Status" -OptionName $Status
Set-SingleSelectField -ProjectId $meta.ProjectId -ItemId $itemId -Fields $meta.Fields -FieldName "Priority" -OptionName $Priority
Set-SingleSelectField -ProjectId $meta.ProjectId -ItemId $itemId -Fields $meta.Fields -FieldName "Track" -OptionName $Track
Set-SingleSelectField -ProjectId $meta.ProjectId -ItemId $itemId -Fields $meta.Fields -FieldName "Area" -OptionName $Area
