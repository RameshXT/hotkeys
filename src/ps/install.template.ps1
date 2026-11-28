<#
.SYNOPSIS
    xtkeys installer script.

.DESCRIPTION
    This script downloads and installs AutoHotkey, the hotkeys.ahk script, and the xtkeys CLI
    manager. It adds the installation folder to the user's PATH environment variable and
    creates a Startup shortcut to automatically run the hotkey script on login.

.PARAMETER Command
    Action to execute. Default is 'install'.

.PARAMETER IncludeAhk
    Switch parameter for `uninstall` to also uninstall the AutoHotkey compiler.

.PARAMETER Force
    Switch parameter to bypass prompts during uninstallation.

.EXAMPLE
    .\install.ps1
    Runs the full installation/re-installation workflow.

.NOTES
    Author: RameshXT
    Repository: hotkeys
    AUTO-GENERATED from src/ps/Core.ps1 by build.ps1 - edit src/ps/Core.ps1 instead.
#>
[CmdletBinding()]
[OutputType([void])]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [ValidateSet('install', 'status', 'update', 'restart', 'doctor', 'uninstall', 'help')]
    [string]$Command = 'install',

    [Parameter(Mandatory = $false)]
    [switch]$IncludeAhk,

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

# {{CORE_PS1}}

function Invoke-Help {
    Write-Host ''
    Write-UI 'xtkeys installer and management tool' 'INFO'
    Write-Host ''
    Write-Host 'Commands:' -ForegroundColor White
    Write-Host '  xtkeys install     Install or reinstall hotkeys'     -ForegroundColor Cyan
    Write-Host '  xtkeys status      Check if hotkeys are running'     -ForegroundColor Cyan
    Write-Host '  xtkeys update      Download latest version & restart' -ForegroundColor Cyan
    Write-Host '  xtkeys restart     Restart hotkeys background process' -ForegroundColor Cyan
    Write-Host '  xtkeys doctor      Diagnose environment and runtime'  -ForegroundColor Cyan
    Write-Host '  xtkeys uninstall   Remove everything cleanly'        -ForegroundColor Cyan
    Write-Host '  xtkeys help        Show this help message'           -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'Web install (any Windows machine):' -ForegroundColor White
    Write-Host "  irm https://github.com/$REPO_OWNER/$REPO_NAME/releases/latest/download/install.ps1 | iex" -ForegroundColor DarkCyan
    Write-Host ''
}

switch ($Command) {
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
