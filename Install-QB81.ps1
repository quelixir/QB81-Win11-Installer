<#
.SYNOPSIS
    Installs QuickBooks 8.1 (Australia, Reckon/Intuit, c. 2001) on 64-bit Windows 10/11.

.DESCRIPTION
    QuickBooks 8.1 itself is a 32-bit program and runs on 64-bit Windows, but its
    installer (QB8Disks\disk1\SETUP.EXE, InstallShield 5.1) is a 16-bit program,
    which 64-bit Windows cannot run. This script works around that:

      1. Copies the QuickBooks disc (ISO file, CD drive or folder) to C:\QB81
      2. Gathers the 17 installer "disks" into one folder so Setup never asks
         for "Disk 2 ... Disk 17", and checks them against known-good checksums
      3. Installs the Microsoft Visual C++ x86 runtime if it is missing
      4. Downloads the latest winevdm/otvdm release (open source 16-bit Windows
         emulator, https://github.com/otya128/winevdm) to C:\otvdm and registers it
      5. Starts the QuickBooks Setup under otvdm

    The script asks for administrator rights itself. Run it again at any time;
    steps that are already done are skipped.

.PARAMETER Source
    The QuickBooks disc: an .iso file, a drive letter (e.g. D:) or a folder.
    If omitted, the script uses the only .iso file next to it, or asks you to pick one.

.PARAMETER Destination
    Where to copy the disc contents. Default: C:\QB81

.PARAMETER OtvdmDir
    Where to install winevdm/otvdm. It must stay there afterwards. Default: C:\otvdm

.PARAMETER SkipOtvdmRegistration
    Do not register otvdm with Windows. By default it is registered, so that any
    16-bit program (including helpers the QuickBooks installer starts) runs through it.

.EXAMPLE
    .\Install-QB81.ps1
.EXAMPLE
    .\Install-QB81.ps1 -Source "D:\Downloads\QuickBooks81.iso"
.EXAMPLE
    .\Install-QB81.ps1 -Source E:
#>
[CmdletBinding()]
param(
    [string]$Source,
    [string]$Destination = 'C:\QB81',
    [string]$OtvdmDir = 'C:\otvdm',
    [switch]$SkipOtvdmRegistration
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # makes downloads far faster in Windows PowerShell 5.1

# --------------------------------------------------------------------------------------
# Known-good SHA256 checksums of the QuickBooks 8.1 installer files (QB8Disks\diskN).
# A mismatch usually means a bad copy/rip of the disc. It is reported but not fatal.
# --------------------------------------------------------------------------------------
$KnownHashes = [ordered]@{
    'SETUP.EXE'    = '26ADEA53490125FD31E300DA97EF48B9DDC583753789051746B9A31406B418CF'
    'Setup.Ins'    = '5D8AD58BDB93D3D547C137FDA55432E1ADB7CC0B60172993844F1DFA499FFA09'
    '_INST32I.EX_' = '065443568C396564EC51C72F54F81990C49E4B0CECE780ACBFC6A7494B65A3E0'
    '_sys1.cab'    = '62ADE3AB27AE306BA22C61481E7BB6EC2C64615478CF892C96E5FAB45ED4942E'
    '_user1.cab'   = 'F567739F9C43A8AFEE60628EA1AEECA3FB5551C5308ED9DE63DFBE666BB8D54B'
    'layout.bin'   = '1E5ACD888BE4D0EC7E7E2064088CFA04A918F9FB5BBE43F1CA93415ADF3FB842'
    'data1.cab'    = '7FFE9A991EDAECD60BAD96811D9EBD67B537B29723255884925824AF02018A2E'
    'data2.cab'    = 'D1F76C23F9AF2AFE26667939DCAF393D443940A522BED7DBF95F43D5757AA8FB'
    'data3.cab'    = '5E1A1E2A7F66FDBD5E08C9590F8ABB4B0D2B2210A72395A12617CE378EBE986E'
    'data4.cab'    = '770E5B0D3899154074D5C573C3946A7AC9F0A2BDF372382DF369B6595C96866F'
    'data5.cab'    = 'F61997268954CA8B18B79A7F824871B9A7B64B947E3D41803B2CF3B32DAE9007'
    'data6.cab'    = 'C7A9645AC8253DE57F544B09C2A62A58A9ADD42DB52CDE340AAC3F4D2106A3F2'
    'data7.cab'    = 'FCEF15CDF35A69EF2117E109CA334F2C7F15016CD2AAAEB316E7365B97A178C3'
    'data8.cab'    = '5D7F0F2238AF4483BF1D2CC936933C876487B78340D41526930B0FF1A71DEAB5'
    'data9.cab'    = 'B7B56BC7ADB1D05A8625C0A36147D3F640252207546B34237BD05B8902FE663A'
    'data10.cab'   = '370FE73931F161CE8994511C4CDDEA2AA487C38286B2B92020172D80BD4CC23E'
    'data11.cab'   = '2AC7AAF94E5F6346CE76B4AED30841AC5444DAE6FDDD07AD4BBB5B665D53570F'
    'data12.cab'   = 'ABAA26F1E40A0FA3696A1C42B326CDDD68FB866850F2BFE51B4A3EB8581366D4'
    'data13.cab'   = 'DAEBC7808E41DD3F9F1492F528AAD9AD2507E37975A7F65BB7258FF7B02E8921'
    'data14.cab'   = '751C6A6363C10AA41E79CC607C883EF4DC23E01E4C435870DD8A8A3EC6F7C945'
    'data15.cab'   = '17765DF9F31824A0506467FD84A29D7E0BAA4A154D73E5B904F60D9BC77BA885'
    'data16.cab'   = 'B2F42E18BD0A8C6F5E41513AFA4B422D5C7CAD8D1260AC698A9E6F524BB56C7B'
    'data17.cab'   = 'F10B75A3DCF7A9DEE43E8C68244EAA1A9C453573A37244E617C34463ADDEC7FD'
}

# Used only if the GitHub API cannot be reached (e.g. rate limited).
$OtvdmFallbackUrl = 'https://github.com/otya128/winevdm/releases/download/v0.9.0/otvdm-v0.9.0.zip'
$VcRedistUrl      = 'https://aka.ms/vs/17/release/vc_redist.x86.exe'
$NtVdm64Key       = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\NtVdm64\0OTVDM'

# --------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------
function Write-Step([string]$Text) { Write-Host ''; Write-Host "==> $Text" -ForegroundColor Cyan }
function Write-Ok([string]$Text)   { Write-Host "    $Text" -ForegroundColor Green }
function Write-Info([string]$Text) { Write-Host "    $Text" }
function Write-Warn2([string]$Text){ Write-Host "    WARNING: $Text" -ForegroundColor Yellow }

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Download([string]$Url, [string]$OutFile) {
    Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -Headers @{ 'User-Agent' = 'QB81-Win11-Installer' }
    Unblock-File -LiteralPath $OutFile
}

function Resolve-SourcePath([string]$Given) {
    if (-not $Given) {
        $isos = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.iso' -File -ErrorAction SilentlyContinue)
        if ($isos.Count -eq 1) {
            Write-Info "Found disc image next to the script: $($isos[0].Name)"
            return $isos[0].FullName
        }
        Write-Info 'Please choose the QuickBooks 8.1 disc image (.iso) in the window that opens...'
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title  = 'Choose the QuickBooks 8.1 disc image (.iso)'
        $dlg.Filter = 'Disc image (*.iso)|*.iso|All files (*.*)|*.*'
        $dlg.InitialDirectory = $PSScriptRoot
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { return $dlg.FileName }
        $Given = Read-Host 'No file chosen. Type the path to the .iso file, CD drive (e.g. D:) or folder'
        if (-not $Given) { throw 'No QuickBooks disc was given.' }
    }
    $Given = $Given.Trim().Trim('"')
    if ($Given -match '^[A-Za-z]:\\?$') { return ($Given.Substring(0, 1) + ':\') }
    if (-not (Test-Path -LiteralPath $Given)) {
        throw "Cannot find '$Given'. If it is on a mapped network drive, copy it to this PC first (administrator windows cannot see mapped drives)."
    }
    return (Resolve-Path -LiteralPath $Given).ProviderPath
}

# Returns the folder that contains QB8Disks\disk1\SETUP.EXE (the disc root), or $null.
function Find-DiscRoot([string]$Path) {
    if (Test-Path -LiteralPath (Join-Path $Path 'QB8Disks\disk1\SETUP.EXE')) { return $Path }
    foreach ($d in @(Get-ChildItem -LiteralPath $Path -Directory -ErrorAction SilentlyContinue)) {
        if (Test-Path -LiteralPath (Join-Path $d.FullName 'QB8Disks\disk1\SETUP.EXE')) { return $d.FullName }
    }
    return $null
}

# --------------------------------------------------------------------------------------
# Re-launch as administrator if needed
# --------------------------------------------------------------------------------------
if (-not (Test-IsAdmin)) {
    Write-Host 'Asking for administrator rights (click Yes on the prompt)...'
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    foreach ($kv in $PSBoundParameters.GetEnumerator()) {
        if ($kv.Value -is [System.Management.Automation.SwitchParameter]) {
            if ($kv.Value.IsPresent) { $argList += "-$($kv.Key)" }
        } else {
            $argList += "-$($kv.Key)"
            $argList += "`"$(([string]$kv.Value).TrimEnd('\'))`""
        }
    }
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList
    } catch {
        Write-Host 'Administrator rights are required. Setup was cancelled.' -ForegroundColor Red
        Read-Host 'Press Enter to close'
    }
    exit
}

# --------------------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------------------
$mountedIso = $null
$transcriptStarted = $false
$exitCode = 0

try {
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    try { Start-Transcript -Path (Join-Path $Destination 'install-log.txt') -Append | Out-Null; $transcriptStarted = $true } catch { }

    Write-Host 'QuickBooks 8.1 installer helper for Windows 10/11' -ForegroundColor White

    # ---- System checks ---------------------------------------------------------------
    Write-Step 'Checking this PC'
    $osVer = [Environment]::OSVersion.Version
    $is64  = [Environment]::Is64BitOperatingSystem
    $arch  = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $arch = $env:PROCESSOR_ARCHITEW6432 }
    Write-Info "Windows $osVer, $arch"
    if ($osVer.Major -lt 10) { Write-Warn2 'otvdm needs Windows 10 or 11. Continuing anyway.' }
    if ($arch -eq 'ARM64')   { Write-Warn2 'This is an ARM PC. otvdm is untested on ARM Windows and may not work.' }
    $needOtvdm = $is64
    if ($needOtvdm -and $OtvdmDir -match '\s') { throw "The otvdm folder must not contain spaces: '$OtvdmDir'" }
    if (-not $is64) { Write-Ok '32-bit Windows can run the 16-bit installer itself; otvdm is not needed.' }

    # ---- Copy the disc ---------------------------------------------------------------
    Write-Step 'Locating the QuickBooks disc'
    $srcPath = Resolve-SourcePath $Source
    $discRoot = $null

    if ((Test-Path -LiteralPath $srcPath -PathType Leaf) -and ($srcPath -match '\.iso$')) {
        $img = Get-DiskImage -ImagePath $srcPath
        if (-not $img.Attached) {
            Write-Info "Mounting $srcPath"
            $img = Mount-DiskImage -ImagePath $srcPath -PassThru
            $mountedIso = $srcPath
        }
        $letter = $null
        for ($i = 0; $i -lt 20 -and -not $letter; $i++) {
            $letter = (Get-DiskImage -ImagePath $srcPath | Get-Volume).DriveLetter
            if (-not $letter) { Start-Sleep -Milliseconds 500 }
        }
        if (-not $letter) { throw 'The disc image was mounted but Windows did not give it a drive letter.' }
        $discRoot = Find-DiscRoot "$($letter):\"
    } elseif (Test-Path -LiteralPath $srcPath -PathType Container) {
        $discRoot = Find-DiscRoot $srcPath
    } else {
        throw "'$srcPath' is not an .iso file, drive or folder."
    }
    if (-not $discRoot) { throw "Could not find QB8Disks\disk1\SETUP.EXE on '$srcPath'. Is this the QuickBooks 8.1 disc?" }
    Write-Ok "QuickBooks disc found at $discRoot"

    $destFull = [IO.Path]::GetFullPath($Destination).TrimEnd('\')
    if ($discRoot.TrimEnd('\') -ieq $destFull) {
        Write-Ok "The disc is already in $destFull; not copying."
    } else {
        Write-Step "Copying the disc to $destFull (about 500 MB)"
        $robo = @($discRoot.TrimEnd('\'), $destFull, '/E', '/COPY:DT', '/DCOPY:T', '/R:2', '/W:2', '/NFL', '/NDL', '/NP', '/NJH', '/NJS')
        if ($robo[0] -match '^[A-Za-z]:$') { $robo[0] += '\.' }   # "D:" alone would mean D:'s current folder
        & robocopy.exe @robo | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Copying failed (robocopy error $LASTEXITCODE). Check free space on $destFull and that the disc reads correctly." }
        Write-Ok 'Copied.'
    }
    Get-ChildItem -LiteralPath $destFull -Recurse -File | ForEach-Object {
        if ($_.IsReadOnly) { $_.IsReadOnly = $false }
        Unblock-File -LiteralPath $_.FullName -ErrorAction SilentlyContinue
    }

    # ---- Gather the 17 disks into disk1 and verify ----------------------------------
    Write-Step 'Preparing the installer disks'
    $disksDir = Join-Path $destFull 'QB8Disks'
    $disk1    = Join-Path $disksDir 'disk1'
    Get-ChildItem -LiteralPath $disksDir -Directory | Where-Object { $_.Name -ne 'disk1' } | ForEach-Object {
        Get-ChildItem -LiteralPath $_.FullName -Filter '*.cab' -File | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $disk1 -Force
        }
    }
    $missing = @(); $bad = @()
    foreach ($name in $KnownHashes.Keys) {
        $f = Join-Path $disk1 $name
        if (-not (Test-Path -LiteralPath $f)) { $missing += $name; continue }
        if ((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne $KnownHashes[$name]) { $bad += $name }
    }
    if ($missing.Count) { throw "Installer files are missing from the disc: $($missing -join ', ')" }
    if ($bad.Count) {
        Write-Warn2 "These files differ from the known-good disc: $($bad -join ', ')"
        Write-Warn2 'The disc image may be damaged or a different edition. Setup will be tried anyway.'
    } else {
        Write-Ok "All $($KnownHashes.Count) installer files present and verified."
    }
    $setupExe = Join-Path $disk1 'SETUP.EXE'

    if ($needOtvdm) {
        # ---- Visual C++ runtime (otvdm needs vcruntime140.dll, 32-bit) --------------
        Write-Step 'Checking the Microsoft Visual C++ runtime (x86)'
        $vcDll = Join-Path $env:WINDIR 'SysWOW64\vcruntime140.dll'
        if (Test-Path -LiteralPath $vcDll) {
            Write-Ok 'Already installed.'
        } else {
            Write-Info 'Not found; downloading it from Microsoft...'
            $vcExe = Join-Path $env:TEMP 'vc_redist.x86.exe'
            Invoke-Download $VcRedistUrl $vcExe
            $p = Start-Process -FilePath $vcExe -ArgumentList '/install', '/quiet', '/norestart' -Wait -PassThru
            if (@(0, 1638, 3010) -notcontains $p.ExitCode) { throw "Visual C++ runtime install failed (code $($p.ExitCode))." }
            Write-Ok 'Installed.'
        }

        # ---- otvdm ------------------------------------------------------------------
        Write-Step "Installing winevdm/otvdm to $OtvdmDir"
        $otvdmExe = Join-Path $OtvdmDir 'otvdm.exe'
        if (Test-Path -LiteralPath $otvdmExe) {
            Write-Ok 'Already installed.'
        } else {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $url = $null; $tag = $null
            try {
                $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/otya128/winevdm/releases/latest' -UseBasicParsing -Headers @{ 'User-Agent' = 'QB81-Win11-Installer' }
                $asset = @($rel.assets | Where-Object { $_.name -match '^otvdm-v[0-9.]+[a-z]?\.zip$' }) | Select-Object -First 1
                if ($asset) { $url = $asset.browser_download_url; $tag = $rel.tag_name }
            } catch {
                Write-Warn2 "Could not ask GitHub for the latest release ($($_.Exception.Message))."
            }
            if (-not $url) { $url = $OtvdmFallbackUrl; $tag = 'v0.9.0 (fallback)' }
            Write-Info "Downloading otvdm $tag"
            Write-Info $url
            $tmp = Join-Path $env:TEMP ('otvdm-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $tmp -Force | Out-Null
            $zip = Join-Path $tmp 'otvdm.zip'
            Invoke-Download $url $zip
            Write-Info "SHA256: $((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash)"
            Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'x') -Force
            $inner = Get-ChildItem -LiteralPath (Join-Path $tmp 'x') -Recurse -Filter 'otvdm.exe' -File | Select-Object -First 1
            if (-not $inner) {
                throw 'otvdm.exe was not in the download. Windows Security sometimes wrongly quarantines it: check Windows Security > Protection history, allow it, then run this again.'
            }
            New-Item -ItemType Directory -Path $OtvdmDir -Force | Out-Null
            Copy-Item -Path (Join-Path $inner.DirectoryName '*') -Destination $OtvdmDir -Recurse -Force
            Get-ChildItem -LiteralPath $OtvdmDir -Recurse -File | Unblock-File
            Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath $otvdmExe)) {
                throw 'otvdm.exe disappeared after copying. Windows Security may have quarantined it: check Protection history, allow it, then run this again.'
            }
            Write-Ok 'Installed.'
        }

        if (-not $SkipOtvdmRegistration) {
            Write-Step 'Registering otvdm so Windows runs 16-bit programs through it'
            $inf = Join-Path $OtvdmDir 'install.inf'
            if (Test-Path -LiteralPath $inf) {
                $p = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') `
                        -ArgumentList "setupapi.dll,InstallHinfSection DefaultInstall 128 $inf" -Wait -PassThru
                if (Test-Path -LiteralPath $NtVdm64Key) { Write-Ok 'Registered.' }
                else { Write-Warn2 'Registration did not take effect. Setup will still be started through otvdm directly.' }
            } else {
                Write-Warn2 'install.inf not found in the otvdm download; skipping registration.'
            }
        }
    }

    # ---- Run Setup -------------------------------------------------------------------
    Write-Step 'Starting QuickBooks 8.1 Setup'
    if ($needOtvdm) {
        Start-Process -FilePath (Join-Path $OtvdmDir 'otvdm.exe') -ArgumentList "`"$setupExe`"" -WorkingDirectory $disk1
    } else {
        Start-Process -FilePath $setupExe -WorkingDirectory $disk1
    }
    Write-Ok 'Setup has been started. It can take up to a minute for its window to appear.'

    Write-Host ''
    Write-Host 'In the QuickBooks Setup window:' -ForegroundColor White
    Write-Host '  * Enter your QuickBooks Licence Key when asked.'
    Write-Host '  * Install to C:\QuickBooks (NOT under C:\Program Files).'
    Write-Host '  * Skip any offers to install Internet Explorer or online banking extras.'
    Write-Host "  * If Setup asks for 'Disk 2' (or later), browse to $disksDir\diskN (N = the disk number)."
    Write-Host ''
    Write-Host 'Afterwards:' -ForegroundColor White
    Write-Host '  * BACK UP your company files (.QBW/.QBB) before opening them for the first time.'
    Write-Host '  * If QuickBooks will not start: right-click its shortcut > Properties > Compatibility,'
    Write-Host '    tick "Run this program in compatibility mode for: Windows XP (Service Pack 3)".'
    Write-Host '  * If dates show month-first, set Windows short date format to dd/MM/yyyy'
    Write-Host '    (Settings > Time & language > Language & region > Regional format).'
    Write-Host ''
    Write-Host "A log of this run is saved in $destFull\install-log.txt"
}
catch {
    $exitCode = 1
    Write-Host ''
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "A log of this run is saved in $Destination\install-log.txt"
}
finally {
    if ($mountedIso) {
        try { Dismount-DiskImage -ImagePath $mountedIso | Out-Null } catch { }
    }
    if ($transcriptStarted) { try { Stop-Transcript | Out-Null } catch { } }
    Write-Host ''
    Read-Host 'Press Enter to close this window'
}
exit $exitCode
