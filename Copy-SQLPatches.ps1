# ============================================================
# SQL SERVER PATCH DISTRIBUTION AUTOMATION
# Features:
#   - Dynamic server list
#   - SMB connectivity verification
#   - Minimum 20 GB free-space validation
#   - Directory creation
#   - Patch file copy
#   - File-size verification
#   - Professional HTML dashboard
# ============================================================

# ---------------- CONFIGURATION ----------------

$ServerList = "C:\SQLAutomation\Servers.txt"

$SourceFile = "C:\SQLAutomation\Patches\SQLServer2022-KB5133578-x64.exe"

$FolderName = "SQL-DEC-2026 patch"

$ReportFolder = "C:\SQLAutomation\Reports"

$MinimumFreeSpaceGB = 20

$BufferMB = 100

$ErrorActionPreference = "Stop"

# ---------------- INITIALIZATION ----------------

$StartTime = Get-Date

$TimeStamp = Get-Date -Format "yyyyMMdd_HHmmss"

$ReportFile = Join-Path $ReportFolder "SQLPatchReport_$TimeStamp.html"

if (!(Test-Path -LiteralPath $ReportFolder)) {
    New-Item -ItemType Directory `
        -Path $ReportFolder -Force | Out-Null
}

# ---------------- READ SERVER LIST ----------------

if (!(Test-Path -LiteralPath $ServerList -PathType Leaf)) {
    throw "Server list not found: $ServerList"
}

$Servers = @(
    Get-Content -LiteralPath $ServerList |
    ForEach-Object { $_.Trim() } |
    Where-Object {
        $_ -and !$_.StartsWith("#")
    } |
    Select-Object -Unique
)

if ($Servers.Count -eq 0) {
    throw "No servers found in Servers.txt"
}

# ---------------- VALIDATE SOURCE FILE ----------------

if (!(Test-Path -LiteralPath $SourceFile -PathType Leaf)) {
    throw "Source file not found: $SourceFile"
}

$FileInfo = Get-Item -LiteralPath $SourceFile

$FileSize = $FileInfo.Length

$FileSizeMB = :Round($FileSize / 1MB, 2)

# Required space must leave at least 20 GB after copying
$RequiredSpace = ($MinimumFreeSpaceGB * 1GB) +
                 $FileSize +
                 ($BufferMB * 1MB)

Write-Host ""
Write-Host "============================================"
Write-Host "SQL PATCH DISTRIBUTION AUTOMATION"
Write-Host "============================================"

Write-Host "Total Servers       : $($Servers.Count)"
Write-Host "Source File         : $SourceFile"
Write-Host "Patch Size          : $FileSizeMB MB"
Write-Host "Minimum Free Space  : $MinimumFreeSpaceGB GB"
Write-Host "Destination         : C:\$FolderName"

# ---------------- RESULTS ----------------

$Results = @()

$Counter = 0

# ---------------- PROCESS SERVERS ----------------

foreach ($Server in $Servers) {

    $Counter++

    Write-Host ""
    Write-Host "============================================"
    Write-Host "Processing $Counter / $($Servers.Count): $Server"
    Write-Host "============================================"

    $ServerStartTime = Get-Date

    $Result = [ordered]@{

        Server         = $Server
        Connectivity   = "NOT RUN"
        DriveCheck     = "NOT RUN"
        FreeSpaceGB    = "N/A"
        SpaceCheck     = "NOT RUN"
        FolderStatus   = "NOT RUN"
        CopyStatus     = "NOT RUN"
        Verification   = "NOT RUN"
        OverallStatus  = "FAILED"
        Duration       = "N/A"
        ErrorMessage   = ""

    }

    try {

        # STEP 1 - SMB CONNECTIVITY

        Write-Host "[1] Checking SMB connectivity..."

        $Connection = Test-NetConnection `
            -ComputerName $Server `
            -Port 445 `
            -WarningAction SilentlyContinue

        if (!$Connection.TcpTestSucceeded) {

            $Result.Connectivity = "FAILED"

            throw "SMB connectivity failed on TCP port 445"
        }

        $Result.Connectivity = "PASS"

        Write-Host "Connectivity: PASS" -ForegroundColor Green


        # STEP 2 - DRIVE ACCESS

        Write-Host "[2] Checking C drive access..."

        $RemoteRoot = "\\$Server\C`$"

        if (!(Test-Path -LiteralPath $RemoteRoot)) {

            $Result.DriveCheck = "FAILED"

            throw "Unable to access $RemoteRoot. Check permissions."
        }

        $Result.DriveCheck = "PASS"

        Write-Host "Drive Access: PASS" -ForegroundColor Green


        # STEP 3 - DISK SPACE VALIDATION

        Write-Host "[3] Checking disk space..."

        $Disk = Get-WmiObject `
            -Class Win32_LogicalDisk `
            -ComputerName $Server `
            -Filter "DeviceID='C:'" `
            -ErrorAction Stop

        if (!$Disk) {

            $Result.SpaceCheck = "FAILED"

            throw "Unable to retrieve disk-space information"
        }

        $FreeBytes = [double]$Disk.FreeSpace

        $FreeSpaceGB = :Round(
            $FreeBytes / 1GB, 2
        )

        $Result.FreeSpaceGB = $FreeSpaceGB

        Write-Host "Available Space: $FreeSpaceGB GB"

        if ($FreeBytes -le (20 * 1GB)) {

            $Result.SpaceCheck = "FAILED"

            throw "Insufficient disk space. Minimum required: Above 20 GB. Available: $FreeSpaceGB GB"
        }

        if ($FreeBytes -lt $RequiredSpace) {

            $Result.SpaceCheck = "FAILED"

            throw "Insufficient space for patch. Required before copy: $(:Round($RequiredSpace / 1GB,2)) GB. Available: $FreeSpaceGB GB"
        }

        $Result.SpaceCheck = "PASS"

        Write-Host "Disk Space: PASS" -ForegroundColor Green


        # STEP 4 - CREATE DESTINATION FOLDER

        Write-Host "[4] Checking destination folder..."

        $Destination = Join-Path $RemoteRoot $FolderName

        if (!(Test-Path -LiteralPath $Destination)) {

            New-Item `
                -ItemType Directory `
                -Path $Destination `
                -ErrorAction Stop | Out-Null

            $Result.FolderStatus = "CREATED"
        }
        else {

            $Result.FolderStatus = "EXISTS"
        }

        Write-Host "Folder Status: $($Result.FolderStatus)" `
            -ForegroundColor Green


        # STEP 5 - COPY PATCH

        Write-Host "[5] Copying SQL patch..."

        Copy-Item `
            -LiteralPath $SourceFile `
            -Destination $Destination `
            -Force `
            -ErrorAction Stop

        $Result.CopyStatus = "SUCCESS"

        Write-Host "File Copy: SUCCESS" -ForegroundColor Green


        # STEP 6 - VERIFY PATCH

        Write-Host "[6] Verifying copied file..."

        $FileName = Split-Path $SourceFile -Leaf

        $RemoteFile = Join-Path $Destination $FileName

        if (!(Test-Path -LiteralPath $RemoteFile -PathType Leaf)) {

            $Result.Verification = "FAILED"

            throw "Copied file not found at destination"
        }

        $RemoteSize = (
            Get-Item -LiteralPath $RemoteFile
        ).Length

        if ($RemoteSize -ne $FileSize) {

            $Result.Verification = "FAILED"

            throw "File size mismatch between source and destination"
        }

        $Result.Verification = "PASS"

        $Result.OverallStatus = "SUCCESS"

        Write-Host "Verification: PASS" -ForegroundColor Green

    }
    catch {

        $Result.ErrorMessage = $_.Exception.Message

        Write-Host "ERROR: $($Result.ErrorMessage)" `
            -ForegroundColor Red

    }
    finally {

        $ServerEndTime = Get-Date

        $Duration = $ServerEndTime - $ServerStartTime

        $Result.Duration = :Round(
            $Duration.TotalSeconds, 2
        )

        $Results += [PSCustomObject]$Result
    }
}

# ============================================================
# HTML REPORT GENERATION
# ============================================================

$EndTime = Get-Date

$TotalServers = $Results.Count

$SuccessCount = @(
    $Results | Where-Object OverallStatus -eq "SUCCESS"
).Count

$FailureCount = @(
    $Results | Where-Object OverallStatus -eq "FAILED"
).Count

$TotalDuration = :Round(
    ($EndTime - $StartTime).TotalMinutes, 2
)

# HTML encoding prevents server names and errors
# from being interpreted as HTML markup.

function ConvertTo-SafeHtml {
    param([object]$Value)

    return [System.Net.WebUtility]::HtmlEncode(
        [string]$Value
    )
}

function Get-StatusHtml {
    param([string]$Status)

    $SafeStatus = ConvertTo-SafeHtml $Status

    switch ($Status) {

        { $_ -in @("PASS", "SUCCESS", "CREATED", "EXISTS") } {
            return "<span class='badge success'>$SafeStatus</span>"
        }

        "FAILED" {
            return "<span class='badge failed'>$SafeStatus</span>"
        }

        default {
            return "<span class='badge neutral'>$SafeStatus</span>"
        }
    }
}

# ---------------- BUILD TABLE ROWS ----------------

$TableRows = foreach ($Item in $Results) {

    $ServerName = ConvertTo-SafeHtml $Item.Server

    $FreeSpace = ConvertTo-SafeHtml $Item.FreeSpaceGB

    $Duration = ConvertTo-SafeHtml $Item.Duration

    $ErrorText = ConvertTo-SafeHtml $Item.ErrorMessage

    @"
<tr>
    <td class="server">$ServerName</td>
    <td>$(Get-StatusHtml $Item.Connectivity)</td>
    <td>$(Get-StatusHtml $Item.DriveCheck)</td>
    <td>$FreeSpace</td>
    <td>$(Get-StatusHtml $Item.SpaceCheck)</td>
    <td>$(Get-StatusHtml $Item.FolderStatus)</td>
    <td>$(Get-StatusHtml $Item.CopyStatus)</td>
    <td>$(Get-StatusHtml $Item.Verification)</td>
    <td>$(Get-StatusHtml $Item.OverallStatus)</td>
    <td>$Duration s</td>
    <td class="error">$ErrorText</td>
</tr>
"@
}

$TableContent = $TableRows -join "`n"

$ReportDate = Get-Date -Format "dd MMM yyyy, hh:mm tt"

$SafeSourceFile = ConvertTo-SafeHtml $SourceFile

$SafeDestination = ConvertTo-SafeHtml "C:\$FolderName"

# ---------------- HTML TEMPLATE ----------------

$HTML = @"
<!DOCTYPE html>
<html lang="en">

<head>

<meta charset="UTF-8">

<meta name="viewport" content="width=device-width, initial-scale=1.0">

<title>SQL Patch Distribution Report</title>

<style>

* {
    box-sizing: border-box;
}

body {
    font-family: 'Segoe UI', Arial, sans-serif;
    background: #f4f7fb;
    color: #243247;
    margin: 0;
    padding: 30px;
}

.container {
    max-width: 1600px;
    margin: auto;
}

.header {
    background: linear-gradient(120deg, #172b4d, #2455a4);
    color: white;
    padding: 32px;
    border-radius: 14px;
    margin-bottom: 25px;
}

.header h1 {
    margin: 0 0 10px;
    font-size: 28px;
}

.header p {
    margin: 0;
    color: #dce7fa;
}

.cards {
    display: grid;
    grid-template-columns: repeat(4, minmax(0, 1fr));
    gap: 18px;
    margin-bottom: 25px;
}

.card {
    background: white;
    padding: 24px;
    border-radius: 12px;
    box-shadow: 0 4px 14px rgba(0,0,0,0.05);
}

.card .label {
    font-size: 13px;
    color: #64748b;
    margin-bottom: 12px;
}

.card .value {
    font-size: 32px;
    font-weight: 700;
}

.blue {
    color: #2563eb;
}

.green {
    color: #15803d;
}

.red {
    color: #dc2626;
}

.details {
    background: white;
    padding: 20px 24px;
    border-radius: 12px;
    margin-bottom: 25px;
    box-shadow: 0 4px 14px rgba(0,0,0,0.05);
}

.details h2 {
    font-size: 18px;
    margin-top: 0;
}

.details p {
    margin: 10px 0;
    overflow-wrap: anywhere;
}

.table-container {
    background: white;
    border-radius: 12px;
    padding: 20px;
    box-shadow: 0 4px 14px rgba(0,0,0,0.05);
}

.table-container h2 {
    margin-top: 0;
    font-size: 20px;
}

.table-scroll {
    overflow-x: auto;
}

table {
    width: 100%;
    border-collapse: collapse;
    font-size: 13px;
    min-width: 1150px;
}

th {
    background: #eef3fa;
    color: #334155;
    text-align: left;
    padding: 14px 12px;
    white-space: nowrap;
}

td {
    padding: 14px 12px;
    border-bottom: 1px solid #e5eaf1;
    vertical-align: top;
}

tr:hover {
    background: #f8fafc;
}

.server {
    font-weight: 600;
    color: #1e40af;
}

.badge {
    display: inline-block;
    padding: 5px 10px;
    border-radius: 20px;
    font-size: 11px;
    font-weight: 700;
    white-space: nowrap;
}

.success {
    background: #dcfce7;
    color: #166534;
}

.failed {
    background: #fee2e2;
    color: #991b1b;
}

.neutral {
    background: #e2e8f0;
    color: #475569;
}

.error {
    color: #b91c1c;
    max-width: 320px;
    min-width: 160px;
    overflow-wrap: anywhere;
}

.footer {
    text-align: center;
    margin-top: 25px;
    color: #64748b;
    font-size: 12px;
}

@media (max-width: 800px) {
    body {
        padding: 12px;
    }

    .cards {
        grid-template-columns: repeat(2, minmax(0, 1fr));
    }

    .header {
        padding: 22px;
    }
}

@media (max-width: 450px) {
    .cards {
        grid-template-columns: 1fr;
    }
}

</style>

</head>

<body>

<div class="container">

    <div class="header">

        <h1>SQL Server Patch Distribution</h1>

        <p>Automated File Distribution and Validation Report</p>

        <p>Generated: $ReportDate</p>

    </div>

    <div class="cards">

        <div class="card">
            <div class="label">TOTAL SERVERS</div>
            <div class="value blue">$TotalServers</div>
        </div>

        <div class="card">
            <div class="label">SUCCESSFUL</div>
            <div class="value green">$SuccessCount</div>
        </div>

        <div class="card">
            <div class="label">FAILED</div>
            <div class="value red">$FailureCount</div>
        </div>

        <div class="card">
            <div class="label">EXECUTION TIME</div>
            <div class="value blue">$TotalDuration <span style="font-size:15px">min</span></div>
        </div>

    </div>

    <div class="details">

        <h2>Execution Details</h2>

        <p><strong>Source Patch:</strong> $SafeSourceFile</p>

        <p><strong>Patch Size:</strong> $FileSizeMB MB</p>

        <p><strong>Destination:</strong> $SafeDestination</p>

        <p><strong>Minimum Free Space:</strong> More than $MinimumFreeSpaceGB GB before copy</p>

        <p><strong>Safety Buffer:</strong> $BufferMB MB</p>

        <p><strong>Execution Mode:</strong> Sequential</p>

        <p><strong>Verification Method:</strong> File Size Comparison</p>

    </div>

    <div class="table-container">

        <h2>Server Execution Results</h2>

        <div class="table-scroll">

            <table>

                <thead>
                    <tr>
                        <th>Server</th>
                        <th>Connectivity</th>
                        <th>Drive</th>
                        <th>Free GB</th>
                        <th>Space</th>
                        <th>Folder</th>
                        <th>Copy</th>
                        <th>Verification</th>
                        <th>Overall</th>
                        <th>Duration</th>
                        <th>Error Details</th>
                    </tr>
                </thead>

                <tbody>
                    $TableContent
                </tbody>

            </table>

        </div>

    </div>

    <div class="footer">
        SQL Database Operations | Automated Patch Distribution Report
    </div>

</div>

</body>
</html>
"@

# ---------------- SAVE HTML REPORT ----------------

$HTML | Out-File `
    -FilePath $ReportFile `
    -Encoding UTF8 `
    -Force

# ---------------- FINAL CONSOLE SUMMARY ----------------

Write-Host ""
Write-Host "============================================"
Write-Host "FINAL EXECUTION SUMMARY"
Write-Host "============================================"

$Results |
    Format-Table `
        Server,
        Connectivity,
        DriveCheck,
        FreeSpaceGB,
        SpaceCheck,
        FolderStatus,
        CopyStatus,
        Verification,
        OverallStatus -AutoSize

Write-Host ""
Write-Host "Total Servers : $TotalServers"
Write-Host "Successful    : $SuccessCount" -ForegroundColor Green
Write-Host "Failed        : $FailureCount" -ForegroundColor Red
Write-Host "Duration      : $TotalDuration minutes"

Write-Host ""
Write-Host "HTML Report: $ReportFile" -ForegroundColor Cyan

# Open the report automatically
Start-Process -FilePath $ReportFile
