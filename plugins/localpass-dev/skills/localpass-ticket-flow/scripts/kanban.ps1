<#
.SYNOPSIS
    Helper for LocalPass GitHub Projects v2 Kanban & Issue operations (Windows PowerShell 5.1 compatible).

.PARAMETER Action
    'board'   : List Kanban items sorted by Priority (P0 > P1 > P2) and Issue number, plus open issues missing from the board.
    'add'     : Ensure Issue #<Issue> is on Project #1 and optionally set Status / Priority / Track / Area.
    'set'     : Update Status (and optionally Priority / Track / Area) for Issue #<Issue> on Project #1.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action board
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action set -Issue 56 -Status "In Progress"
    powershell -ExecutionPolicy Bypass -File scripts/kanban.ps1 -Action add -Issue 81 -Status "Todo" -Priority "P1" -Track "Security Hotfix" -Area "Android"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("board", "add", "set")]
    [string]$Action,

    [int]$Issue = 0,
    [string]$Status = "",
    [string]$Priority = "",
    [string]$Track = "",
    [string]$Area = "",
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

function Get-ProjectMeta {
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
    $itemsRaw = & $gh project item-list $ProjectNumber --owner $Owner --limit 200 --format json
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to read items for Project #$ProjectNumber."
    }
    $items = ($itemsRaw | ConvertFrom-Json).items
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

$meta = Get-ProjectMeta

if ($Action -eq "board") {
    $openIssuesRaw = & $gh issue list -R $Repo --state open --limit 100 --json number,title,labels
    if ($LASTEXITCODE -ne 0) { throw "gh issue list failed." }
    $openIssues = $openIssuesRaw | ConvertFrom-Json
    $openNums = @{}
    foreach ($iss in $openIssues) { $openNums[[int]$iss.number] = $iss }

    if (-not $meta) {
        Write-Warning "Project board unavailable (missing read:project scope). Falling back to gh issue list:"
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
if (-not $meta) {
    throw "Project #$ProjectNumber could not be loaded. Check 'gh auth status' for 'project' scope."
}

$existing = $meta.Items | Where-Object { $_.content -and ([int]$_.content.number -eq $Issue) } | Select-Object -First 1
if (-not $existing) {
    $issueUrl = "https://github.com/$Repo/issues/$Issue"
    $addedRaw = & $gh project item-add $ProjectNumber --owner $Owner --url $issueUrl --format json
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to add $issueUrl to Project #$ProjectNumber."
    }
    $added = $addedRaw | ConvertFrom-Json
    $itemId = $added.id
    Write-Host "Added Issue #$Issue to Project #$ProjectNumber (ItemId: $itemId)"
} else {
    $itemId = $existing.id
    Write-Host "Found Issue #$Issue on Project #$ProjectNumber (ItemId: $itemId, Current Status: $($existing.status))"
}

Set-SingleSelectField -ProjectId $meta.ProjectId -ItemId $itemId -Fields $meta.Fields -FieldName "Status" -OptionName $Status
Set-SingleSelectField -ProjectId $meta.ProjectId -ItemId $itemId -Fields $meta.Fields -FieldName "Priority" -OptionName $Priority
Set-SingleSelectField -ProjectId $meta.ProjectId -ItemId $itemId -Fields $meta.Fields -FieldName "Track" -OptionName $Track
Set-SingleSelectField -ProjectId $meta.ProjectId -ItemId $itemId -Fields $meta.Fields -FieldName "Area" -OptionName $Area
