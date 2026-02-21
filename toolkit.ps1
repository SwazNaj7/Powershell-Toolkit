#Windows 11 powershell toolkit
#Made by Najay Green

."$PSScriptRoot\modules\SystemInfo.ps1"

while ($true)
{
    Write-Host "`n========== System Toolkit =========="
    Write-Host "1) System Information"
    Write-Host "2) Live Stats for Monitoring"
    Write-Host "3) Exit"
    Write-Host "===================================="
    $choice = Read-Host "Choose an Option"

    switch ($choice)
    {
        "1" { 
            Get-System-Info
        }
        "2" { 
            # Live Stats submenu
            Write-Host "1) CPU Stats"
            Write-Host "2) RAM Stats"
            Write-Host "3) Disk Stats"
            Write-Host "4) View Processes"
            Write-Host "5) Back to Main Menu"
            $subChoice = Read-Host "Choose an Option"
            
            switch ($subChoice)
            {
                "1" { Get-CPU-Stats }
                "2" { Get-RAM-Stats }
                "3" { Get-Disk-Stats | Format-List }
                "4" { Get-Process-Info }
                "5" { continue }
                default { 
                    Write-Host "Invalid option. Please choose 1-3." -ForegroundColor Red 
                }
            }
        }
        "3" { 
            Write-Host "Exiting..."
            exit 
        }
        default { 
            Write-Host "Invalid option. Please choose 1-3." -ForegroundColor Red 
        }
    }
}