Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ROOT        = $PSScriptRoot
$DIST        = Join-Path $ROOT 'dist'
$SRC_DIR     = Join-Path $ROOT 'src'
$PS_SRC_DIR  = Join-Path $SRC_DIR 'ps'
$MAIN_AHK    = Join-Path $SRC_DIR 'main.ahk'
$AHK_DEST    = Join-Path $ROOT 'hotkeys.ahk'
$CLI_SRC     = Join-Path $ROOT 'xtkeys.ps1'
$INSTALL_SRC = Join-Path $ROOT 'install.ps1'

function Build-CliScripts {
    $corePath = Join-Path $PS_SRC_DIR 'Core.ps1'
    $installTpl = Join-Path $PS_SRC_DIR 'install.template.ps1'
    $xtkeysTpl = Join-Path $PS_SRC_DIR 'xtkeys.template.ps1'

    if (-not (Test-Path $corePath) -or -not (Test-Path $installTpl) -or -not (Test-Path $xtkeysTpl)) {
        return
    }

    Write-Host '  Assembling PowerShell CLI and installer scripts...' -ForegroundColor Cyan
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $coreContent = [System.IO.File]::ReadAllText($corePath).TrimEnd()

    $targets = @(
        @{ Template = $installTpl; Dest = $INSTALL_SRC; Name = 'install.ps1' },
        @{ Template = $xtkeysTpl;  Dest = $CLI_SRC;     Name = 'xtkeys.ps1' }
    )
    foreach ($t in $targets) {
        $tplContent = [System.IO.File]::ReadAllText($t.Template)
        if ($tplContent -notmatch '# \{\{CORE_PS1\}\}') {
            throw "Template $($t.Template) is missing '# {{CORE_PS1}}' placeholder."
        }
        $assembled = $tplContent.Replace('# {{CORE_PS1}}', $coreContent)
        $assembled = ($assembled -replace "`r?`n", "`r`n")
        [System.IO.File]::WriteAllText($t.Dest, $assembled, $utf8NoBom)
        Write-Host "  OK Generated $($t.Name)" -ForegroundColor Green
    }
}

function Build-AhkBundle {
    param(
        [string]$MainPath,
        [string]$OutputPath
    )

    Write-Host "  Bundling modular AHK sources from $MainPath..." -ForegroundColor Cyan
    $visited = New-Object 'System.Collections.Generic.HashSet[string]'
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)

    function Resolve-AhkIncludes {
        param([string]$FilePath)
        $fullPath = [System.IO.Path]::GetFullPath($FilePath)
        if ($visited.Contains($fullPath)) {
            return ''
        }
        $visited.Add($fullPath) | Out-Null
        $dir = [System.IO.Path]::GetDirectoryName($fullPath)

        $lines = [System.IO.File]::ReadAllLines($fullPath)
        $outputLines = [System.Collections.Generic.List[string]]::new()

        foreach ($line in $lines) {
            if ($line -match '^\s*#Include\s+["'']?([^"'']+)["'']?') {
                $includeRel = $matches[1].Trim()
                $includeFull = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($dir, $includeRel))
                if (Test-Path $includeFull) {
                    $inlined = Resolve-AhkIncludes -FilePath $includeFull
                    if ($inlined) {
                        $outputLines.Add($inlined)
                    }
                } else {
                    $outputLines.Add($line)
                }
            } elseif ($line -match '^\s*#Requires\s+AutoHotkey\s+v2' -and $visited.Count -gt 1) {
                continue
            } else {
                $outputLines.Add($line)
            }
        }
        return [string]::Join("`r`n", $outputLines)
    }

    $bundledContent = Resolve-AhkIncludes -FilePath $MainPath
    [System.IO.File]::WriteAllText($OutputPath, $bundledContent, $utf8NoBom)
    Write-Host "  OK Bundled standalone: $OutputPath" -ForegroundColor Green
}

Write-Host ''
Write-Host '  Bundling modular source files...' -ForegroundColor Cyan
Build-CliScripts

if (-not (Test-Path $CLI_SRC)) { throw "Missing source: $CLI_SRC" }
if (-not (Test-Path $INSTALL_SRC)) { throw "Missing source: $INSTALL_SRC" }

if (Test-Path $MAIN_AHK) {
    Build-AhkBundle -MainPath $MAIN_AHK -OutputPath $AHK_DEST
}

Write-Host ''
Write-Host '  Linting PowerShell scripts with PSScriptAnalyzer...' -ForegroundColor Cyan
if (Get-Module -ListAvailable -Name PSScriptAnalyzer) {
    $issues = @()
    foreach ($file in @($CLI_SRC, $INSTALL_SRC, $PSCommandPath)) {
        $issues += Invoke-ScriptAnalyzer -Path $file -Severity Error, Warning -ErrorAction SilentlyContinue
    }
    if ($issues) {
        $errors = $issues | Where-Object { $_.Severity -eq 'Error' }
        if ($errors) {
            Write-Host '  XX Linting failed! Errors found:' -ForegroundColor Red
            $issues | Out-String | Write-Host -ForegroundColor Yellow
            throw 'Build aborted: Linting errors found in scripts.'
        } else {
            Write-Host '  !! Linting warnings found (ignoring):' -ForegroundColor Yellow
            $issues | Out-String | Write-Host -ForegroundColor DarkGray
            Write-Host '  OK Linting passed (no errors).' -ForegroundColor Green
        }
    } else {
        Write-Host '  OK Linting passed.' -ForegroundColor Green
    }
} else {
    Write-Host '  !! PSScriptAnalyzer module not found. Skipping linting step.' -ForegroundColor Yellow
}

Write-Host ''
Write-Host '  Building release artifacts...' -ForegroundColor Cyan
Write-Host ''
if (Test-Path $DIST) {
    Remove-Item $DIST -Recurse -Force
}
New-Item -ItemType Directory -Path $DIST -Force | Out-Null
Write-Host '  -> dist/ cleaned and ready.' -ForegroundColor DarkGray

$DIST_AHK = Join-Path $DIST 'hotkeys.ahk'
Copy-Item $AHK_DEST $DIST_AHK -Force
Write-Host '  OK dist/hotkeys.ahk' -ForegroundColor Green

$ahkHash  = (Get-FileHash -Path $DIST_AHK -Algorithm SHA256).Hash.ToUpper()
$hashLine = "$ahkHash  hotkeys.ahk"
$HASH_DEST = Join-Path $DIST 'hotkeys.sha256'
[System.IO.File]::WriteAllText($HASH_DEST, $hashLine, [System.Text.Encoding]::ASCII)
Write-Host "  OK dist/hotkeys.sha256  ($ahkHash)" -ForegroundColor Green

$devTag = $env:DEV_TAG
if ($devTag) {
    Write-Host "  -> Custom Dev Tag set: $devTag. Adjusting release URLs in scripts..." -ForegroundColor Cyan
}

$utf8 = New-Object System.Text.UTF8Encoding($false)

$CLI_DEST = Join-Path $DIST 'xtkeys.ps1'
$cliContent = [System.IO.File]::ReadAllText($CLI_SRC)
if ($devTag) {
    $cliContent = $cliContent -replace 'releases/latest/download', "releases/download/$devTag"
}
[System.IO.File]::WriteAllText($CLI_DEST, $cliContent, $utf8)
Write-Host '  OK dist/xtkeys.ps1' -ForegroundColor Green

$INSTALL_DEST = Join-Path $DIST 'install.ps1'
$installContent = [System.IO.File]::ReadAllText($INSTALL_SRC)
if ($devTag) {
    $installContent = $installContent -replace 'releases/latest/download', "releases/download/$devTag"
}
[System.IO.File]::WriteAllText($INSTALL_DEST, $installContent, $utf8)
Write-Host '  OK dist/install.ps1' -ForegroundColor Green

Write-Host ''
Write-Host '  Checking for Code Signing Certificate...' -ForegroundColor Cyan
$certThumbprint = $env:SIGNING_CERT_THUMBPRINT
$cert = $null
if ($certThumbprint) {
    $cert = Get-Item "Cert:\CurrentUser\My\$certThumbprint" -ErrorAction SilentlyContinue
}
if (-not $cert) {
    $cert = Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert -ErrorAction SilentlyContinue | Select-Object -First 1
}

if ($cert) {
    Write-Host "  -> Found signing certificate: $($cert.Subject)" -ForegroundColor Cyan
    Write-Host '  Signing scripts...' -ForegroundColor Cyan
    foreach ($file in @($CLI_DEST, $INSTALL_DEST)) {
        $sig = Set-AuthenticodeSignature -FilePath $file -Certificate $cert -TimestampServer 'https://timestamp.digicert.com' -ErrorAction SilentlyContinue
        if ($sig.Status -eq 'Valid') {
            Write-Host "  OK Signed: $($file | Split-Path -Leaf)" -ForegroundColor Green
        } else {
            Write-Warning "Failed to sign $($file | Split-Path -Leaf). Status: $($sig.Status)"
        }
    }
} else {
    Write-Host '  -> No code-signing certificate found. Skipping script signing.' -ForegroundColor DarkGray
}

Write-Host ''
$ZIP_DEST = Join-Path $DIST 'hotkeys.zip'
Compress-Archive -Path $DIST_AHK, $CLI_DEST, $INSTALL_DEST -DestinationPath $ZIP_DEST -Force
Write-Host '  OK dist/hotkeys.zip' -ForegroundColor Green

$checksumLines = foreach ($artifact in @($DIST_AHK, $CLI_DEST, $INSTALL_DEST, $ZIP_DEST)) {
    $h = (Get-FileHash -Path $artifact -Algorithm SHA256).Hash.ToUpper()
    "$h  $([System.IO.Path]::GetFileName($artifact))"
}
$CHECKSUMS_DEST = Join-Path $DIST 'checksums.sha256'
[System.IO.File]::WriteAllText($CHECKSUMS_DEST, ($checksumLines -join "`n") + "`n", [System.Text.Encoding]::ASCII)
Write-Host '  OK dist/checksums.sha256' -ForegroundColor Green

Write-Host ''
Write-Host '  Release artifacts ready in dist/:' -ForegroundColor White
Get-ChildItem $DIST | ForEach-Object {
    $size = [math]::Round($_.Length / 1KB, 1)
    Write-Host "    $($_.Name.PadRight(22)) $size KB" -ForegroundColor Cyan
}
Write-Host ''
