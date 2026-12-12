# SQL-Server-Patch-Distribution-Automation-using-powershell
PowerShell-based automation to distribute SQL Server patch files across multiple Windows servers with connectivity checks, disk-space validation, automated directory creation, file verification, error handling, and professional HTML reporting.

# **Scope:**
> This tool **copies** SQL Server patch packages to remote Windows servers. It does **not** install patches, stop services, fail over availability groups, or restart hosts.

## Why this project?

>Preparing a SQL Server patching window often involves repetitive work: checking whether servers are reachable, confirming adequate disk space, creating staging directories, transferring large installers, and recording failures. This script standardizes those tasks from a central management host and produces a consolidated report for the DBA or infrastructure team.

## Features

- **Inventory-driven execution:**
  Reads target hosts from `Servers.txt`, ignoring blank lines, comments, and duplicate entries.
- **Connectivity validation:** Tests SMB connectivity on TCP port 445.
- **Destination access:** Verifies access to the remote `C$` administrative share.
- **Disk-space guardrail:**
   Requires **more than 20 GB to remain available after accounting for the patch file and a 100 MB buffer**.
- **Folder provisioning:** Creates `C:\SQL-DEC-2026 patch` if absent.
- **Patch transfer:** Copies the configured installer to each eligible server.
- **Post-copy verification:** Checks that the destination file exists and matches the source file size.
- **Failure isolation:** Records per-server errors and continues with subsequent servers.
- **HTML reporting:** Generates a styled, timestamped dashboard with totals, per-step statuses, free space, execution duration, and error details.

## Workflow

1. Load and validate the server inventory and source patch.
2. For each server, check SMB connectivity and access to `\\SERVER\C$`.
3. Query free space on `C:` using remote WMI.
4. Skip the server if the required free-space threshold is not met.
5. Create the staging folder when needed.
6. Copy the patch executable and compare file sizes.
7. Record the result and continue to the next server.
8. Generate the HTML summary after processing the inventory.

**Note - Execution model- Sequential**
A list of 20 or 50 servers is supported, but the current version does **not** transfer to them in parallel.

## Prerequisites

| Requirement | Details |

| Management host   | Windows with **Windows PowerShell 5.1** |
| Network           | SMB/TCP 445 access to target servers |
| Remote disk query | WMI/DCOM connectivity and appropriate permissions for `Win32_LogicalDisk` |
| File permissions  | Read access to the source installer and write access to remote `C$` |
| Target storage    | More than the configured free-space threshold after accounting for the transfer |
| Execution account | An authorized account with access to the relevant servers and shares |


## Repository layout

```
SQL-Server-Patch-Distribution-Automation/
├── Copy-SQLPatches.ps1       # Main PowerShell script
├── Servers.example.txt      # Sanitized inventory template
├── README.md
├── .gitignore
└── screenshots/
    └── report-preview.png   # Optional sanitized screenshot
```

## Quick start

### 1. Prepare the working folders

```powershell
New-Item -ItemType Directory -Force -Path 'C:\SQLAutomation\Patches', 'C:\SQLAutomation\Reports'
```

### 2. Prepare the inventory

Create `C:\SQLAutomation\Servers.txt` with one hostname per line:

```text
# Lab targets
SQLNODE3
SQLNODE4

# Add additional approved servers below
# SQLSERVER01
```

### 3. Place the installer

Place your authorized SQL Server patch installer in `C:\SQLAutomation\Patches\`.

### 4. Configure the script

Update the configuration section of `Copy-SQLPatches.ps1` to match your environment:

```powershell
$ServerList = 'C:\SQLAutomation\Servers.txt'
$SourceFile = 'C:\SQLAutomation\Patches\SQLServer2022-KBxxxxxxx-x64.exe'
$FolderName = 'SQL-DEC-2026 patch'
$ReportFolder = 'C:\SQLAutomation\Reports'
$MinimumFreeSpaceGB = 20
$BufferMB = 100
```

The current implementation targets the **C:** drive using `\\SERVER\C$`. Changing the destination drive requires updating the corresponding drive/share and WMI query logic.

### 5. Execute

From an authorized PowerShell session:

```powershell
Set-Location C:\SQLAutomation
.\Copy-SQLPatches.ps1
```


### 6. Review the results

Open the timestamped HTML report in:

```text
C:\SQLAutomation\Reports\SQLPatchReport_YYYYMMDD_HHMMSS.html
```

The script also prints a final status summary in the PowerShell console.

## Disk-space policy

The script uses a conservative threshold: it checks whether the destination has sufficient space for **20 GB remaining + the source file size + a 100 MB buffer** before starting the copy.

For a 500 MB patch, that means the drive needs approximately **20.59 GB** available before copying.

| Free space before copy | Decision for a 500 MB patch |

| 15 GB   | Skip: insufficient space |
| 20 GB   | Skip: threshold not met |
| 20.3 GB | Skip: insufficient headroom |
| 21 GB   | Proceed |
| 50 GB   | Proceed |

This is a pre-copy check, not a guarantee that free space cannot change during transfer.

## HTML report

The report is designed for quick review during patch preparation:

- **Summary cards:** Total servers, successful, failed, and total elapsed time.
- **Per-server details:** Connectivity, drive access, free space, space check, folder status, copy result, verification result, overall status, and duration.
- **Error diagnostics:** Failure messages for unreachable hosts, denied access, insufficient space, missing files, and other exceptions.
- **Status colors:** Green for successful steps, red for failures, and neutral for steps not run.

**Illustrative example (not actual execution data):**

| Server | Free GB | Space check | Folder | Copy | Verification | Overall |
|---|---:|---|---|---|---|---|
| SQLNODE3 | 45.6 | PASS | CREATED | SUCCESS | PASS | SUCCESS |
| SQLNODE4 | 15.2 | FAILED | NOT RUN | NOT RUN | NOT RUN | FAILED |



## Operational safety and limitations

- **Copy only:** No patch execution, SQL service changes, or reboots.
- **Sequential processing:** One server at a time; no parallel throttling in v1.0.
- **WMI dependency:** A host can pass the SMB test but fail the disk-space query.
- **Administrative shares:** `C$` access may be restricted by enterprise policy.
- **Existing files:** `Copy-Item -Force` can overwrite an existing destination file of the same name.
- **Integrity:** File-size matching is not equivalent to cryptographic checksum verification.
- **Reporting:** The HTML report is written at the end of the run; an unexpected interruption may prevent its creation.
- **Threshold:** The script validates free space at the time of the check; concurrent disk activity can change the result.

Test against a small, approved non-production inventory before expanding to production servers. Follow organizational change-control requirements for any production use.


## Roadmap

- [ ] Configurable destination drive and directory
- [ ] SHA256 checksum validation
- [ ] Retry with backoff for transient copy failures
- [ ] Pre-check-only mode
- [ ] Configurable parallel execution with throttling
- [ ] Incremental report persistence and resumable runs
- [ ] Optional CSV export and report filtering


## Project scope

**Category:** SQL Server administration · PowerShell automation · Infrastructure operations  
**Release:** v1.0  
**Primary use case:** Centralized SQL Server patch **staging and validation** before an approved patching window.
==========================================================================
SQL Server Patch Distribution Automation
Overview

A PowerShell-based automation solution designed to simplify SQL Server patch file distribution across multiple Windows servers.

The script performs prerequisite validations, checks available disk space, creates destination directories, transfers patch files, verifies successful copying, and generates a professional HTML execution report.

This project helps database administrators reduce repetitive manual activities and improve consistency during SQL Server patch preparation.

Key Features
Multi-Server Support: Reads target server names dynamically from Servers.txt.
Connectivity Validation: Verifies SMB connectivity over TCP port 445.
Drive Accessibility: Checks remote administrative-share access.
Disk-Space Validation: Requires sufficient disk space before copying patch files.
Automated Directory Creation: Creates the destination folder if it does not exist.
File Distribution: Copies SQL Server patch executables to remote servers.
File Verification: Validates copied files by comparing source and destination file sizes.
Error Handling: Captures individual server failures without stopping the entire batch.
HTML Reporting: Generates a professional dashboard with execution results.
Execution Tracking: Records server-level execution duration and overall status.


#Technologies-Used:
Technology	Purpose
PowerShell 5.1	Automation scripting
Windows Server	Target infrastructure
SMB	Remote file transfer
WMI	Remote disk-space validation
HTML/CSS	Execution reporting
CSV/TXT	Server inventory


Automation Workflow
Read the server inventory.
Validate SMB connectivity.
Verify destination drive accessibility.
Check available disk space.
Create the patch directory.
Copy the SQL Server patch executable.
Verify the copied file.
Capture errors and execution duration.
Generate the HTML report.
Prerequisites
Windows PowerShell 5.1
Network connectivity to target servers
SMB access through TCP port 445
Remote WMI permissions
Appropriate administrative-share access
Sufficient destination disk space
Configuration

Update the following parameters in the script:

$ServerList = "C:\SQLAutomation\Servers.txt"
 
$SourceFile = "C:\SQLAutomation\Patches\SQLServer2022-KBxxxxxxx-x64.exe"
 
$FolderName = "SQL-DEC-2026 patch"
 
$ReportFolder = "C:\SQLAutomation\Reports"
 
$MinimumFreeSpaceGB = 20
