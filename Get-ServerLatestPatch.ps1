# ==============================================
# Windows Server Latest Patch Audit
# Reads server names from TXT file and exports CSV
# ==============================================

$ServerList = "C:\PatchAudit\servers.txt"
$ReportPath = "C:\PatchAudit\Latest-Patch-Report.csv"

$Folder = Split-Path -Path $ReportPath -Parent
if (-not (Test-Path -LiteralPath $Folder)) {
    New-Item -ItemType Directory -Path $Folder -Force | Out-Null
}

if (-not (Test-Path -LiteralPath $ServerList)) {
    throw "Server list not found: $ServerList"
}

$Servers = Get-Content -LiteralPath $ServerList |
    ForEach-Object { $_.Trim() } |
    Where-Object { $_ -and $_ -notmatch '^\s*#' } |
    Select-Object -Unique

$Results = foreach ($Server in $Servers) {
    Write-Host "Checking $Server ..." -ForegroundColor Cyan

    try {
        $Info = Invoke-Command -ComputerName $Server -ErrorAction Stop -ScriptBlock {
            $OS = Get-CimInstance -ClassName Win32_OperatingSystem

            # Get-HotFix reports updates registered in the Windows hotfix inventory.
            # Some update types may not appear here.
            $Patches = Get-HotFix |
                Where-Object { $null -ne $_.InstalledOn } |
                Sort-Object { [datetime]$_.InstalledOn } -Descending

            $Latest = $Patches | Select-Object -First 1

            [PSCustomObject]@{
                OperatingSystem = $OS.Caption
                Version         = $OS.Version
                BuildNumber     = $OS.BuildNumber
                LatestKB        = if ($Latest) { $Latest.HotFixID } else { "Not reported" }
                PatchDate       = if ($Latest) { $Latest.InstalledOn } else { $null }
                Description     = if ($Latest) { $Latest.Description } else { "No hotfix found" }
                Status          = if ($Latest) { "Success" } else { "No patch information" }
            }
        }

        [PSCustomObject]@{
            Server          = $Server
            OperatingSystem = $Info.OperatingSystem
            Version         = $Info.Version
            BuildNumber     = $Info.BuildNumber
            LatestKB        = $Info.LatestKB
            PatchDate       = $Info.PatchDate
            Description     = $Info.Description
            Status          = $Info.Status
        }
    }
    catch {
        [PSCustomObject]@{
            Server          = $Server
            OperatingSystem = "N/A"
            Version         = "N/A"
            BuildNumber     = "N/A"
            LatestKB        = "N/A"
            PatchDate       = $null
            Description     = "N/A"
            Status          = "Failed: $($_.Exception.Message)"
        }
    }
}

$Results | Export-Csv -LiteralPath $ReportPath -NoTypeInformation -Encoding UTF8

Write-Host "`nPatch audit completed." -ForegroundColor Green
Write-Host "Report: $ReportPath" -ForegroundColor Yellow
$Results | Format-Table Server, LatestKB, PatchDate, Status -AutoSize
