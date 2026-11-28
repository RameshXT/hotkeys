<#
.SYNOPSIS
    xtkeys is a command-line management tool and installer for AutoHotkey-based system hotkeys.

.DESCRIPTION
    This script manages an AutoHotkey hotkey script. It allows installing, checking the status
    of running hotkey scripts, restarting them, updating them from GitHub, performing clean uninstalls,
    and showing help.

.PARAMETER Command
    The action command to execute: 'status', 'update', 'restart', 'uninstall', 'install', 'help', 'doctor', 'default'.

.PARAMETER IncludeAhk
    Switch parameter for `uninstall` to also uninstall the AutoHotkey compiler.

.PARAMETER Force
    Switch parameter to bypass prompts during uninstallation.

.EXAMPLE
    .\xtkeys.ps1 install
    Installs AutoHotkey, downloads hotkeys, and sets up startup shortcut & PATH.

.EXAMPLE
    .\xtkeys.ps1 status
    Checks if hotkeys.ahk is currently running and prints its process ID.

.EXAMPLE
    .\xtkeys.ps1 update
    Downloads the latest release of hotkeys.ahk and xtkeys.ps1 and restarts the script.

.EXAMPLE
    .\xtkeys.ps1 restart
    Restarts the hotkeys application background process.

.EXAMPLE
    .\xtkeys.ps1 uninstall
    Uninstalls the application, removes the startup link, and cleans up the user PATH.

.EXAMPLE
    .\xtkeys.ps1 help
    Displays the user help screen.

.NOTES
    Author: RameshXT
    Repository: hotkeys
    AUTO-GENERATED from src/ps/Core.ps1 by build.ps1 - edit src/ps/Core.ps1 instead.
#>
[CmdletBinding()]
[OutputType([void])]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [ValidateSet('status', 'update', 'restart', 'uninstall', 'install', 'help', 'doctor', 'default')]
    [string]$Command = 'default',

    [Parameter(Mandatory = $false)]
    [switch]$IncludeAhk,

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

# {{CORE_PS1}}

function Invoke-Help {
    Write-Host ''
    Write-UI 'xtkeys command-line management tool' 'INFO'
    Write-Host ''
    Write-Host 'Commands:' -ForegroundColor White
    Write-Host '  xtkeys status      Check if hotkeys are running'     -ForegroundColor Cyan
    Write-Host '  xtkeys update      Download latest version & restart' -ForegroundColor Cyan
    Write-Host '  xtkeys restart     Restart hotkeys background process' -ForegroundColor Cyan
    Write-Host '  xtkeys doctor      Diagnose environment and runtime'  -ForegroundColor Cyan
    Write-Host '  xtkeys uninstall   Remove everything cleanly'        -ForegroundColor Cyan
    Write-Host '  xtkeys install     Install or reinstall hotkeys'     -ForegroundColor Cyan
    Write-Host '  xtkeys help        Show this help message'           -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'Web install (any Windows machine):' -ForegroundColor White
    Write-Host "  irm https://github.com/$REPO_OWNER/$REPO_NAME/releases/latest/download/install.ps1 | iex" -ForegroundColor DarkCyan
    Write-Host ''
}

switch ($Command) {
    'default' {
        if (Test-Path $AHK_FILE) {
            Invoke-Help
        } else {
            Invoke-Install
        }
    }
    'install'   { Invoke-Install }
    'status'    { Invoke-Status }
    'update'    { Invoke-Update }
    'restart'   { Invoke-Restart }
    'doctor'    { Invoke-Doctor }
    'uninstall' { Invoke-Uninstall }
    'help'      { Invoke-Help }
    Default {
        throw "Invalid command received: $Command"
    }
}
