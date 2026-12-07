<#
.SYNOPSIS
    Registers localpass-agent-plugin in ~/.gemini/config/plugins.json.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$PluginsDir = (Join-Path $RepoRoot "plugins") -replace '\\', '/'
$ConfigDir = Join-Path $HOME ".gemini\config"
$PluginsJsonPath = Join-Path $ConfigDir "plugins.json"

if (-not (Test-Path $ConfigDir)) {
    New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
}

$manifest = @{ entries = @() }
if (Test-Path $PluginsJsonPath) {
    $raw = Get-Content -Path $PluginsJsonPath -Raw -Encoding UTF8
    if ($raw.Trim()) {
        $parsed = $raw | ConvertFrom-Json
        if ($parsed.PSObject.Properties["inherits"]) {
            $manifest["inherits"] = @($parsed.inherits)
        }
        if ($parsed.PSObject.Properties["entries"]) {
            $manifest["entries"] = @($parsed.entries)
        }
    }
}

$exists = $false
foreach ($entry in $manifest["entries"]) {
    $normalized = ($entry.path -replace '\\', '/').TrimEnd('/')
    if ($normalized -ieq $PluginsDir.TrimEnd('/')) {
        $exists = $true
        break
    }
}

if (-not $exists) {
    $manifest["entries"] += [PSCustomObject]@{ path = $PluginsDir }
    $jsonOut = $manifest | ConvertTo-Json -Depth 6
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($PluginsJsonPath, "$jsonOut`n", $utf8NoBom)
    Write-Host "Registered '$PluginsDir' in $PluginsJsonPath"
} else {
    Write-Host "Already registered '$PluginsDir' in $PluginsJsonPath"
}
