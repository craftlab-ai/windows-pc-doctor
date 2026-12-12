<#
.SYNOPSIS
  Windows PC Doctor - Safe diagnostics and optimization for Windows 10/11 PCs.
.DESCRIPTION
  100% local, zero-dependency, zero-telemetry PowerShell script for the windows-pc-doctor skill.
  Compatible with Windows PowerShell 5.1+ and PowerShell 7+, independent of Windows display
  language (uses English CIM/WMI classes, Event Log XPath, and Win32 API with pure .NET fallback).
#>
[CmdletBinding()]
param(
    [ValidateSet('diagnose', 'diskmap', 'startup-audit', 'startup-disable', 'startup-enable', 'cleanup-safe')]
    [string]$Mode = 'diagnose',
    [string]$Drive = 'C',
    [int]$MinMB = 400,
    [int]$MinFileMB = 300,
    [int]$BudgetMs = 800,
    [int]$MaxTotalSec = 22,
    [int]$MinAgeHours = 24,
    [string[]]$Names = @(),
    [ValidateSet('None', 'Heavy')]
    [string]$Preset = 'None',
    [switch]$IncludeOneDrive,
    [switch]$IncludeRecycleBin,
    [switch]$Force,
    [switch]$DryRun
)

$ErrorActionPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$IsAdmin = $false
try {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    $IsAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
} catch {}

# Critical items protected against accidental disabling (AV and essential hardware drivers)
$CriticalProtectedPatterns = @(
    'SecurityHealth*',
    'WindowsDefender*',
    '*Defender*',
    '*Malwarebytes*',
    '*Kaspersky*',
    '*Bitdefender*',
    '*ESET*',
    '*Avast*',
    '*AVG*',
    '*Norton*',
    'RtkAud*',
    'Realtek*',
    'WavesSvc*',
    'Dolby*',
    'IntelGraphics*',
    '*IntelGraphicsExperience*',
    'igfx*',
    'NvBackend*',
    'NVIDIA*',
    'AMDRyzen*',
    'AMDNoiseSuppression*',
    'Radeon*',
    'SynTPEnh*',
    'ELAN*'
)

$CloudProtectedPatterns = @(
    'OneDrive*'
)

# Universal patterns for common heavy non-essential startup apps
$HeavyPresetPatterns = @(
    'Teams',
    'MSTeams*',
    'Discord*',
    'Slack*',
    'Zoom*',
    'Skype*',
    'Webex*',
    'Steam*',
    'EpicGamesLauncher*',
    'Battle.net*',
    'EADesktop*',
    'Origin*',
    'UbisoftConnect*',
    'RiotClient*',
    'GOGGalaxy*',
    'Overwolf*',
    'Spotify*',
    'iTunesHelper*',
    'GoogleChromeAutoLaunch*',
    'MicrosoftEdgeAutoLaunch*',
    'Mozilla-Firefox*',
    'Opera*',
    'Brave*',
    'Docker Desktop*',
    'JetBrains Toolbox*',
    'Ollama*',
    '*LM Studio*',
    'AdobeGCInvoker*',
    'CCXProcess*',
    'AdobeARM*',
    'Creative Cloud*',
    'Notion*',
    'Grammarly*',
    'CCleaner*'
)

function Test-MatchesAny([string]$text, [string[]]$patterns) {
    foreach ($p in $patterns) {
        if ($text -like $p) { return $true }
    }
    return $false
}

function Get-StartupInventory {
    $items = @()
    $hkcuRunAppPath    = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
    $hkcuFolderAppPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder'
    $hklmRunAppPath    = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
    $hklmRun32AppPath  = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32'
    $hklmFolderAppPath = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder'

    $hkcuRunApp    = if (Test-Path $hkcuRunAppPath)    { Get-ItemProperty $hkcuRunAppPath }    else { $null }
    $hkcuFolderApp = if (Test-Path $hkcuFolderAppPath) { Get-ItemProperty $hkcuFolderAppPath } else { $null }
    $hklmRunApp    = if (Test-Path $hklmRunAppPath)    { Get-ItemProperty $hklmRunAppPath }    else { $null }
    $hklmRun32App  = if (Test-Path $hklmRun32AppPath)  { Get-ItemProperty $hklmRun32AppPath }  else { $null }
    $hklmFolderApp = if (Test-Path $hklmFolderAppPath) { Get-ItemProperty $hklmFolderAppPath } else { $null }

    function Resolve-ApprovedState($obj, $name) {
        if ($null -eq $obj) { return 'ENABLED' }
        $prop = $obj.PSObject.Properties[$name]
        if ($null -eq $prop -or $null -eq $prop.Value -or $prop.Value.Length -eq 0) { return 'ENABLED' }
        $b = [int]$prop.Value[0]
        if (($b % 2) -eq 1) { return 'DISABLED' }
        return 'ENABLED'
    }

    # 1. HKCU Run
    $hkcuRun = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    if ($hkcuRun) {
        foreach ($p in ($hkcuRun.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' })) {
            $items += [PSCustomObject]@{
                Scope  = 'HKCU_Run'
                Name   = $p.Name
                State  = Resolve-ApprovedState $hkcuRunApp $p.Name
                Target = [string]$p.Value
            }
        }
    }

    # 2. User Startup Folder
    $startupUserDir = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
    if (Test-Path $startupUserDir) {
        foreach ($f in (Get-ChildItem -LiteralPath $startupUserDir -File | Where-Object { $_.Name -ne 'desktop.ini' })) {
            $items += [PSCustomObject]@{
                Scope  = 'StartupFolder_User'
                Name   = $f.Name
                State  = Resolve-ApprovedState $hkcuFolderApp $f.Name
                Target = $f.FullName
            }
        }
    }

    # 3. HKLM Run (64-bit)
    $hklmRun = Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
    if ($hklmRun) {
        foreach ($p in ($hklmRun.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' })) {
            $items += [PSCustomObject]@{
                Scope  = 'HKLM_Run'
                Name   = $p.Name
                State  = Resolve-ApprovedState $hklmRunApp $p.Name
                Target = [string]$p.Value
            }
        }
    }

    # 4. HKLM Run32 (WOW6432Node - 32-bit apps on 64-bit Windows)
    $hklmRun32Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
    if (Test-Path $hklmRun32Path) {
        $hklmRun32 = Get-ItemProperty $hklmRun32Path
        if ($hklmRun32) {
            foreach ($p in ($hklmRun32.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' })) {
                $items += [PSCustomObject]@{
                    Scope  = 'HKLM_Run32'
                    Name   = $p.Name
                    State  = Resolve-ApprovedState $hklmRun32App $p.Name
                    Target = [string]$p.Value
                }
            }
        }
    }

    # 5. All-Users Startup Folder (ProgramData)
    $startupAllDir = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\StartUp'
    if (Test-Path $startupAllDir) {
        foreach ($f in (Get-ChildItem -LiteralPath $startupAllDir -File | Where-Object { $_.Name -ne 'desktop.ini' })) {
            $items += [PSCustomObject]@{
                Scope  = 'StartupFolder_All'
                Name   = $f.Name
                State  = Resolve-ApprovedState $hklmFolderApp $f.Name
                Target = $f.FullName
            }
        }
    }

    # 6. MSIX / Microsoft Store Startup Tasks (preserves multiple tasks per package)
    $msixRoot = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
    if (Test-Path $msixRoot) {
        foreach ($pkg in (Get-ChildItem $msixRoot)) {
            $subKeys = @(Get-ChildItem $pkg.PSPath | Where-Object { $null -ne (Get-ItemProperty $_.PSPath).State })
            $baseName = $pkg.PSChildName.Split('_')[0]
            foreach ($sub in $subKeys) {
                $st = (Get-ItemProperty $sub.PSPath).State
                $stateStr = switch ([int]$st) {
                    2 { 'ENABLED' }
                    1 { 'DISABLED' }
                    0 { 'DISABLED' }
                    default { "CODE:$st" }
                }
                $displayName = if ($subKeys.Count -gt 1) { "{0}/{1}" -f $baseName, $sub.PSChildName } else { $baseName }
                $items += [PSCustomObject]@{
                    Scope  = 'MSIX'
                    Name   = $displayName
                    State  = $stateStr
                    Target = $sub.PSPath
                }
            }
        }
    }

    # 7. Non-Microsoft AtLogon Scheduled Tasks (audit only)
    try {
        $logonTasks = Get-ScheduledTask -ErrorAction Stop | Where-Object {
            $_.TaskPath -notlike '\Microsoft\*' -and
            ($_.Triggers | Where-Object { $_.CimClass.CimClassName -eq 'MSFT_TaskLogonTrigger' })
        }
        foreach ($tk in $logonTasks) {
            $stStr = if ($tk.State -eq 'Disabled') { 'DISABLED' } else { 'ENABLED' }
            $items += [PSCustomObject]@{
                Scope  = 'ScheduledTask'
                Name   = $tk.TaskName
                State  = $stStr
                Target = ($tk.TaskPath + $tk.TaskName)
            }
        }
    } catch {}

    return $items
}

function Invoke-Diagnose {
    Write-Output '=== HARDWARE, POWER & SYSTEM ==='
    $privText = if ($IsAdmin) { 'Administrator (full access)' } else { 'Standard User (non-Admin: detailed SMART, C:\Windows\Temp and HKLM limited)' }
    Write-Output ("Privilege: {0}" -f $privText)

    $cs = Get-CimInstance Win32_ComputerSystem
    $cpu = @(Get-CimInstance Win32_Processor)
    $os = Get-CimInstance Win32_OperatingSystem
    $uptime = (Get-Date) - $os.LastBootUpTime
    $uptimeNote = if ($uptime.TotalDays -ge 7) { ' [ALERT: Uptime >= 7d - check Windows Fast Startup]' } else { '' }

    $rebootPending = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
                     (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
    $rebootStr = if ($rebootPending) { 'YES (Windows Update/CBS)' } else { 'No' }

    Write-Output ("Model: {0} {1} | OS: {2} (Build {3})" -f $cs.Manufacturer, $cs.Model, $os.Caption, $os.BuildNumber)
    Write-Output ("Uptime: {0}d {1:00}h {2:00}m{3} | Pending Reboot: {4}" -f [int]$uptime.TotalDays, $uptime.Hours, $uptime.Minutes, $uptimeNote, $rebootStr)

    # Synchronized 2-sample collection (1.5s) for real per-process CPU, Disk Active% and Latency (ms)
    $diskRaw1 = @(Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk | Where-Object { $_.Name -ne '_Total' })
    $procRaw1 = @(Get-CimInstance Win32_PerfRawData_PerfProc_Process | Where-Object { $_.Name -notin @('_Total', 'Idle') })
    Start-Sleep -Milliseconds 1500
    $diskRaw2 = @(Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk | Where-Object { $_.Name -ne '_Total' })
    $procRaw2 = @(Get-CimInstance Win32_PerfRawData_PerfProc_Process | Where-Object { $_.Name -notin @('_Total', 'Idle') })

    foreach ($c in $cpu) {
        Write-Output ("CPU: {0} | Cores/Threads: {1}/{2} | Load: {3}% | Clock: {4}/{5} MHz" -f $c.Name.Trim(), $c.NumberOfCores, $c.NumberOfLogicalProcessors, $c.LoadPercentage, $c.CurrentClockSpeed, $c.MaxClockSpeed)
    }

    # Physical RAM + Commit Charge + Paging + Nonpaged Pool + Memory Compression
    $totalRam = if ($os.TotalVisibleMemorySize -gt 0) { [math]::Round($os.TotalVisibleMemorySize / 1MB, 2) } else { 0 }
    $freeRam  = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
    $usedRam  = [math]::Round($totalRam - $freeRam, 2)
    $pctRam   = if ($totalRam -gt 0) { [math]::Round(($usedRam / $totalRam) * 100, 1) } else { 0 }
    Write-Output ("Physical RAM: {0}/{1} GB ({2}% used) | Free: {3} GB | Pagefile Free/Total: {4}/{5} GB" -f $usedRam, $totalRam, $pctRam, $freeRam, [math]::Round($os.FreeSpaceInPagingFiles / 1MB, 2), [math]::Round($os.SizeStoredInPagingFiles / 1MB, 2))

    $memPerf = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory | Select-Object -First 1
    $memCompProc = $procRaw2 | Where-Object { $_.Name -eq 'Memory Compression' } | Select-Object -First 1
    $memCompMB = if ($memCompProc) { [math]::Round($memCompProc.WorkingSet / 1MB, 1) } else { 0 }
    if ($memPerf) {
        $commitUsedGB  = [math]::Round($memPerf.CommittedBytes / 1GB, 2)
        $commitLimitGB = [math]::Round($memPerf.CommitLimit / 1GB, 2)
        $commitPct     = if ($commitLimitGB -gt 0) { [math]::Round(($commitUsedGB / $commitLimitGB) * 100, 1) } else { 0 }
        $nonPagedMB    = [math]::Round($memPerf.PoolNonpagedBytes / 1MB, 1)
        Write-Output ("RAM Pressure: Commit {0}/{1} GB ({2}%) | Pages/s: {3} | PoolNonpaged: {4} MB | MemCompression: {5} MB" -f $commitUsedGB, $commitLimitGB, $commitPct, $memPerf.PagesPersec, $nonPagedMB, $memCompMB)
    }

    $slots = @(Get-CimInstance Win32_PhysicalMemory | ForEach-Object { "{0}:{1}GB@{2}MHz" -f $_.DeviceLocator, [math]::Round($_.Capacity / 1GB, 0), $_.Speed })
    $arr = Get-CimInstance Win32_PhysicalMemoryArray | Select-Object -First 1
    if ($slots.Count -gt 0) {
        $maxCapStr = if ($arr -and $arr.MaxCapacity -gt 0) { "{0} GB" -f [math]::Round($arr.MaxCapacity / 1MB, 0) } else { 'N/A' }
        $numDevs   = if ($arr -and $arr.MemoryDevices -gt 0) { $arr.MemoryDevices } else { $slots.Count }
        Write-Output ("RAM Slots: {0} (Total slots: {1}, Board max: {2})" -f ($slots -join ' + '), $numDevs, $maxCapStr)
    }

    # Battery + Wear (when exposed by firmware/WMI)
    $bat = Get-CimInstance Win32_Battery | Select-Object -First 1
    if ($bat) {
        $batMode = switch ([int]$bat.BatteryStatus) {
            1 { 'On battery (discharging)' }
            2 { 'Plugged in (AC)' }
            3 { 'Fully charged (100%)' }
            4 { 'Low battery' }
            5 { 'Critical battery' }
            6 { 'Charging (AC)' }
            7 { 'Charging & high (AC)' }
            8 { 'Charging & low (AC)' }
            9 { 'Charging & critical (AC)' }
            default { "Status:$($bat.BatteryStatus)" }
        }
        $wearInfo = ''
        $batStatic = Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData | Select-Object -First 1
        $batFull   = Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity | Select-Object -First 1
        $designCap = if ($batStatic -and $batStatic.DesignedCapacity -gt 0) { [double]$batStatic.DesignedCapacity } elseif ($bat.DesignCapacity -gt 0) { [double]$bat.DesignCapacity } else { 0 }
        $fullCap   = if ($batFull -and $batFull.FullChargedCapacity -gt 0) { [double]$batFull.FullChargedCapacity } else { 0 }
        if ($designCap -gt 0 -and $fullCap -gt 0) {
            $healthPct = [math]::Round(($fullCap / $designCap) * 100, 1)
            $wearPct   = [math]::Round([math]::Max(0, 100 - $healthPct), 1)
            $wearInfo  = " | Battery Health: {0}% (Wear: {1}%)" -f $healthPct, $wearPct
        }
        Write-Output ("Battery: {0}% ({1}){2}" -f $bat.EstimatedChargeRemaining, $batMode, $wearInfo)
    }

    # Active Power Plan + language-independent PROCTHROTTLEMAX hex -> %
    Write-Output ("Power Plan: " + (powercfg /getactivescheme))
    $rawPmax = powercfg /q SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX
    $hexMatches = [regex]::Matches(($rawPmax -join "`n"), '0x([0-9a-fA-F]{8})')
    if ($hexMatches.Count -ge 2) {
        $acPct = [Convert]::ToInt32($hexMatches[$hexMatches.Count - 2].Groups[1].Value, 16)
        $dcPct = [Convert]::ToInt32($hexMatches[$hexMatches.Count - 1].Groups[1].Value, 16)
        $pmaxNote = if ($acPct -lt 100 -or $dcPct -lt 100) { ' [WARN: cap below 100% disables/limits boost clock]' } else { '' }
        Write-Output ("  CPU Max (PROCTHROTTLEMAX): AC={0}% | DC={1}%{2}" -f $acPct, $dcPct, $pmaxNote)
    }

    Write-Output '=== THERMALS, THROTTLING & GPU ==='
    $tzList = @(Get-CimInstance Win32_PerfFormattedData_Counters_ThermalZoneInformation)
    if ($tzList.Count -gt 0) {
        $suspiciousCount = 0
        foreach ($tz in $tzList) {
            $cTemp = [math]::Round($tz.Temperature - 273.15, 1)
            if ($cTemp -le 0 -or $cTemp -eq 27.8 -or $cTemp -eq 27.9) { $suspiciousCount++ }
            Write-Output ("ThermalZone {0}: {1} C | PassiveLimit: {2}% | ThrottleReasons: {3}" -f $tz.Name, $cTemp, $tz.PercentPassiveLimit, $tz.ThrottleReasons)
        }
        if ($suspiciousCount -eq $tzList.Count) {
            Write-Output '  [NOTE] ACPI thermal sensor returned a static/generic reading; use HWiNFO or CoreTemp for exact core temps.'
        }
    } else {
        Write-Output 'ACPI ThermalZone: unavailable on this hardware (common on modern desktops/AMD/Intel; use HWiNFO for exact temps).'
    }

    Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation | Where-Object { $_.Name -eq '_Total' } | ForEach-Object {
        $flagTxt = if ($_.PerformanceLimitFlags -gt 0) { "ACTIVE (flags=0x{0:X}, thermal/power/policy cap)" -f [int]$_.PerformanceLimitFlags } else { '0 (none)' }
        Write-Output ("CPU Perf: Util:{0}% | %Perf:{1}% | Freq:{2} MHz | %Limit:{3}% | LimitFlags:{4}" -f $_.PercentProcessorUtility, $_.PercentProcessorPerformance, $_.ProcessorFrequency, $_.PercentPerformanceLimit, $flagTxt)
    }

    Get-CimInstance Win32_VideoController | ForEach-Object {
        Write-Output ("GPU: {0} | Status: {1} | Driver: {2}" -f $_.Name, $_.Status, $_.DriverVersion)
    }
    $gpuEngines = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine | Where-Object { $_.UtilizationPercentage -gt 0 })
    $gpuUtilSum = if ($gpuEngines.Count -gt 0) { [math]::Min(100, [math]::Round(($gpuEngines | Measure-Object UtilizationPercentage -Sum).Sum, 1)) } else { 0 }
    $gpuMemRows = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory)
    if ($gpuMemRows.Count -gt 0) {
        $dedMB = [math]::Round((($gpuMemRows | Measure-Object DedicatedUsage -Sum).Sum) / 1MB, 0)
        $shrMB = [math]::Round((($gpuMemRows | Measure-Object SharedUsage -Sum).Sum) / 1MB, 0)
        Write-Output ("Native GPU (Intel/AMD/NVIDIA): Util ~{0}% | Dedicated VRAM: {1} MB | Shared: {2} MB" -f $gpuUtilSum, $dedMB, $shrMB)
    }
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        Write-Output ("NVIDIA-SMI: " + (nvidia-smi --query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total,fan.speed --format=csv,noheader))
    }

    Write-Output '=== DISK & STORAGE ==='
    $physDisks = @(Get-PhysicalDisk)
    foreach ($pd in $physDisks) {
        $smartStr = ''
        if ($IsAdmin) {
            try {
                $rel = $pd | Get-StorageReliabilityCounter -ErrorAction Stop
                if ($rel) {
                    $smartStr = " | SMART: Temp={0}C Wear={1}% ReadErr={2} WriteErr={3} Hours={4}" -f $rel.Temperature, $rel.Wear, $rel.ReadErrorsTotal, $rel.WriteErrorsTotal, $rel.PowerOnHours
                }
            } catch {}
        }
        Write-Output ("Hardware: {0} ({1}/{2}) | Health: {3} ({4}) | {5} GB{6}" -f $pd.FriendlyName, $pd.MediaType, $pd.BusType, $pd.HealthStatus, $pd.OperationalStatus, [math]::Round($pd.Size / 1GB, 1), $smartStr)
    }
    if (-not $IsAdmin -and $physDisks.Count -gt 0) {
        Write-Output '  [NOTE] Detailed SMART metrics (NVMe temperature, wear %, read/write errors) require Administrator privileges.'
    }

    Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Used -or $_.Free } | ForEach-Object {
        $tot = [math]::Round(($_.Used + $_.Free) / 1GB, 1)
        $free = [math]::Round($_.Free / 1GB, 1)
        $pct = if ($tot -gt 0) { [math]::Round(($free / $tot) * 100, 1) } else { 0 }
        Write-Output ("Drive {0}: {1} GB free / {2} GB total ({3}% free)" -f $_.Name, $free, $tot, $pct)
    }

    # Real disk activity (1.5s delta: true 0-100% Active time + read/write latency in ms)
    foreach ($a in $diskRaw1) {
        $b = $diskRaw2 | Where-Object { $_.Name -eq $a.Name } | Select-Object -First 1
        if ($b) {
            $dt = [double]($b.Timestamp_Sys100NS - $a.Timestamp_Sys100NS)
            $idlePct = if ($dt -gt 0) { ([double]($b.PercentIdleTime - $a.PercentIdleTime) / $dt) * 100.0 } else { 100.0 }
            $activePct = [math]::Round([math]::Max(0, [math]::Min(100, 100.0 - $idlePct)), 1)
            $freq = [double]$b.Frequency_PerfTime
            $rOps = $b.AvgDisksecPerRead_Base - $a.AvgDisksecPerRead_Base
            $wOps = $b.AvgDisksecPerWrite_Base - $a.AvgDisksecPerWrite_Base
            $rMs = if ($rOps -gt 0 -and $freq -gt 0) { [math]::Round((([double]($b.AvgDisksecPerRead - $a.AvgDisksecPerRead) / $freq) / $rOps) * 1000.0, 2) } else { 0 }
            $wMs = if ($wOps -gt 0 -and $freq -gt 0) { [math]::Round((([double]($b.AvgDisksecPerWrite - $a.AvgDisksecPerWrite) / $freq) / $wOps) * 1000.0, 2) } else { 0 }
            $rKB = if ($dt -gt 0) { [math]::Round((([double]($b.DiskReadBytesPersec - $a.DiskReadBytesPersec)) / ($dt / 1e7)) / 1KB, 1) } else { 0 }
            $wKB = if ($dt -gt 0) { [math]::Round((([double]($b.DiskWriteBytesPersec - $a.DiskWriteBytesPersec)) / ($dt / 1e7)) / 1KB, 1) } else { 0 }
            Write-Output ("Activity {0}: Active:{1}% | Queue:{2} | Read:{3} KB/s ({4} ms) | Write:{5} KB/s ({6} ms)" -f $a.Name, $activePct, $b.CurrentDiskQueueLength, $rKB, $rMs, $wKB, $wMs)
        }
    }

    Write-Output '=== TOP 12 CPU (1.5s LIVE AVERAGE, EXCLUDING SELF) ==='
    $cores = [math]::Max(1, [Environment]::ProcessorCount)
    $p1Map = @{}
    foreach ($p in $procRaw1) { $p1Map[$p.IDProcess] = $p }
    $procMetrics = @()
    foreach ($b in $procRaw2) {
        if ($b.IDProcess -eq $PID) { continue }
        $a = $p1Map[$b.IDProcess]
        $cpuPct = 0.0
        $ioKB = 0.0
        if ($a) {
            $dt = [double]($b.Timestamp_Sys100NS - $a.Timestamp_Sys100NS)
            if ($dt -gt 0) {
                $cpuPct = (([double]($b.PercentProcessorTime - $a.PercentProcessorTime) / $dt) * 100.0) / $cores
                if ($cpuPct -lt 0) { $cpuPct = 0.0 }
                $ioKB = ([double]($b.IODataBytesPersec - $a.IODataBytesPersec)) / ($dt / 1e7) / 1KB
                if ($ioKB -lt 0) { $ioKB = 0.0 }
            }
        }
        $privMB = if ($b.Name -eq 'Memory Compression') { [math]::Round($b.WorkingSet / 1MB, 1) } else { [math]::Round($b.WorkingSetPrivate / 1MB, 1) }
        $procMetrics += [PSCustomObject]@{
            RawName  = $b.Name
            BaseName = ($b.Name -replace '#\d+$', '')
            PID      = $b.IDProcess
            CPU      = [math]::Round($cpuPct, 1)
            PrivMB   = $privMB
            IOKB     = [math]::Round($ioKB, 1)
        }
    }

    $topCpu = @($procMetrics | Where-Object { $_.CPU -gt 0 -or $_.IOKB -ge 500 } | Sort-Object CPU, IOKB -Descending | Select-Object -First 12)
    foreach ($r in $topCpu) {
        Write-Output ("{0,-28} PID:{1,-6} CPU:{2,5}% | PrivRAM:{3,7} MB | IO:{4,8} KB/s" -f $r.RawName, $r.PID, $r.CPU, $r.PrivMB, $r.IOKB)
    }

    Write-Output '=== TOP 12 PRIVATE RAM (GROUPED BY APP - TASK MANAGER METRIC) ==='
    $procMetrics | Group-Object BaseName | ForEach-Object {
        [PSCustomObject]@{
            App        = $_.Name
            Procs      = $_.Count
            PrivRAM_MB = [math]::Round((($_.Group | Measure-Object PrivMB -Sum).Sum), 1)
            CPU_Pct    = [math]::Round((($_.Group | Measure-Object CPU -Sum).Sum), 1)
        }
    } | Sort-Object PrivRAM_MB -Descending | Select-Object -First 12 | Format-Table -AutoSize

    Write-Output '=== DRIVER ERRORS (PNP) ==='
    $badDevs = @(Get-CimInstance Win32_PnPEntity | Where-Object { $_.ConfigManagerErrorCode -ne 0 })
    if ($badDevs.Count -gt 0) {
        foreach ($d in ($badDevs | Select-Object -First 10)) {
            Write-Output ("Error {0}: {1}" -f $d.ConfigManagerErrorCode, $d.Name)
        }
    } else {
        Write-Output 'No devices with driver errors.'
    }

    Write-Output '=== CRITICAL SYSTEM EVENTS (LAST 7 DAYS - THROTTLING/POWER/DISK/BSOD/GPU/WHEA) ==='
    $sysXPath = "*[System[TimeCreated[timediff(@SystemTime) <= 604800000] and (Level=1 or Level=2 or Level=3) and (" +
        "(Provider[@Name='Microsoft-Windows-Kernel-Processor-Power'] and EventID=37) or " +
        "(Provider[@Name='Microsoft-Windows-Kernel-Power'] and (EventID=41 or EventID=86 or EventID=87)) or " +
        "(Provider[@Name='disk'] and (EventID=7 or EventID=11 or EventID=51)) or " +
        "(Provider[@Name='stornvme' or @Name='storahci'] and EventID=129) or " +
        "(Provider[@Name='Ntfs'] and (EventID=55 or EventID=137)) or " +
        "(Provider[@Name='Volsnap'] and EventID=25) or " +
        "(Provider[@Name='Microsoft-Windows-WER-SystemErrorReporting' or @Name='BugCheck'] and EventID=1001) or " +
        "(Provider[@Name='Microsoft-Windows-WHEA-Logger'] and (EventID=17 or EventID=18 or EventID=19)) or " +
        "(Provider[@Name='Display' or @Name='nvlddmkm' or @Name='amdwddmg'] and (EventID=4101 or EventID=13 or EventID=14 or EventID=153))" +
    ")]]"
    $sysEvts = @(Get-WinEvent -LogName 'System' -FilterXPath $sysXPath -MaxEvents 200)
    if ($sysEvts.Count -gt 0) {
        $sysEvts | Group-Object ProviderName, Id | Sort-Object Count -Descending | ForEach-Object {
            $latest = $_.Group | Sort-Object TimeCreated -Descending | Select-Object -First 1
            $msg = if ($latest.Message) { ($latest.Message -replace "`r|`n", ' ') } else { '(no detail)' }
            Write-Output ("[{0} ID {1}] ({2}x, latest {3}): {4}" -f $latest.ProviderName, $latest.Id, $_.Count, $latest.TimeCreated.ToString('yyyy-MM-dd HH:mm'), $msg.Substring(0, [math]::Min(140, $msg.Length)))
        }
    } else {
        Write-Output 'No critical throttling, power, disk, BSOD, WHEA, or GPU driver events in the last 7 days.'
    }

    Write-Output '=== APPLICATION CRASHES / HANGS (LAST 7 DAYS - IDs 1000/1002) ==='
    $appXPath = "*[System[TimeCreated[timediff(@SystemTime) <= 604800000] and (EventID=1000 or EventID=1002)]]"
    $appEvts = @(Get-WinEvent -LogName 'Application' -FilterXPath $appXPath -MaxEvents 100)
    if ($appEvts.Count -gt 0) {
        $appSummary = foreach ($ae in $appEvts) {
            $appName = if ($ae.Properties -and $ae.Properties.Count -gt 0) { [string]$ae.Properties[0].Value } else { 'Unknown' }
            [PSCustomObject]@{ App = $appName; Id = $ae.Id; Time = $ae.TimeCreated }
        }
        $appSummary | Group-Object App, Id | Sort-Object Count -Descending | Select-Object -First 8 | ForEach-Object {
            $latest = $_.Group | Sort-Object Time -Descending | Select-Object -First 1
            $kind = if ($latest.Id -eq 1000) { 'Crash' } else { 'Hang' }
            Write-Output ("{0} ({1}): {2}x (latest {3})" -f $latest.App, $kind, $_.Count, $latest.Time.ToString('yyyy-MM-dd HH:mm'))
        }
    } else {
        Write-Output 'No application crashes (1000) or hangs (1002) in the last 7 days.'
    }

    Write-Output '=== ACTIVE STARTUP ITEMS (ENABLED) ==='
    $enabledStartup = @(Get-StartupInventory | Where-Object { $_.State -eq 'ENABLED' })
    $enabledStartup | Select-Object Scope, Name | Format-Table -AutoSize
}

function Invoke-DiskMap {
    $driveLetter = $Drive.TrimEnd(':', '\').ToUpper()
    $psDrive = Get-PSDrive -Name $driveLetter -PSProvider FileSystem -ErrorAction SilentlyContinue
    if (-not $psDrive) {
        Write-Output ("ERROR: Drive '{0}:' not found or inaccessible." -f $driveLetter)
        return
    }
    $rootPath = "${driveLetter}:\"
    $totalBytesVol = [double]($psDrive.Used + $psDrive.Free)
    $usedGB = [math]::Round($psDrive.Used / 1GB, 2)
    $freeGB = [math]::Round($psDrive.Free / 1GB, 2)
    $totGB  = [math]::Round($totalBytesVol / 1GB, 2)
    $pctFree = if ($totalBytesVol -gt 0) { [math]::Round(($psDrive.Free / $totalBytesVol) * 100, 1) } else { 0 }
    Write-Output ("Drive {0} | Used: {1} GB / {2} GB | Free: {3} GB ({4}% free)" -f $rootPath, $usedGB, $totGB, $freeGB, $pctFree)

    # Load fast Win32 BFS scanner (falls back automatically to pure .NET if CLM/EDR blocks Add-Type)
    $useWin32 = $false
    if (-not ('PcDocWin32DiskV2' -as [type])) {
        try {
            Add-Type -ErrorAction Stop -TypeDefinition @"
using System;
using System.IO;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class PcDocLargeFile {
    public long Bytes;
    public string Path;
}

public class PcDocScanResult {
    public long Bytes;
    public long Files;
    public bool TimedOut;
    public List<PcDocLargeFile> LargeFiles = new List<PcDocLargeFile>();
}

public static class PcDocWin32DiskV2 {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct WIN32_FIND_DATAW {
        public uint dwFileAttributes;
        public uint ftCL, ftCH, ftAL, ftAH, ftWL, ftWH;
        public uint nFileSizeHigh, nFileSizeLow, dwReserved0, dwReserved1;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string cFileName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string cAlternateFileName;
    }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr FindFirstFileExW(string lpFileName, int fInfoLevelId, out WIN32_FIND_DATAW lpFindFileData, int fSearchOp, IntPtr lpSearchFilter, int dwAdditionalFlags);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern bool FindNextFileW(IntPtr hFindFile, out WIN32_FIND_DATAW lpFindFileData);
    [DllImport("kernel32.dll")]
    static extern bool FindClose(IntPtr hFindFile);

    static readonly IntPtr INVALID = new IntPtr(-1);
    const uint DIR = 0x10;
    const uint REPARSE = 0x400;
    const uint CLOUD_FILE = 0x400000 | 0x1000;
    const uint CLOUD_DIR = 0x40000;

    public static PcDocScanResult ScanBfs(string startDir, int maxMs, long minLargeBytes) {
        var res = new PcDocScanResult();
        var sw = System.Diagnostics.Stopwatch.StartNew();
        var queue = new Queue<string>();
        queue.Enqueue(startDir);

        while (queue.Count > 0) {
            if (maxMs > 0 && sw.ElapsedMilliseconds > maxMs) { res.TimedOut = true; break; }
            string dir = queue.Dequeue();
            string q = (dir.StartsWith(@"\\?\") ? dir : @"\\?\" + dir).TrimEnd('\\') + @"\*";
            WIN32_FIND_DATAW fd;
            IntPtr h = FindFirstFileExW(q, 1, out fd, 0, IntPtr.Zero, 2);
            if (h == INVALID) continue;
            try {
                do {
                    string name = fd.cFileName;
                    if (name == "." || name == "..") continue;
                    if ((fd.dwFileAttributes & DIR) != 0) {
                        bool isReparse = (fd.dwFileAttributes & REPARSE) != 0;
                        bool isCloudDir = (fd.dwFileAttributes & CLOUD_DIR) != 0;
                        bool isCloudTag = (fd.dwReserved0 & 0x0FFFFFFFu) >= 0x0000001Au && (fd.dwReserved0 & 0x90000000u) == 0x90000000u;
                        if ((!isReparse || isCloudTag) && !isCloudDir) {
                            queue.Enqueue(dir.TrimEnd('\\') + "\\" + name);
                        }
                    } else if ((fd.dwFileAttributes & CLOUD_FILE) == 0) {
                        long sz = ((long)fd.nFileSizeHigh << 32) | fd.nFileSizeLow;
                        res.Bytes += sz;
                        res.Files++;
                        if (minLargeBytes > 0 && sz >= minLargeBytes && res.LargeFiles.Count < 200) {
                            res.LargeFiles.Add(new PcDocLargeFile { Bytes = sz, Path = dir.TrimEnd('\\') + "\\" + name });
                        }
                    }
                } while (FindNextFileW(h, out fd));
            } finally { FindClose(h); }
        }
        return res;
    }
}
"@
            $useWin32 = $true
        } catch {
            Write-Output '[NOTE] Win32 scanner blocked by local policy (CLM/EDR); using pure .NET fallback.'
            $useWin32 = $false
        }
    } else {
        $useWin32 = $true
    }

    function Scan-FolderBfs([string]$path, [int]$limitMs, [long]$minLargeBytes) {
        if ($useWin32) {
            return [PcDocWin32DiskV2]::ScanBfs($path, $limitMs, $minLargeBytes)
        }
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $q = New-Object System.Collections.Generic.Queue[string]
        $q.Enqueue($path)
        $bytes = [long]0; $files = [long]0; $to = $false
        $large = New-Object System.Collections.ArrayList
        while ($q.Count -gt 0) {
            if ($limitMs -gt 0 -and $sw.ElapsedMilliseconds -gt $limitMs) { $to = $true; break }
            $cur = $q.Dequeue()
            try {
                $di = New-Object System.IO.DirectoryInfo($cur)
                foreach ($f in $di.EnumerateFiles()) {
                    $attr = [int]$f.Attributes
                    if (($attr -band 0x401000) -ne 0) { continue }
                    $bytes += $f.Length; $files++
                    if ($minLargeBytes -gt 0 -and $f.Length -ge $minLargeBytes -and $large.Count -lt 200) {
                        [void]$large.Add([PSCustomObject]@{ Bytes = $f.Length; Path = $f.FullName })
                    }
                }
                foreach ($sd in $di.EnumerateDirectories()) {
                    $attr = [int]$sd.Attributes
                    if (($attr -band 0x40400) -ne 0) { continue }
                    $q.Enqueue($sd.FullName)
                }
            } catch {}
        }
        return [PSCustomObject]@{ Bytes = $bytes; Files = $files; TimedOut = $to; LargeFiles = $large }
    }

    Write-Output "=== ROOT FILES & HIDDEN SPACE HOGS ($rootPath) ==="
    Get-ChildItem $rootPath -File -Force | Where-Object { $_.Length -ge 100MB } |
        Sort-Object Length -Descending | ForEach-Object {
            Write-Output ("{0,7:N2} GB  {1}" -f ($_.Length / 1GB), $_.Name)
        }

    $sysDriveLetter = $env:SystemDrive.TrimEnd(':').ToUpper()
    $allLargeFiles = @{}
    $minLargeBytes = [long]$MinFileMB * 1MB

    if ($driveLetter -eq $sysDriveLetter) {
        $vhdxCandidates = @()
        $vhdxRoots = @(
            "$env:LOCALAPPDATA\Docker\wsl",
            "$env:LOCALAPPDATA\Packages"
        )
        foreach ($vr in $vhdxRoots) {
            if (Test-Path $vr) {
                $vhdxCandidates += @(Get-ChildItem -LiteralPath $vr -Filter '*.vhdx' -Recurse -File -Force -ErrorAction SilentlyContinue)
            }
        }
        foreach ($vf in ($vhdxCandidates | Sort-Object Length -Descending | Select-Object -First 8)) {
            Write-Output ("{0,7:N2} GB  [WSL/Docker VHDX] {1}" -f ($vf.Length / 1GB), $vf.FullName)
            $allLargeFiles[$vf.FullName] = $vf.Length
        }

        $knownDirs = @(
            @{ Label = 'Windows Update Cache'; Path = "$env:SystemRoot\SoftwareDistribution\Download" },
            @{ Label = 'Windows CBS Logs';     Path = "$env:SystemRoot\Logs\CBS" },
            @{ Label = 'Windows Installer';    Path = "$env:SystemRoot\Installer" },
            @{ Label = 'User CrashDumps';      Path = "$env:LOCALAPPDATA\CrashDumps" }
        )
        foreach ($kd in $knownDirs) {
            if (Test-Path $kd.Path) {
                $r = Scan-FolderBfs $kd.Path 600 $minLargeBytes
                if ($r.Bytes -ge 100MB -or $r.TimedOut) {
                    $flag = if ($r.TimedOut) { '+' } else { ' ' }
                    Write-Output ("{0,7:N2} GB{1} [{2}] {3}" -f ($r.Bytes / 1GB), $flag, $kd.Label, $kd.Path)
                }
            }
        }
    }

    try {
        $shell = New-Object -ComObject Shell.Application
        $rb = $shell.NameSpace(10)
        $rbSize = [long]0
        foreach ($it in $rb.Items()) { $rbSize += [long]$it.Size }
        Write-Output ("{0,7:N2} GB  [Recycle Bin] {1} items" -f ($rbSize / 1GB), $rb.Items().Count)
    } catch {}

    if ($IsAdmin) {
        $vss = vssadmin list shadowstorage /for=${driveLetter}: 2>$null
        $vssMatch = $vss | Select-String 'Usado|Used|Alocado|Allocated|Maximo|Maximum'
        if ($vssMatch) {
            Write-Output '--- Shadow Copies (VSS) ---'
            $vssMatch | ForEach-Object { Write-Output ("  " + $_.Line.Trim()) }
        }
    } else {
        Write-Output '  [NOTE] Shadow Copies (VSS) and detailed C:\Windows\WinSxS sizing require Administrator privileges.'
    }

    # Global-budget BFS scan (guarantees predictable finish time on full drives)
    $globalSw = [System.Diagnostics.Stopwatch]::StartNew()
    $maxTotalMs = [int]($MaxTotalSec * 1000)

    function Scan-Group($parent, $skipNames, $top = 10) {
        $script:__scanRows = @()
        if (-not (Test-Path $parent)) { return }
        if ($globalSw.ElapsedMilliseconds -ge $maxTotalMs) { return }
        $rows = @()
        $minBytes = [long]$MinMB * 1MB
        $dirs = @(Get-ChildItem -LiteralPath $parent -Directory -Force -ErrorAction SilentlyContinue)
        foreach ($d in $dirs) {
            if ($skipNames -and ($d.Name -in $skipNames)) { continue }
            $remMs = $maxTotalMs - [int]$globalSw.ElapsedMilliseconds
            if ($remMs -le 100) { break }
            $curBudget = [math]::Min($BudgetMs, $remMs)
            $r = Scan-FolderBfs $d.FullName $curBudget $minLargeBytes
            foreach ($lf in $r.LargeFiles) {
                $allLargeFiles[$lf.Path] = $lf.Bytes
            }
            if ($r.Bytes -ge $minBytes -or $r.TimedOut) {
                $rows += [PSCustomObject]@{
                    GB       = [math]::Round($r.Bytes / 1GB, 2)
                    Partial  = $(if ($r.TimedOut) { '+' } else { ' ' })
                    Files    = $r.Files
                    Name     = $d.Name
                    FullName = $d.FullName
                }
            }
        }
        if ($rows.Count -gt 0) {
            Write-Output "=== $parent (BFS, '+' = hit ${BudgetMs}ms per-folder cap) ==="
            $rows | Sort-Object GB -Descending | Select-Object -First $top | ForEach-Object {
                Write-Output ("{0,7:N2} GB{1} | {2,7} files | {3}" -f $_.GB, $_.Partial, $_.Files, $_.Name)
            }
        }
        $script:__scanRows = $rows
    }

    Scan-Group $rootPath @('Windows', 'System Volume Information', '$Recycle.Bin') 10
    $rootRows = $script:__scanRows
    if ($driveLetter -eq $sysDriveLetter) {
        Scan-Group $env:USERPROFILE @() 12
        Scan-Group $env:LOCALAPPDATA @() 12
        Scan-Group "$env:LOCALAPPDATA\Programs" @() 10
        Scan-Group $env:APPDATA @() 8
        Scan-Group "${driveLetter}:\Program Files" @() 10
        Scan-Group "${driveLetter}:\Program Files (x86)" @() 6
        Scan-Group "$env:USERPROFILE\OneDrive" @() 8
    } else {
        foreach ($rr in ($rootRows | Sort-Object GB -Descending | Select-Object -First 4)) {
            Scan-Group $rr.FullName @() 8
        }
    }

    if ($allLargeFiles.Count -gt 0) {
        Write-Output "=== TOP 15 LARGEST INDIVIDUAL FILES (>= ${MinFileMB} MB) ==="
        $allLargeFiles.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 15 | ForEach-Object {
            Write-Output ("{0,7:N2} GB  {1}" -f ($_.Value / 1GB), $_.Key)
        }
    }
    Write-Output ("Scan duration: {0:N1}s (configured cap: {1}s)" -f ($globalSw.ElapsedMilliseconds / 1000.0), $MaxTotalSec)
}

function Set-StartupState([bool]$Disable) {
    $inv = @(Get-StartupInventory)
    $targets = @()
    $seenKeys = @{}

    function Test-IsProtected([string]$name) {
        if (Test-MatchesAny $name $CriticalProtectedPatterns) { return 'CRITICAL' }
        if ((Test-MatchesAny $name $CloudProtectedPatterns) -and -not $IncludeOneDrive) { return 'CLOUD' }
        return 'NONE'
    }

    if ($Disable -and $Preset -eq 'Heavy') {
        foreach ($it in $inv) {
            if ($it.State -ne 'ENABLED') { continue }
            if ($it.Scope -in @('HKLM_Run', 'HKLM_Run32', 'StartupFolder_All', 'ScheduledTask')) { continue }
            $prot = Test-IsProtected $it.Name
            if ($prot -ne 'NONE') { continue }
            if ((Test-MatchesAny $it.Name $HeavyPresetPatterns) -or ($IncludeOneDrive -and $it.Name -like 'OneDrive*')) {
                $k = "{0}|{1}" -f $it.Scope, $it.Target
                if (-not $seenKeys.ContainsKey($k)) { $seenKeys[$k] = $true; $targets += $it }
            }
        }
    }

    if ($Names.Count -gt 0) {
        $expandedNames = @()
        foreach ($rawN in $Names) {
            if ($null -ne $rawN) {
                $expandedNames += ($rawN -split '[,;]')
            }
        }
        foreach ($n in $expandedNames) {
            $trimmed = if ($n) { $n.Trim() } else { '' }
            if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed -match '^[\*\?]+$') {
                Write-Output ("BLOCKED: invalid blanket wildcard in -Names ('{0}'). Specify explicit item names." -f $n)
                continue
            }
            foreach ($it in $inv) {
                if ($it.Name -like $trimmed) {
                    if ($Disable) {
                        $prot = Test-IsProtected $it.Name
                        if ($prot -eq 'CRITICAL' -and -not $Force) {
                            Write-Output ("PROTECTED (skipped): [{0}] {1} (critical AV/driver; pass -Force only if certain)" -f $it.Scope, $it.Name)
                            continue
                        }
                        if ($prot -eq 'CLOUD' -and -not $Force) {
                            Write-Output ("PROTECTED (skipped): [{0}] {1} (cloud sync preserved; pass -IncludeOneDrive to opt in)" -f $it.Scope, $it.Name)
                            continue
                        }
                    }
                    $k = "{0}|{1}" -f $it.Scope, $it.Target
                    if (-not $seenKeys.ContainsKey($k)) { $seenKeys[$k] = $true; $targets += $it }
                }
            }
        }
    }

    if ($targets.Count -eq 0) {
        Write-Output 'No eligible startup entries matched.'
        return
    }

    $ft = [BitConverter]::GetBytes([DateTime]::UtcNow.ToFileTimeUtc())
    $bytes = if ($Disable) { [byte[]](3, 0, 0, 0) + $ft } else { [byte[]](2, 0, 0, 0) + [byte[]](0, 0, 0, 0, 0, 0, 0, 0) }
    $approvedPaths = @{
        'HKCU_Run'           = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
        'StartupFolder_User' = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder'
        'HKLM_Run'           = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
        'HKLM_Run32'         = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32'
        'StartupFolder_All'  = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder'
    }

    $verb = if ($Disable) { 'DISABLE' } else { 'ENABLE' }
    foreach ($t in $targets) {
        if ($t.Scope -eq 'ScheduledTask') {
            Write-Output ("SKIP [ScheduledTask] {0} (manage in Windows Task Scheduler if needed)" -f $t.Name)
            continue
        }
        $needsAdmin = $t.Scope -in @('HKLM_Run', 'HKLM_Run32', 'StartupFolder_All')
        if ($needsAdmin -and -not $IsAdmin) {
            Write-Output ("SKIP [{0}] {1} (requires Administrator privileges)" -f $t.Scope, $t.Name)
            continue
        }
        if ($DryRun) {
            Write-Output ("[DRY-RUN] {0} [{1}] {2}" -f $verb, $t.Scope, $t.Name)
            continue
        }
        try {
            if ($t.Scope -eq 'MSIX') {
                $val = if ($Disable) { 1 } else { 2 }
                Set-ItemProperty -Path $t.Target -Name 'State' -Value $val -Type DWord -ErrorAction Stop
                Write-Output ("OK {0} [MSIX]: {1}" -f $verb, $t.Name)
            } elseif ($approvedPaths.ContainsKey($t.Scope)) {
                $regPath = $approvedPaths[$t.Scope]
                if (-not (Test-Path $regPath)) { New-Item -Path $regPath -Force -ErrorAction Stop | Out-Null }
                Set-ItemProperty -Path $regPath -Name $t.Name -Value $bytes -Type Binary -ErrorAction Stop
                Write-Output ("OK {0} [{1}]: {2}" -f $verb, $t.Scope, $t.Name)
            }
        } catch {
            Write-Output ("ERROR {0} [{1}] {2}: {3}" -f $verb, $t.Scope, $t.Name, $_.Exception.Message)
        }
    }
}

function Invoke-CleanupSafe {
    $cutoff = (Get-Date).AddHours(-1 * [math]::Abs($MinAgeHours))
    $targets = @(
        @{ Path = "$env:TEMP";                   Label = 'User Temp';       UseAge = $true },
        @{ Path = "$env:SystemRoot\Temp";        Label = 'Windows Temp';    UseAge = $true },
        @{ Path = "$env:LOCALAPPDATA\CrashDumps"; Label = 'User CrashDumps'; UseAge = $false }
    )
    $totalBytes = [long]0
    $skippedRecent = 0

    Write-Output ("Safety filter: preserving temp files modified in the last {0}h." -f [math]::Abs($MinAgeHours))

    foreach ($t in $targets) {
        if (-not (Test-Path $t.Path)) { continue }
        try {
            $null = Get-ChildItem -LiteralPath $t.Path -Force -ErrorAction Stop | Select-Object -First 1
        } catch [System.UnauthorizedAccessException] {
            Write-Output ("{0} ({1}): [ACCESS DENIED - requires Administrator]" -f $t.Path, $t.Label)
            continue
        } catch {
            Write-Output ("{0} ({1}): [UNAVAILABLE - {2}]" -f $t.Path, $t.Label, $_.Exception.Message)
            continue
        }

        $allFiles = @(Get-ChildItem -LiteralPath $t.Path -Recurse -File -Force -ErrorAction SilentlyContinue)
        if ($t.UseAge -and $MinAgeHours -gt 0) {
            $eligible = @($allFiles | Where-Object { $_.LastWriteTime -lt $cutoff })
            $skippedRecent += ($allFiles.Count - $eligible.Count)
        } else {
            $eligible = $allFiles
        }

        $sz = [long](($eligible | Measure-Object Length -Sum).Sum)
        $totalBytes += $sz
        Write-Output ("{0} ({1}): {2:N2} GB ({3} eligible of {4} files)" -f $t.Path, $t.Label, ($sz / 1GB), $eligible.Count, $allFiles.Count)

        if (-not $DryRun -and $eligible.Count -gt 0) {
            foreach ($f in $eligible) {
                Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
            }
            Get-ChildItem -LiteralPath $t.Path -Recurse -Directory -Force -ErrorAction SilentlyContinue |
                Sort-Object { $_.FullName.Length } -Descending |
                ForEach-Object {
                    if ($_.LastWriteTime -lt $cutoff -and @(Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue).Count -eq 0) {
                        Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
                    }
                }
        }
    }

    if ($skippedRecent -gt 0) {
        Write-Output ("Preserved for safety (modified < {0}h): {1} files." -f [math]::Abs($MinAgeHours), $skippedRecent)
    }

    if ($IncludeRecycleBin) {
        $rbBytes = [long]0; $rbCount = 0
        try {
            $shell = New-Object -ComObject Shell.Application
            $rb = $shell.NameSpace(10)
            $rbCount = $rb.Items().Count
            foreach ($it in $rb.Items()) { $rbBytes += [long]$it.Size }
        } catch {}
        if ($DryRun) {
            $totalBytes += $rbBytes
            Write-Output ("[DRY-RUN] Recycle Bin would be emptied: {0:N2} GB ({1} items)." -f ($rbBytes / 1GB), $rbCount)
        } else {
            Clear-RecycleBin -Force -ErrorAction SilentlyContinue
            Write-Output ("OK: Recycle Bin emptied ({0:N2} GB / {1} items)." -f ($rbBytes / 1GB), $rbCount)
        }
    }

    $sysDrive = $env:SystemDrive.TrimEnd(':')
    if ($DryRun) {
        Write-Output ("[DRY-RUN] Estimated safe cleanup total: {0:N2} GB" -f ($totalBytes / 1GB))
    } else {
        $free = [math]::Round((Get-PSDrive $sysDrive).Free / 1GB, 2)
        Write-Output ("Safe cleanup complete. Current free space on {0}: {1} GB" -f $env:SystemDrive, $free)
    }
}

switch ($Mode) {
    'diagnose'        { Invoke-Diagnose }
    'diskmap'         { Invoke-DiskMap }
    'startup-audit'   { Get-StartupInventory | Select-Object Scope, State, Name | Format-Table -AutoSize }
    'startup-disable' { Set-StartupState -Disable $true }
    'startup-enable'  { Set-StartupState -Disable $false }
    'cleanup-safe'    { Invoke-CleanupSafe }
}
