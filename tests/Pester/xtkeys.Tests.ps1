Describe "Repository Structure and Integrity" {
    BeforeAll {
        $RepoRoot = Resolve-Path "$PSScriptRoot\..\.."
        $XtkeysScript = "$RepoRoot\xtkeys.ps1"
        $InstallScript = "$RepoRoot\install.ps1"
        $BuildScript = "$RepoRoot\build.ps1"
        $CorePsScript = "$RepoRoot\src\ps\Core.ps1"
        $DefaultConfig = "$RepoRoot\config\default.config.json"
    }

    It "Should contain default configuration schema" {
        if (-not (Test-Path $DefaultConfig)) { throw "Default config not found at $DefaultConfig" }
    }

    It "Should have a valid JSON config file" {
        $json = Get-Content -Raw $DefaultConfig | ConvertFrom-Json
        if ($null -eq $json.general -or $json.general.doublePressDelayMs -ne 400) { throw "Invalid default config JSON" }
    }

    It "Should contain modular src architecture" {
        $required = @(
            "$RepoRoot\src\main.ahk",
            "$RepoRoot\src\core\Config.ahk",
            "$RepoRoot\src\core\Logger.ahk",
            "$RepoRoot\src\core\ErrorHandler.ahk",
            "$RepoRoot\src\core\ToolTip.ahk",
            "$RepoRoot\src\core\Watchdog.ahk",
            "$RepoRoot\src\interop\Win32.ahk",
            "$RepoRoot\src\interop\Explorer.ahk",
            "$RepoRoot\src\interop\AudioEndpoint.ahk",
            "$RepoRoot\src\managers\AppResolver.ahk",
            "$RepoRoot\src\managers\AudioWatcher.ahk",
            "$RepoRoot\src\managers\GestureManager.ahk",
            "$RepoRoot\src\managers\WindowManager.ahk",
            "$RepoRoot\src\actions\AppActions.ahk",
            "$RepoRoot\src\actions\AudioActions.ahk",
            "$RepoRoot\src\actions\UtilityActions.ahk",
            "$RepoRoot\src\bindings\Hotkeys.ahk",
            "$RepoRoot\src\ps\Core.ps1",
            "$RepoRoot\src\ps\install.template.ps1",
            "$RepoRoot\src\ps\xtkeys.template.ps1"
        )
        foreach ($file in $required) {
            if (-not (Test-Path $file)) { throw "Missing required module: $file" }
        }
    }

    It "Should have valid PowerShell syntax in CLI and build scripts" {
        foreach ($scriptPath in @($XtkeysScript, $InstallScript, $BuildScript, $CorePsScript)) {
            $errors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$errors)
            if ($errors.Count -gt 0) { throw "Syntax error in ${scriptPath}: $($errors | Out-String)" }
        }
    }

    It "Should use Programs\xtkeys consistently in CLI scripts" {
        foreach ($scriptPath in @($XtkeysScript, $InstallScript)) {
            $raw = Get-Content -Raw $scriptPath
            if ($raw -match "'xtkeys\\xtkeys\.ps1'") {
                throw "Stale non-Programs path found in $scriptPath"
            }
            if ($raw -notmatch "Programs\\xtkeys\\xtkeys\.ps1") {
                throw "Expected Programs\xtkeys\xtkeys.ps1 path missing in $scriptPath"
            }
        }
    }

    It "Should pass AutoHotkey v2 syntax validation" {
        $valScript = "$RepoRoot\tests\Ahk\validate_syntax.ps1"
        if (Test-Path $valScript) {
            $null = & $valScript
            if ($LASTEXITCODE -ne 0) { throw "AHK syntax validation failed with exit code $LASTEXITCODE" }
        }
    }
}
