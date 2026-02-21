#Show:
#OS name & version
#CPU model + usage
#RAM total / used
#Disk usage
#System uptime
#Process information
function Get-System-Info {
    #OS Name and Computer Name
    $os = Get-CimInstance Win32_Operatingsystem | Select-Object -expand Caption
    $displayVersion = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").DisplayVersion
    $computerName = (Get-ItemProperty -Path "HKLM:\HARDWARE\DESCRIPTION\System\BIOS").SystemProductName

    #CPU Model + info
    $cpuName = (Get-ItemProperty -Path "HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0").ProcessorNameString
    $coreCountPhysical, $coreCountLogical = 
    ($cpuInfo = Get-CimInstance -ClassName Win32_Processor).NumberOfCores, 
    $cpuInfo.NumberOfLogicalProcessors

    #PC Uptime
    $osInfo = Get-CimInstance Win32_OperatingSystem
    $lastBoot = $osInfo.LastBootUpTime
    $uptime = (Get-Date) - $lastBoot

    #GPU Model
    $gpuInfo = Get-CimInstance Win32_VideoController

    Write-Host ("OS Name             : {0}" -f $os)
    Write-Host ("OS Build Number     : {0}" -f $displayVersion)
    Write-Host ("Computer Name       : {0}" -f $computerName)
    Write-Host ("CPU Name            : {0}" -f $cpuName)
    Write-Host ("CPU Physical Cores  : {0}" -f $coreCountPhysical)
    Write-Host ("CPU Logical Cores   : {0}" -f $coreCountLogical)
    Write-Host ("System Uptime       : {0} days, {1} hours, {2} minutes" -f $uptime.Days, $uptime.Hours, $uptime.Minutes)
    Write-Host ("Last Boot Time      : {0}" -f $lastBoot)
    
    foreach ($gpu in $gpuInfo)
    {
        Write-Host ("GPU Name            : {0}" -f $gpu.Name)
        Write-Host ("Driver Version      : {0}" -f $gpu.DriverVersion)
        Write-Host ("Video Processor     : {0}" -f $gpu.VideoProcessor)

        # get vram using dxdiag
        $vramGB = 0
        try {
            $regKeys = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*" -ErrorAction SilentlyContinue
            foreach ($key in $regKeys) {
                if ($key.DriverDesc -eq $gpu.Name) {
                    # HardwareInformation.qwMemorySize contains the actual VRAM in bytes
                    if ($key.'HardwareInformation.qwMemorySize') {
                        $vramGB = [math]::round($key.'HardwareInformation.qwMemorySize' / 1GB, 2)
                        break
                    }
                    elseif ($key.'HardwareInformation.MemorySize') {
                        $vramGB = [math]::round($key.'HardwareInformation.MemorySize' / 1MB / 1024, 2)
                        break
                    }
                }
            }
        }
        catch {
        }
        
        # Fallback to AdapterRAM if registry method failed
        if ($vramGB -eq 0) {
            $vramGB = [math]::round($gpu.AdapterRAM / 1GB, 2)
        }
        
        Write-Host ("VRAM                : {0} GB" -f $vramGB)
        Write-Host ""
    }
}

function Get-CPU-Stats
{
    Write-Host "`nLive CPU Stats (Press CTRL + C to Stop):`n"
    $barLength = 30
    
    while ($true) {
        $cpu = (Get-Counter '\Processor(_Total)\% Processor Time').CounterSamples.CookedValue
        $cpuRounded = [math]::Round($cpu, 1)
        $cpuFilled = [math]::Round(($cpu / 100) * $barLength)
        $cpuBar = "#" * $cpuFilled + "-" * ($barLength - $cpuFilled)

        Write-Host ("`rCPU Usage: [{0}] {1}% " -f $cpuBar, $cpuRounded) -NoNewline
        Start-Sleep -Milliseconds 500
    }
}

function Get-RAM-Stats
{
    Write-Host "`nLive RAM Stats (Press CTRL + C to Stop):`n"

    $barLength = 30

    while ($true) {
        # Get RAM info
        $os = Get-CimInstance Win32_OperatingSystem
        $totalGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 2)
        $freeGB = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
        $usedGB = [math]::Round($totalGB - $freeGB, 2)
        $ramPercent = ($usedGB / $totalGB) * 100
        $ramRounded = [math]::Round($ramPercent, 1)
        
        #creating a progress bar
        $ramFilled = [math]::Round(($ramPercent / 100) * $barLength)
        $ramBar = "#" * $ramFilled + "-" * ($barLength - $ramFilled)
        
        # Update same line for refresh
        Write-Host ("`rRAM Usage: [{0}] {1}% ({2}/{3} GB)      " -f $ramBar, $ramRounded, $usedGB, $totalGB) -NoNewline
        Start-Sleep -Milliseconds 500
    }
}

function Get-Disk-Stats #gets all disk stats from all drives
{
    foreach ($disk in Get-CimInstance Win32_DiskDrive)
    {
        $diskMetadata = Get-Disk | Where-Object {$_.Number -eq $disk.Index} | Select-Object -First 1

        $partitions = Get-CimAssociatedInstance -ResultClassName Win32_DiskPartition -InputObject $disk
        foreach($partition in $partitions)
        {
            $drives = Get-CimAssociatedInstance -ResultClassName Win32_LogicalDisk -InputObject $partition

            foreach($drive in $drives)
            {
                $totalSpace = [math]::Round($drive.Size / 1GB, 3)
                $freeSpace  = [math]::Round($drive.FreeSpace / 1GB, 3)
                $usedSpace  = [math]::Round($totalSpace - $freeSpace, 3)

                $volume = Get-Volume | Where-Object { $_.DriveLetter -eq $drive.DeviceID.Trim(":") } | Select-Object -First 1
                [PSCustomObject]@{
                    DriveLetter   = $drive.DeviceID
                    Number        = $disk.Index

                    Manufacturer  = $diskMetadata.Manufacturer
                    Model         = $diskMetadata.Model
                    SerialNumber  = $diskMetadata.SerialNumber.Trim() 
                    Name          = $disk.Caption

                    FileSystem    = $volume.FileSystem
                    PartitionKind = $diskMetadata.PartitionStyle

                    TotalSpace    = $totalSpace
                    FreeSpace     = $freeSpace
                    UsedSpace     = $usedSpace

                    Drive         = $drive
                    Partition     = $partition
                    Disk          = $disk
                }
            }
        }
    }
}

function Format-ProcessList #(sortby, top, title)
{
    param(
        [Parameter(Mandatory=$true)]
        [string]$SortBy,
        
        [Parameter(Mandatory=$false)]
        [int]$Top = 0,
        
        [Parameter(Mandatory=$false)]
        [string]$Title = ""
    )
    
    if ($Title) {
        Write-Host "`n$Title`n"
    }
    
    $processes = Get-Process | Sort-Object $SortBy -Descending
    
    if ($Top -gt 0) {
        $processes = $processes | Select-Object -First $Top # select-object -first 5 
    }
    
    $processes | Format-Table ProcessName, Id, 
        @{Label="Memory(MB)"; Expression={[math]::Round($_.WorkingSet64 / 1MB, 2)}},
        @{Label="CPU(s)"; Expression={[math]::Round($_.CPU, 2)}} -AutoSize
}

function Get-Process-Info #gets all process info, ability to filter out processes
{
    Write-Host "`nProcess Information Options:"
    Write-Host "1. Top N CPU users"
    Write-Host "2. Top N RAM users"
    Write-Host "3. All processes"
    Write-Host ""
    
    $choice = Read-Host "Select an option (1-3)"
    
    switch ($choice) {
        "1" {
            $n = Read-Host "Enter the number of top CPU processes to display"
            if ($n -match '^\d+$' -and [int]$n -gt 0) {
                Format-ProcessList -SortBy "CPU" -Top ([int]$n) -Title "Top $n CPU Users:"
            } else {
                Write-Host "Invalid number. Using default of 5."
                Format-ProcessList -SortBy "CPU" -Top 5 -Title "Top 5 CPU Users:"
            }
        }
        "2" {
            $n = Read-Host "Enter the number of top RAM processes to display"
            if ($n -match '^\d+$' -and [int]$n -gt 0) {
                Format-ProcessList -SortBy "WorkingSet64" -Top ([int]$n) -Title "Top $n RAM Users:"
            } else {
                Write-Host "Invalid number. Using default of 5."
                Format-ProcessList -SortBy "WorkingSet64" -Top 5 -Title "Top 5 RAM Users:"
            }
        }
        "3" {
            Format-ProcessList -SortBy "WorkingSet64" -Title "All Processes:"
        }
        default {
            Write-Host "Invalid option. Showing all processes."
            Format-ProcessList -SortBy "WorkingSet64" -Title "All Processes:"
        }
    }
}