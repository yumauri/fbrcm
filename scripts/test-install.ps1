# Run in a disposable Windows account. The installer updates the user PATH.
$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'Windows is required for the installer test.'
}

# Load Get-FileHash from this host even if the parent supplied a different PSModulePath.
Import-Module "$PSHOME/Modules/Microsoft.PowerShell.Utility/Microsoft.PowerShell.Utility.psd1" -ErrorAction Stop

$installer = Join-Path $PSScriptRoot '..\install.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$fixture = Join-Path $root 'release.zip'
$oldUserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$oldProcessPath = $env:Path
$oldInstallDir = $env:INSTALL_DIR
$expectedAsset = switch ($env:PROCESSOR_ARCHITECTURE) {
    'AMD64' { 'fbrcm_windows_x86_64.zip' }
    'ARM64' { 'fbrcm_windows_arm64.zip' }
    default { throw "Unexpected test architecture: $env:PROCESSOR_ARCHITECTURE" }
}

# Only the release API and file downloads are replaced. Use real ZIP files,
# SHA-256 verification, extraction and installation.
function Invoke-RestMethod {
    param($Uri, $Headers)
    if ($Uri -cne 'https://api.github.com/repos/yumauri/fbrcm/releases/latest') {
        throw "Unexpected API request: $Uri"
    }
    return @{ tag_name = 'v1.2.3' }
}

function Invoke-WebRequest {
    param([switch]$UseBasicParsing, $Uri, $OutFile, $Headers)
    $url = 'https://github.com/yumauri/fbrcm/releases/download/v1.2.3'
    if ($Uri -ceq "$url/$expectedAsset") {
        if ($failure -eq 'download') { throw 'Release download failed' }
        Copy-Item -LiteralPath $fixture -Destination $OutFile
    } elseif ($Uri -ceq "$url/checksums.txt") {
        $hash = (Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash
        if ($failure -eq 'corrupt') { $hash = '0' * 64 }
        $entry = if ($failure -eq 'missing') { 'another.zip' } else { $expectedAsset }
        Set-Content -LiteralPath $OutFile -Value "$hash  $entry" -Encoding ASCII
    } else {
        throw "Unexpected download: $Uri"
    }
}

function Assert-InstallFailure($failure, $message) {
    try { & $installer } catch {
        if ($_.Exception.Message -ceq $message) { return }
        throw
    }
    throw "Expected installer error: $message"
}

function Assert-Installed($version) {
    foreach ($file in @('fbrcm.exe', 'fbrcm-LICENSE.txt', 'fbrcm-THIRD_PARTY_NOTICES.txt')) {
        if ((Get-Content -LiteralPath (Join-Path $env:INSTALL_DIR $file)) -cne $version) {
            throw "Unexpected contents for $file"
        }
    }
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $expectedPath = if ([string]::IsNullOrWhiteSpace($oldUserPath)) {
        $env:INSTALL_DIR
    } else {
        $oldUserPath.TrimEnd(';') + ";$env:INSTALL_DIR"
    }
    if ($userPath -cne $expectedPath -or
        $env:Path -cne ($oldProcessPath.TrimEnd(';') + ";$env:INSTALL_DIR")) {
        throw 'Expected exactly one new entry in both user and process PATH'
    }
}

try {
    $env:INSTALL_DIR = Join-Path $root 'install with spaces'
    $files = Join-Path $root 'files'
    New-Item -ItemType Directory -Path $files -Force | Out-Null
    Set-Content "$files\THIRD_PARTY_NOTICES" 'v1'
    Compress-Archive -Path "$files\*" -DestinationPath $fixture
    Assert-InstallFailure 'download' 'Release download failed'
    Assert-InstallFailure 'missing' "Could not find a checksum for $expectedAsset."
    Assert-InstallFailure 'corrupt' "Checksum verification failed for $expectedAsset."
    Assert-InstallFailure 'no-exe' 'The release archive does not contain fbrcm.exe.'
    Set-Content "$files\fbrcm.exe" 'v1'
    Compress-Archive -Path "$files\*" -DestinationPath $fixture -Force
    Assert-InstallFailure 'no-license' 'The release archive does not contain LICENSE.'
    if ((Test-Path -LiteralPath $env:INSTALL_DIR) -or $env:Path -cne $oldProcessPath -or
        [Environment]::GetEnvironmentVariable('Path', 'User') -cne $oldUserPath) {
        throw 'Failed install modified the destination or PATH'
    }

    foreach ($version in @('v1', 'v2')) {
        foreach ($file in @('fbrcm.exe', 'LICENSE', 'THIRD_PARTY_NOTICES')) {
            Set-Content -LiteralPath (Join-Path $files $file) -Value $version
        }
        Compress-Archive -Path "$files\*" -DestinationPath $fixture -Force
        if ($version -eq 'v2') {
            Assert-InstallFailure 'corrupt' "Checksum verification failed for $expectedAsset."
            Assert-Installed 'v1'
        }
        & $installer
        Assert-Installed $version
    }
} finally {
    $env:INSTALL_DIR = $oldInstallDir
    $env:Path = $oldProcessPath
    [Environment]::SetEnvironmentVariable('Path', $oldUserPath, 'User')
    if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
