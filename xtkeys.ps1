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

$REPO_OWNER          = 'RameshXT'
$REPO_NAME           = 'hotkeys'
$INSTALL_DIR         = Join-Path $env:LOCALAPPDATA 'Programs\xtkeys'
$AHK_FILE            = Join-Path $INSTALL_DIR 'hotkeys.ahk'
$CLI_FILE            = Join-Path $INSTALL_DIR 'xtkeys.ps1'
$CLI_BAT             = Join-Path $INSTALL_DIR 'xtkeys.cmd'
$PID_FILE            = Join-Path $INSTALL_DIR 'hotkeys.pid'
$STARTUP_LNK         = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\xtkeys.lnk'
$RELEASE_BASE        = "https://github.com/$REPO_OWNER/$REPO_NAME/releases/latest/download"
$AHK_URL             = "$RELEASE_BASE/hotkeys.ahk"
$HASH_URL            = "$RELEASE_BASE/hotkeys.sha256"
$CHECKSUMS_URL       = "$RELEASE_BASE/checksums.sha256"
$AHK_WINGET_ID       = 'AutoHotkey.AutoHotkey'
$AHK_WINGET_VER      = '2.0.32'
$AHK_MIN_VER         = [Version]'2.0.26'
$AHK_PORTABLE_URL    = 'https://github.com/AutoHotkey/AutoHotkey/releases/download/v2.0.32/AutoHotkey_2.0.32.zip'
$AHK_PORTABLE_SHA256 = '384A4C125E8D7B5B77DDBD5A593EC761D3E9E96E97A95931CF56E9A077FDA114'
$AHK_PORTABLE_DIR    = Join-Path $INSTALL_DIR 'ahk'

try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
} catch {}

function Write-UI {
    param([string]$Message, [string]$Type = 'INFO')
    switch ($Type) {
        'OK'    { Write-Host "[OK]: $Message" -ForegroundColor Green }
        'INFO'  { Write-Host "[INFO]: $Message" -ForegroundColor Cyan }
        'WARN'  { Write-Host "[WARNING]: $Message" -ForegroundColor Yellow }
        'ERROR' { Write-Host "[ERROR]: $Message" -ForegroundColor Red }
    }
}

function Invoke-Spinner {
    param(
        [Parameter(Mandatory = $true)][scriptblock]$ScriptBlock,
        [Parameter(Mandatory = $true)][string]$Message,
        [array]$ArgumentList = @()
    )
    $spinstr = @(
        [char]0x280B, [char]0x2819, [char]0x2839, [char]0x2838, [char]0x283C,
        [char]0x2834, [char]0x2826, [char]0x2827, [char]0x2807, [char]0x280F
    )
    $job = Start-Job -ScriptBlock $ScriptBlock -ArgumentList $ArgumentList
    $i = 0
    try {
        while ((Get-Job -Id $job.Id).State -eq 'Running') {
            $char = $spinstr[$i % $spinstr.Length]
            Write-Host "`r[INFO]: $Message [$char] " -ForegroundColor Cyan -NoNewline
            Start-Sleep -Milliseconds 80
            $i++
        }
        $jobInfo = Get-Job -Id $job.Id
        $childErr = $null
        if ($jobInfo.ChildJobs.Count -gt 0) {
            $child = $jobInfo.ChildJobs[0]
            if ($child.JobStateInfo.Reason) {
                $childErr = $child.JobStateInfo.Reason.Message
            } elseif ($child.Error.Count -gt 0) {
                $childErr = $child.Error[0].Exception.Message
            }
        }
        if ($jobInfo.State -eq 'Failed' -or $childErr) {
            Write-Host "`r[ERROR]: $Message            " -ForegroundColor Red
            throw $(if ($childErr) { $childErr } else { "Background task failed: $Message" })
        }
        $result = Receive-Job -Job $job -ErrorAction Stop
        Write-Host "`r[OK]: $Message             " -ForegroundColor Green
        return $result
    } finally {
        Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
    }
}

function Set-SecureTls {
    [Net.ServicePointManager]::SecurityProtocol =
        [Net.SecurityProtocolType]::Tls12 -bor
        [Net.SecurityProtocolType]::Tls13
}

function Invoke-SecureDownload ([string]$Url, [string]$OutFile) {
    if ($Url -notmatch '^https://') { throw "Security: refusing non-HTTPS URL: $Url" }
    $wc = $null
    try {
        $wc = [System.Net.WebClient]::new()
        $wc.Headers.Add('User-Agent', "xt-installer/1.0 (github.com/$REPO_OWNER/$REPO_NAME)")
        $wc.DownloadFile($Url, $OutFile)
    } catch {
        throw "Failed to download from '$Url' to '$OutFile'. Details: $($_.Exception.Message)"
    } finally {
        if ($null -ne $wc) { $wc.Dispose() }
    }
}

function Invoke-SpinnerDownload ([string]$Url, [string]$OutFile, [string]$Message) {
    if ($Url -notmatch '^https://') { throw "Security: refusing non-HTTPS URL: $Url" }
    Invoke-Spinner -Message $Message -ScriptBlock {
        param($srcUrl, $dstPath, $owner, $repo)
        $ErrorActionPreference = 'Stop'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
        $wc = $null
        try {
            $wc = [System.Net.WebClient]::new()
            $wc.Headers.Add('User-Agent', "xt-installer/1.0 (github.com/$owner/$repo)")
            $wc.DownloadFile($srcUrl, $dstPath)
        } finally {
            if ($null -ne $wc) { $wc.Dispose() }
        }
    } -ArgumentList $Url, $OutFile, $REPO_OWNER, $REPO_NAME
}

function Confirm-FileHash ([string]$File, [string]$Expected) {
    $actual = (Get-FileHash -Path $File -Algorithm SHA256).Hash.ToUpper()
    $expect = ($Expected.Trim().ToUpper() -replace '\s.*$', '')
    if ($expect -notmatch '^[0-9A-F]{64}$') {
        throw "Invalid expected SHA-256 format for '$File'."
    }
    if ($actual -ne $expect) {
        throw "SHA-256 MISMATCH for '$File' - aborting for security.`n  Expected: $expect`n  Got     : $actual"
    }
}

function Get-ReleaseChecksums {
    $tmpSums = Join-Path $env:TEMP 'xtkeys_checksums.sha256'
    try {
        $wc = $null
        try {
            $wc = [System.Net.WebClient]::new()
            $wc.Headers.Add('User-Agent', "xt-installer/1.0 (github.com/$REPO_OWNER/$REPO_NAME)")
            $wc.DownloadFile($CHECKSUMS_URL, $tmpSums)
        } catch [System.Net.WebException] {
            $resp = $_.Exception.Response
            if ($resp -and [int]$resp.StatusCode -eq 404) {
                return $null
            }
            throw
        } finally {
            if ($null -ne $wc) { $wc.Dispose() }
        }

        $map = @{}
        foreach ($line in (Get-Content -Path $tmpSums)) {
            if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$') {
                $map[$Matches[2]] = $Matches[1].ToUpper()
            }
        }
        return $map
    } finally {
        if (Test-Path $tmpSums) { Remove-Item $tmpSums -Force -ErrorAction SilentlyContinue }
    }
}

function Get-AhkVersion ([string]$ExePath) {
    try {
        $vi = (Get-Item $ExePath).VersionInfo
        $ver = $vi.ProductVersion
        if (-not $ver) { $ver = $vi.FileVersion }
        if ($ver -match '(\d+\.\d+\.\d+)') {
            return [Version]$Matches[1]
        }
        return $null
    } catch { return $null }
}

function Test-AhkVersionOk ([string]$ExePath) {
    $v = Get-AhkVersion $ExePath
    if ($null -eq $v) { return $false }
    return $v -ge $AHK_MIN_VER
}

function Get-AhkExe {
    $candidates = @(
        (Join-Path $AHK_PORTABLE_DIR 'AutoHotkey64.exe'),
        (Join-Path $AHK_PORTABLE_DIR 'AutoHotkey32.exe'),
        (Join-Path $AHK_PORTABLE_DIR 'AutoHotkey.exe'),
        'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe',
        'C:\Program Files\AutoHotkey\v2\AutoHotkey32.exe',
        'C:\Program Files\AutoHotkey\v2\AutoHotkey.exe',
        'C:\Program Files\AutoHotkey\AutoHotkey64.exe',
        'C:\Program Files\AutoHotkey\AutoHotkey.exe',
        'C:\Program Files (x86)\AutoHotkey\AutoHotkey.exe'
    )
    $f64 = Get-Command 'AutoHotkey64.exe' -ErrorAction SilentlyContinue
    if ($f64) { $candidates += $f64.Source }
    $f32 = Get-Command 'AutoHotkey.exe'   -ErrorAction SilentlyContinue
    if ($f32) { $candidates += $f32.Source }
    $best    = $null
    $bestVer = $null
    foreach ($c in ($candidates | Select-Object -Unique)) {
        if (-not (Test-Path $c)) { continue }
        $v = Get-AhkVersion $c
        if ($null -eq $v) { continue }
        if ($null -eq $bestVer -or $v -gt $bestVer) {
            $best    = $c
            $bestVer = $v
        }
    }
    return $best
}

function Install-AutoHotkey {
    $existing = Get-AhkExe
    if ($null -ne $existing) {
        if (Test-AhkVersionOk $existing) {
            $v = Get-AhkVersion $existing
            Write-UI "AutoHotkey v$v found at $existing" 'OK'
            return $existing
        } else {
            $v = Get-AhkVersion $existing
            Write-UI "AutoHotkey v$v found but is too old (need >= v$AHK_MIN_VER). Updating..." 'WARN'
        }
    }
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        try {
            Invoke-Spinner -Message "Installing AutoHotkey v$AHK_WINGET_VER via winget..." -ScriptBlock {
                param($id, $ver)
                $ErrorActionPreference = 'Stop'
                winget install --id $id --version $ver `
                    --silent --force --accept-package-agreements --accept-source-agreements 2>&1 | Out-Null
                Start-Sleep -Seconds 2
            } -ArgumentList $AHK_WINGET_ID, $AHK_WINGET_VER

            $exe = Get-AhkExe
            if ($null -ne $exe -and (Test-AhkVersionOk $exe)) {
                $v = Get-AhkVersion $exe
                Write-UI "AutoHotkey v$v installed via winget: $exe" 'OK'
                return $exe
            }
        } catch { Write-UI "winget install failed: $($_.Exception.Message)" 'WARN' }
    }
    $tmpZip = Join-Path $env:TEMP "ahk-v${AHK_WINGET_VER}.zip"
    try {
        Invoke-SpinnerDownload -Url $AHK_PORTABLE_URL -OutFile $tmpZip -Message "Downloading AutoHotkey v$AHK_WINGET_VER portable package..."
        Confirm-FileHash $tmpZip $AHK_PORTABLE_SHA256
        Write-UI 'AutoHotkey portable package SHA-256 verified' 'OK'

        Invoke-Spinner -Message 'Extracting AutoHotkey portable runtime...' -ScriptBlock {
            param($zip, $dest)
            $ErrorActionPreference = 'Stop'
            if (Test-Path $dest) {
                Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue
            }
            New-Item -ItemType Directory -Path $dest -Force | Out-Null
            Expand-Archive -Path $zip -DestinationPath $dest -Force
        } -ArgumentList $tmpZip, $AHK_PORTABLE_DIR
    } finally {
        if (Test-Path $tmpZip) {
            Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue
        }
    }

    $exe = Get-AhkExe
    if ($null -eq $exe -or -not (Test-AhkVersionOk $exe)) {
        throw 'AutoHotkey install failed. Check https://www.autohotkey.com/download/'
    }
    $v = Get-AhkVersion $exe
    Write-UI "AutoHotkey v$v ready: $exe" 'OK'
    return $exe
}

function Test-ProcessMatchesInstall ($Proc) {
    if (-not $Proc.CommandLine) { return $false }
    return ($Proc.CommandLine.IndexOf('hotkeys.ahk', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
            $Proc.CommandLine.IndexOf($INSTALL_DIR, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
}

function Get-HotkeysPid {
    if (Test-Path $PID_FILE) {
        $raw = (Get-Content $PID_FILE -Raw -ErrorAction SilentlyContinue)
        if ($raw) {
            $raw = $raw.Trim()
            if ($raw -match '^\d+$') {
                $pidVal = [int]$raw
                try {
                    $proc = Get-Process -Id $pidVal -ErrorAction Stop
                    if ($proc.ProcessName -like '*AutoHotkey*') {
                        return $pidVal
                    }
                } catch {}
            }
        }
    }
    try {
        $ahkProcs = Get-CimInstance Win32_Process -Filter "Name LIKE 'AutoHotkey%'" -ErrorAction SilentlyContinue
        foreach ($p in $ahkProcs) {
            if (Test-ProcessMatchesInstall $p) {
                return [int]$p.ProcessId
            }
        }
    } catch {}
    return $null
}

function Test-HotkeysRunning {
    $hpid = Get-HotkeysPid
    return ($null -ne $hpid)
}

function Stop-Hotkeys {
    $hpid = Get-HotkeysPid
    if ($null -ne $hpid) {
        try { Stop-Process -Id $hpid -Force -ErrorAction SilentlyContinue } catch {}
    }
    try {
        $ahkProcs = Get-CimInstance Win32_Process -Filter "Name LIKE 'AutoHotkey%'" -ErrorAction SilentlyContinue
        foreach ($p in $ahkProcs) {
            if (Test-ProcessMatchesInstall $p) {
                try { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue } catch {}
            }
        }
    } catch {}
    if (Test-Path $PID_FILE) {
        Remove-Item $PID_FILE -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Milliseconds 300
}

function Start-Hotkeys ([string]$AhkExe) {
    Start-Process -FilePath $AhkExe -ArgumentList "`"$AHK_FILE`"" -WorkingDirectory $INSTALL_DIR -WindowStyle Hidden
}

function Register-SessionFunction {
    try {
        Set-Item -Path 'Function:\global:xtkeys' -Value {
            [CmdletBinding()]
            param(
                [Parameter(ValueFromRemainingArguments = $true)]
                [string[]]$ArgumentList
            )
            $script = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Programs\xtkeys\xtkeys.ps1'
            if (Test-Path $script) {
                & $script @ArgumentList
            } else {
                Write-Error "xtkeys script not found at '$script'."
            }
        }.GetNewClosure() -Force -ErrorAction SilentlyContinue
    } catch {}
}

function Add-ToUserPath ([string]$Dir) {
    try {
        $cur = [Environment]::GetEnvironmentVariable('PATH', 'User')
        if ($null -eq $cur) { $cur = '' }
        $parts = $cur -split ';' | Where-Object { [string]::IsNullOrWhiteSpace($_) -eq $false }
        if ($parts -notcontains $Dir) {
            $newPath = (($parts + $Dir) -join ';')
            [Environment]::SetEnvironmentVariable('PATH', $newPath, 'User')
        }
        $curProc = $env:PATH
        if ($null -eq $curProc) { $curProc = '' }
        $procParts = $curProc -split ';' | Where-Object { [string]::IsNullOrWhiteSpace($_) -eq $false }
        if ($procParts -notcontains $Dir) {
            $env:PATH = (($procParts + $Dir) -join ';')
        }
        Register-SessionFunction
        Write-UI "Added $Dir to User PATH" 'OK'
    } catch {
        throw "Failed to add '$Dir' to User PATH. Details: $($_.Exception.Message)"
    }
}

function Remove-FromUserPath ([string]$Dir) {
    try {
        $cur = [Environment]::GetEnvironmentVariable('PATH', 'User')
        if ($null -ne $cur) {
            $parts = $cur -split ';' | Where-Object { [string]::IsNullOrWhiteSpace($_) -eq $false -and $_ -ne $Dir }
            [Environment]::SetEnvironmentVariable('PATH', ($parts -join ';'), 'User')
        }
        $curProc = $env:PATH
        if ($null -ne $curProc) {
            $procParts = $curProc -split ';' | Where-Object { [string]::IsNullOrWhiteSpace($_) -eq $false -and $_ -ne $Dir }
            $env:PATH = ($procParts -join ';')
        }
        Remove-Item Function:\xtkeys -ErrorAction SilentlyContinue
        Write-UI "Removed $Dir from User PATH" 'OK'
    } catch {
        throw "Failed to remove '$Dir' from User PATH. Details: $($_.Exception.Message)"
    }
}

function New-StartupShortcut ([string]$AhkExe) {
    try {
        $wsh = New-Object -ComObject WScript.Shell
        $lnk = $wsh.CreateShortcut($STARTUP_LNK)
        $lnk.TargetPath       = $AhkExe
        $lnk.Arguments        = "`"$AHK_FILE`""
        $lnk.WorkingDirectory = $INSTALL_DIR
        $lnk.Description      = 'xt Hotkeys - AutoHotkey'
        $lnk.IconLocation     = "$AhkExe,0"
        $lnk.Save()
        Write-UI "Created Startup shortcut at $STARTUP_LNK" 'OK'
    } catch {
        throw "Failed to create Startup shortcut at '$STARTUP_LNK'. Details: $($_.Exception.Message)"
    }
}

function Write-CliWrapper {
    try {
        $bat = "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0xtkeys.ps1`" %*`r`n"
        [System.IO.File]::WriteAllText($CLI_BAT, $bat, [System.Text.Encoding]::ASCII)
    } catch {
        throw "Failed to write CLI wrapper to '$CLI_BAT'. Details: $($_.Exception.Message)"
    }
}

function Set-ScriptExecutionPolicy {
    foreach ($f in @($CLI_FILE, $CLI_BAT)) {
        if (Test-Path $f) {
            try   { Unblock-File $f -ErrorAction Stop }
            catch {}
        }
    }
    $cur = Get-ExecutionPolicy -Scope CurrentUser
    if ($cur -eq 'Undefined' -or $cur -eq 'Restricted' -or $cur -eq 'AllSigned') {
        try {
            Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
            Write-UI 'Execution policy set to RemoteSigned (CurrentUser)' 'OK'
        } catch {
            Write-UI 'Could not set execution policy automatically.' 'WARN'
        }
    }
}

function Get-LatestHotkeys ([hashtable]$Checksums = $null) {
    $tmpAhk  = Join-Path $env:TEMP 'hotkeys_dl.ahk'
    $tmpHash = Join-Path $env:TEMP 'hotkeys_dl.sha256'

    try {
        Invoke-SpinnerDownload -Url $AHK_URL -OutFile $tmpAhk -Message 'Downloading latest hotkeys.ahk from GitHub...'

        if ($Checksums -and $Checksums.ContainsKey('hotkeys.ahk')) {
            Confirm-FileHash $tmpAhk $Checksums['hotkeys.ahk']
        } else {
            Invoke-SecureDownload $HASH_URL $tmpHash
            $expected = Get-Content $tmpHash -Raw
            Confirm-FileHash $tmpAhk $expected
        }
        Write-UI 'SHA-256 integrity verification passed (hotkeys.ahk)' 'OK'
        return $tmpAhk
    } catch {
        if (Test-Path $tmpAhk) { Remove-Item $tmpAhk -Force -ErrorAction SilentlyContinue }
        throw
    } finally {
        if (Test-Path $tmpHash) { Remove-Item $tmpHash -Force -ErrorAction SilentlyContinue }
    }
}

function Sync-RemoteCliScripts ([hashtable]$Checksums = $null) {
    $tmpCli  = Join-Path $env:TEMP 'xtkeys_dl.ps1'
    $tmpInst = Join-Path $env:TEMP 'install_dl.ps1'
    try {
        Invoke-Spinner -Message 'Downloading latest CLI management scripts...' -ScriptBlock {
            param($rBase, $cDst, $iDst, $owner, $repo)
            $ErrorActionPreference = 'Stop'
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
            $wc = $null
            try {
                $wc = [System.Net.WebClient]::new()
                $wc.Headers.Add('User-Agent', "xt-installer/1.0 (github.com/$owner/$repo)")
                $wc.DownloadFile("$rBase/xtkeys.ps1", $cDst)
                $wc.DownloadFile("$rBase/install.ps1", $iDst)
            } finally {
                if ($null -ne $wc) { $wc.Dispose() }
            }
        } -ArgumentList $RELEASE_BASE, $tmpCli, $tmpInst, $REPO_OWNER, $REPO_NAME

        if ($Checksums) {
            if ($Checksums.ContainsKey('xtkeys.ps1')) {
                Confirm-FileHash $tmpCli $Checksums['xtkeys.ps1']
            }
            if ($Checksums.ContainsKey('install.ps1')) {
                Confirm-FileHash $tmpInst $Checksums['install.ps1']
            }
            Write-UI 'SHA-256 integrity verification passed (CLI scripts)' 'OK'
        } else {
            Write-UI 'Release checksums.sha256 not found; skipping CLI hash check for legacy release.' 'WARN'
        }

        Copy-Item $tmpCli $CLI_FILE -Force
        Copy-Item $tmpInst (Join-Path $INSTALL_DIR 'install.ps1') -Force
    } finally {
        if (Test-Path $tmpCli) { Remove-Item $tmpCli -Force -ErrorAction SilentlyContinue }
        if (Test-Path $tmpInst) { Remove-Item $tmpInst -Force -ErrorAction SilentlyContinue }
    }
}

function Start-HotkeysWithSpinner ([string]$AhkExe, [string]$Message) {
    Invoke-Spinner -Message $Message -ScriptBlock {
        param($exe, $file, $dir)
        $ErrorActionPreference = 'Stop'
        Start-Process -FilePath $exe -ArgumentList "`"$file`"" -WorkingDirectory $dir -WindowStyle Hidden
        Start-Sleep -Milliseconds 600
    } -ArgumentList $AhkExe, $AHK_FILE, $INSTALL_DIR
}

function Invoke-Install {
    Write-Host ''
    Write-UI 'Starting hotkeys installation...' 'INFO'
    Write-Host ''
    Set-SecureTls

    if (-not (Test-Path $INSTALL_DIR)) {
        New-Item -ItemType Directory -Path $INSTALL_DIR -Force | Out-Null
        Write-UI "Created installation directory at $INSTALL_DIR" 'OK'
    }

    $ahkExe = Install-AutoHotkey

    $self = $MyInvocation.ScriptName
    $scriptDir = if ($self) { Split-Path $self -Parent } else { $null }
    $localCli = if ($scriptDir) { Join-Path $scriptDir 'xtkeys.ps1' } else { $null }
    $localInstaller = if ($scriptDir) { Join-Path $scriptDir 'install.ps1' } else { $null }
    $localAhk = if ($scriptDir) { Join-Path $scriptDir 'hotkeys.ahk' } else { $null }

    $checksums = $null
    if (-not ($localAhk -and (Test-Path $localAhk)) -or -not ($localCli -and (Test-Path $localCli)) -or -not ($localInstaller -and (Test-Path $localInstaller))) {
        $checksums = Get-ReleaseChecksums
    }

    if ($localAhk -and (Test-Path $localAhk)) {
        Invoke-Spinner -Message 'Deploying local hotkeys.ahk source...' -ScriptBlock {
            param($src, $dst)
            $ErrorActionPreference = 'Stop'
            Copy-Item $src $dst -Force
        } -ArgumentList $localAhk, $AHK_FILE
    } else {
        $tmp = Get-LatestHotkeys -Checksums $checksums
        try {
            Copy-Item $tmp $AHK_FILE -Force
            Write-UI "Saved hotkeys.ahk to $AHK_FILE" 'OK'
        } finally {
            if (Test-Path $tmp) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
        }
    }

    if ($localCli -and (Test-Path $localCli) -and $localInstaller -and (Test-Path $localInstaller)) {
        Invoke-Spinner -Message 'Configuring local xtkeys CLI tools...' -ScriptBlock {
            param($lCli, $cFile, $lInst, $iDir)
            $ErrorActionPreference = 'Stop'
            Copy-Item $lCli $cFile -Force
            Copy-Item $lInst (Join-Path $iDir 'install.ps1') -Force
        } -ArgumentList $localCli, $CLI_FILE, $localInstaller, $INSTALL_DIR
    } else {
        Sync-RemoteCliScripts -Checksums $checksums
    }

    Write-CliWrapper
    Set-ScriptExecutionPolicy
    Add-ToUserPath $INSTALL_DIR
    New-StartupShortcut $ahkExe

    Start-HotkeysWithSpinner -AhkExe $ahkExe -Message 'Starting hotkeys background process...'

    Write-Host ''
    if (Test-HotkeysRunning) {
        $hpid = Get-HotkeysPid
        Write-Host '[DONE]: Installation complete!' -ForegroundColor Green
        Write-UI "hotkeys.ahk is RUNNING (PID: $hpid)" 'OK'
        Write-UI "All hotkeys and 'xtkeys' CLI commands are now active!" 'OK'
    } else {
        Write-UI "Installation finished. Run 'xtkeys status' to verify running state." 'WARN'
    }
    Write-Host ''
}

function Invoke-Status {
    Write-Host ''
    $hpid = Get-HotkeysPid
    if ($null -ne $hpid) {
        Write-UI "hotkeys.ahk is RUNNING (PID: $hpid)" 'OK'
    } else {
        Write-UI "hotkeys.ahk is NOT running. Run 'xtkeys restart' to start it." 'WARN'
    }
    $ahkExe = Get-AhkExe
    if ($null -ne $ahkExe) {
        $v = Get-AhkVersion $ahkExe
        Write-Host "  AHK    : $ahkExe (v$v)" -ForegroundColor DarkGray
    }
    Write-Host "  Dir    : $INSTALL_DIR" -ForegroundColor DarkGray
    Write-Host "  Script : $AHK_FILE"   -ForegroundColor DarkGray
    Write-Host ''
}

function Invoke-Update {
    Write-Host ''
    Write-UI 'Starting hotkeys update...' 'INFO'
    Write-Host ''
    Set-SecureTls
    if (-not (Test-Path $INSTALL_DIR) -or -not (Test-Path $AHK_FILE)) {
        Write-UI 'xtkeys is not installed yet. Running installation...' 'WARN'
        Invoke-Install
        return
    }
    $ahkExe = Get-AhkExe
    if ($null -eq $ahkExe) {
        $ahkExe = Install-AutoHotkey
    }

    $checksums = Get-ReleaseChecksums
    $tmp = Get-LatestHotkeys -Checksums $checksums
    Stop-Hotkeys
    try {
        Copy-Item $tmp $AHK_FILE -Force
        Write-UI 'Updated hotkeys.ahk' 'OK'
    } finally {
        if (Test-Path $tmp) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
    }

    try {
        Sync-RemoteCliScripts -Checksums $checksums
        Write-UI 'Updated xtkeys CLI management files' 'OK'
    } catch {
        Write-UI "Failed to update CLI scripts: $($_.Exception.Message)" 'WARN'
    }

    Write-CliWrapper
    Set-ScriptExecutionPolicy
    Add-ToUserPath $INSTALL_DIR

    Start-HotkeysWithSpinner -AhkExe $ahkExe -Message 'Restarting hotkeys background process...'

    Write-Host ''
    if (Test-HotkeysRunning) {
        $hpid = Get-HotkeysPid
        Write-Host '[DONE]: Update complete!' -ForegroundColor Green
        Write-UI "hotkeys.ahk is running on the latest version (PID: $hpid)" 'OK'
    } else {
        Write-UI "hotkeys may not have started - run 'xtkeys status'." 'WARN'
    }
    Write-Host ''
}

function Invoke-Restart {
    Write-Host ''
    Write-UI 'Restarting hotkeys background process...' 'INFO'
    $ahkExe = Get-AhkExe
    if ($null -eq $ahkExe) {
        $ahkExe = Install-AutoHotkey
    }
    Stop-Hotkeys

    Start-HotkeysWithSpinner -AhkExe $ahkExe -Message 'Restarting hotkeys background process...'

    Write-Host ''
    if (Test-HotkeysRunning) {
        $hpid = Get-HotkeysPid
        Write-Host '[DONE]: Hotkeys restarted successfully!' -ForegroundColor Green
        Write-UI "hotkeys.ahk is RUNNING (PID: $hpid)" 'OK'
    } else {
        Write-UI "hotkeys may not have started - run 'xtkeys status'." 'WARN'
    }
    Write-Host ''
}

function Invoke-Uninstall {
    Write-Host ''
    Write-UI 'Starting hotkeys uninstallation...' 'INFO'
    Write-Host ''
    $uninstallAhk = [bool]$IncludeAhk
    if (-not $Force -and [Environment]::UserInteractive) {
        $response = Read-Host 'Are you sure you want to uninstall hotkeys and xtkeys? (y/n)'
        if ($response -notmatch '^[Yy]$') {
            Write-Host ''
            Write-UI 'Uninstallation aborted by user.' 'INFO'
            return
        }
        if (-not $uninstallAhk) {
            $ahkResp = Read-Host 'Do you want to uninstall AutoHotkey compiler as well? (y/n)'
            if ($ahkResp -match '^[Yy]$') {
                $uninstallAhk = $true
            }
        }
    }

    Invoke-Spinner -Message 'Stopping hotkey processes...' -ScriptBlock {
        param($pidFile, $instDir)
        if (Test-Path $pidFile) {
            $raw = (Get-Content $pidFile -Raw -ErrorAction SilentlyContinue)
            if ($raw -and $raw.Trim() -match '^\d+$') {
                try { Stop-Process -Id ([int]$raw.Trim()) -Force -ErrorAction SilentlyContinue } catch {}
            }
            Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
        }
        try {
            $ahkProcs = Get-CimInstance Win32_Process -Filter "Name LIKE 'AutoHotkey%'" -ErrorAction SilentlyContinue
            foreach ($p in $ahkProcs) {
                if ($p.CommandLine -and (
                    $p.CommandLine.IndexOf('hotkeys.ahk', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                    $p.CommandLine.IndexOf($instDir, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
                )) {
                    try { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue } catch {}
                }
            }
        } catch {}
    } -ArgumentList $PID_FILE, $INSTALL_DIR

    Invoke-Spinner -Message 'Removing shortcuts, PATH entries, and directories...' -ScriptBlock {
        param($sLnk, $iDir, $ahkDir)
        if (Test-Path $sLnk) {
            Remove-Item $sLnk -Force -ErrorAction SilentlyContinue
        }
        $cur = [Environment]::GetEnvironmentVariable('PATH', 'User')
        if ($null -ne $cur) {
            $parts = $cur -split ';' | Where-Object { [string]::IsNullOrWhiteSpace($_) -eq $false -and $_ -ne $iDir }
            [Environment]::SetEnvironmentVariable('PATH', ($parts -join ';'), 'User')
        }
        if (Test-Path $iDir) {
            Get-ChildItem -Path $iDir -File -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
                try { Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue } catch {}
            }
            if (Test-Path $ahkDir) {
                try { Remove-Item $ahkDir -Recurse -Force -ErrorAction SilentlyContinue } catch {}
            }
            try {
                Remove-Item $iDir -Recurse -Force -ErrorAction SilentlyContinue
            } catch {}
            if (Test-Path $iDir) {
                Start-Process -FilePath 'cmd.exe' -ArgumentList "/c timeout /t 1 /nobreak >nul & rmdir /s /q `"$iDir`"" -WindowStyle Hidden -ErrorAction SilentlyContinue
            }
        }
    } -ArgumentList $STARTUP_LNK, $INSTALL_DIR, $AHK_PORTABLE_DIR

    if ($uninstallAhk) {
        Invoke-Spinner -Message 'Uninstalling AutoHotkey compiler...' -ScriptBlock {
            param($wingetId)
            $uninstalled = $false
            if (Get-Command winget -ErrorAction SilentlyContinue) {
                try {
                    winget uninstall --id $wingetId --silent --accept-source-agreements 2>&1 | Out-Null
                    $uninstalled = $true
                } catch {}
            }
            if (-not $uninstalled) {
                $regPath = @(
                    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
                )
                $ahkReg = Get-ItemProperty $regPath -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like '*AutoHotkey*' } | Select-Object -First 1
                if ($ahkReg -and $ahkReg.UninstallString) {
                    try {
                        if ($ahkReg.UninstallString -match '^"([^"]+)"\s+(.*)$') {
                            Start-Process -FilePath $Matches[1] -ArgumentList "$($Matches[2]) /silent" -Wait -NoNewWindow -ErrorAction SilentlyContinue | Out-Null
                        } else {
                            Start-Process -FilePath $ahkReg.UninstallString -Wait -NoNewWindow -ErrorAction SilentlyContinue | Out-Null
                        }
                    } catch {}
                }
            }
        } -ArgumentList $AHK_WINGET_ID
    }

    Write-Host ''
    Write-Host '[DONE]: Uninstallation complete!' -ForegroundColor Green
    Write-UI 'hotkeys and xtkeys CLI have been fully removed.' 'OK'
    if (-not $uninstallAhk) {
        Write-UI 'AutoHotkey compiler was kept on your system.' 'INFO'
    }
    Write-Host ''
}

function Invoke-Doctor {
    Write-Host ''
    Write-Host '=== xtkeys Environment & Health Diagnostics ===' -ForegroundColor Cyan
    Write-Host ''

    $ahkExe = Get-AhkExe
    if ($ahkExe -and (Test-Path $ahkExe)) {
        $ver = Get-AhkVersion $ahkExe
        Write-UI "AutoHotkey v2: Installed ($ver) at $ahkExe" 'OK'
    } else {
        Write-UI 'AutoHotkey v2: NOT detected' 'ERROR'
    }

    if (Test-Path $AHK_FILE) {
        $hash = (Get-FileHash -Path $AHK_FILE -Algorithm SHA256).Hash.Substring(0, 12)
        Write-UI "Script Bundle: Installed at $AHK_FILE (SHA: $hash...)" 'OK'
    } else {
        Write-UI "Script Bundle: Not installed in $INSTALL_DIR" 'WARN'
    }

    $ahkPid = Get-HotkeysPid
    if ($null -ne $ahkPid -and (Test-HotkeysRunning)) {
        Write-UI "Runtime Process: Active (PID: $ahkPid)" 'OK'
    } else {
        Write-UI 'Runtime Process: Not currently running' 'WARN'
    }

    if (Test-Path $STARTUP_LNK) {
        Write-UI "Startup Shortcut: Active at $STARTUP_LNK" 'OK'
    } else {
        Write-UI 'Startup Shortcut: Not found in Windows Startup' 'WARN'
    }

    Write-Host ''
    Write-Host 'Detected Sound Devices:' -ForegroundColor Gray
    try {
        $soundDevices = Get-CimInstance Win32_SoundDevice -ErrorAction SilentlyContinue
        if ($soundDevices) {
            foreach ($dev in $soundDevices) {
                Write-Host "  - $($dev.Description) ($($dev.Status))" -ForegroundColor DarkGray
            }
        } else {
            Write-Host '  (No devices reported via WMI)' -ForegroundColor DarkGray
        }
    } catch {
        Write-Host '  (Unable to query WMI sound devices)' -ForegroundColor DarkGray
    }

    $logFile = Join-Path $INSTALL_DIR 'logs\hotkey_errors.log'
    if (Test-Path $logFile) {
        $sizeKb = [math]::Round((Get-Item $logFile).Length / 1KB, 1)
        Write-UI "Log File: $logFile ($sizeKb KB)" 'INFO'
    } else {
        Write-UI 'Log File: Clean (no error logs present)' 'OK'
    }

    Write-Host ''
}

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
