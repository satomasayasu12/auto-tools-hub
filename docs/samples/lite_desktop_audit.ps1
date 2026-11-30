<#
.SYNOPSIS
    Windows Desktop Audit Cleaner (FREE Lite Edition)
    Read-only single-folder auditor that finds large files and exact SHA-256
    duplicates and exports a CSV report. Zero external dependencies.

.DESCRIPTION
    Scans one target folder (no files are ever modified or deleted), detects:
      - Large files (>= MinSizeMB)
      - Exact duplicate files (verified by SHA-256 hash)
    Exports all findings to a clean CSV file.

    Upgrade to the Pro Toolkit ($9 launch price) for:
      - Multi-folder scanning (Desktop + Downloads + custom subfolders)
      - Old installer (.exe/.msi/.iso) & stale file detection
      - Visual HTML audit report (Top Largest, Duplicate Groups, Extension Breakdown)
      - Safe Execute mode (Archive folder or Windows Recycle Bin - never hard deletes)
      - Built-in 1-command CSV Rollback with SHA-256 verification
    Pro Toolkit: https://satomasayasu.gumroad.com/l/win-desktop-audit-cleaner

.EXAMPLE
    .\lite_desktop_audit.ps1 -Path "$env:USERPROFILE\Downloads" -MinSizeMB 25
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$Path = (Join-Path $env:USERPROFILE "Downloads"),

    [Parameter(Mandatory = $false)]
    [double]$MinSizeMB = 25,

    [Parameter(Mandatory = $false)]
    [string]$OutputCsv = ".\lite_audit_report.csv"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$resolvedPath = [System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Path))
if (-not (Test-Path -LiteralPath $resolvedPath -PathType Container)) {
    throw "Target folder not found: $resolvedPath"
}

$minSizeBytes = [long]($MinSizeMB * 1MB)
$files = @(Get-ChildItem -LiteralPath $resolvedPath -File -ErrorAction SilentlyContinue)

# Two-stage SHA-256 duplicate detection (size > 0 first, then SHA-256)
$duplicateHashMap = @{}
$sizeGroups = @($files | Where-Object { $_.Length -gt 0 } | Group-Object -Property Length | Where-Object { $_.Count -gt 1 })

foreach ($sg in $sizeGroups) {
    foreach ($f in $sg.Group) {
        try {
            $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
            if (-not $duplicateHashMap.ContainsKey($hash)) {
                $duplicateHashMap[$hash] = New-Object 'System.Collections.Generic.List[System.IO.FileInfo]'
            }
            $duplicateHashMap[$hash].Add($f)
        }
        catch {
            Write-Warning "Skipped unreadable file: $($f.FullName)"
        }
    }
}

# Build lookup of files that belong to an exact SHA-256 duplicate group
$dupPathToHash = @{}
foreach ($kvp in $duplicateHashMap.GetEnumerator()) {
    if ($kvp.Value.Count -gt 1) {
        foreach ($df in $kvp.Value) {
            $dupPathToHash[$df.FullName] = $kvp.Key
        }
    }
}

$findings = New-Object 'System.Collections.Generic.List[PSObject]'
foreach ($f in $files) {
    $isLarge = ($f.Length -ge $minSizeBytes)
    $isDup = $dupPathToHash.ContainsKey($f.FullName)
    if (-not $isLarge -and -not $isDup) { continue }

    $categories = New-Object 'System.Collections.Generic.List[string]'
    if ($isLarge) { $categories.Add("LargeFile(>=$MinSizeMB MB)") }
    if ($isDup)   { $categories.Add("ExactDuplicate(SHA256)") }

    $findings.Add([PSCustomObject]@{
        Category     = ($categories -join "; ")
        FileName     = $f.Name
        FullPath     = $f.FullName
        Extension    = if ([string]::IsNullOrEmpty($f.Extension)) { "(none)" } else { $f.Extension.ToLowerInvariant() }
        SizeMB       = [Math]::Round($f.Length / 1MB, 2)
        SizeBytes    = [long]$f.Length
        LastModified = $f.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
        SHA256       = if ($isDup) { $dupPathToHash[$f.FullName] } else { "" }
    })
}

$sortedFindings = @($findings | Sort-Object -Property SizeBytes -Descending)
$resolvedCsv = if ([System.IO.Path]::IsPathRooted($OutputCsv)) {
    $OutputCsv
}
else {
    Join-Path (Get-Location).Path $OutputCsv
}

$csvParent = Split-Path -Path $resolvedCsv -Parent
if (-not [string]::IsNullOrWhiteSpace($csvParent) -and -not (Test-Path -LiteralPath $csvParent)) {
    New-Item -ItemType Directory -Path $csvParent -Force | Out-Null
}

if ($sortedFindings.Count -gt 0) {
    $sortedFindings | Export-Csv -LiteralPath $resolvedCsv -NoTypeInformation -Encoding UTF8
}
else {
    "Category,FileName,FullPath,Extension,SizeMB,SizeBytes,LastModified,SHA256" | Set-Content -LiteralPath $resolvedCsv -Encoding UTF8
}

Write-Host "[LITE AUDIT COMPLETE] Scanned $($files.Count) file(s) in '$resolvedPath'." -ForegroundColor Green
Write-Host "  Flagged items (Large >= ${MinSizeMB}MB or Exact SHA-256 Duplicate): $($sortedFindings.Count)"
Write-Host "  CSV exported to: $resolvedCsv"
