# Packs the test probe with SubZeroDev.Automation's New-ReleasePackage.ps1, the script that applications using
# this library release with, so the packaged update tests exercise the same packaging and publisher signatures.
# The release settings are written for each call: every test can use its own AppId and pin its own key.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$AppId,
    [Parameter(Mandatory)][string]$Version,
    # A new folder; the release goes to assets\ under it.
    [Parameter(Mandatory)][string]$OutputDirectory,
    # The publisher public key (PEM). With UPDATER_PACKAGE_SIGNING_KEY set, the release must be signed by its pair.
    [string]$PublicKey,
    [string]$NuGetConfig,
    [string]$ReleaseNotes = 'README.md',
    # A SubZeroDev.Automation checkout. Defaults to automation\ in this repository, fetched at the pinned commit
    # when it is absent.
    [string]$AutomationPath
)
$ErrorActionPreference = 'Stop'
# The release scripts this repository is tested with. Move the pin when SubZeroDev.Automation changes them.
$automationCommit = '15db8b072ab50c856b6e88cf3d2deac27d3f6a04'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))

if (-not $AutomationPath) {
    $AutomationPath = Join-Path $root 'automation'
    if (-not (Test-Path -LiteralPath $AutomationPath)) {
        # CI runs this from the shared .NET workflow, which checks out only this repository.
        git init --quiet $AutomationPath
        if ($LASTEXITCODE) { throw 'Could not create the automation checkout.' }
        git -C $AutomationPath fetch --quiet --depth 1 https://github.com/The-Running-Dev/SubZeroDev.Automation.git $automationCommit
        if ($LASTEXITCODE) { throw "Could not fetch SubZeroDev.Automation at $automationCommit." }
        git -C $AutomationPath checkout --quiet --detach FETCH_HEAD
        if ($LASTEXITCODE) { throw 'Could not check out SubZeroDev.Automation.' }
    }
    $head = git -C $AutomationPath rev-parse HEAD
    if ($LASTEXITCODE -or $head -ne $automationCommit) {
        throw "$AutomationPath is not SubZeroDev.Automation at $automationCommit. Delete it to fetch the pinned commit, or pass -AutomationPath."
    }
}
$script = Join-Path $AutomationPath 'New-ReleasePackage.ps1'
if (-not (Test-Path -LiteralPath $script -PathType Leaf)) {
    throw "SubZeroDev.Automation's New-ReleasePackage.ps1 was not found under $AutomationPath. Clone it there or pass -AutomationPath."
}

# New-ReleasePackage.ps1 reads paths relative to the folder above the settings file's own: keep both files
# directly under artifacts\ so that folder is this repository.
$artifacts = Join-Path $root 'artifacts'
New-Item -ItemType Directory -Path $artifacts -Force | Out-Null
$name = "probe-release-$AppId-$Version"
$settings = [ordered]@{
    SchemaVersion     = 1
    AppId             = $AppId
    MainExe           = 'UpdaterProbe.exe'
    ReleaseRepository = 'The-Running-Dev/SubZeroDev.UpdaterProbe.Releases'
    Publish           = @(@{ Project = 'tests/UpdaterProbe/UpdaterProbe.csproj' })
}
if ($PublicKey) {
    [IO.File]::WriteAllText((Join-Path $artifacts "$name.pem"), $PublicKey)
    $settings.PublicKey = "artifacts/$name.pem"
}
$configPath = Join-Path $artifacts "$name.json"
[IO.File]::WriteAllText($configPath, ($settings | ConvertTo-Json -Depth 4))

$arguments = @{ Version = $Version; ReleaseNotes = $ReleaseNotes; OutputDirectory = $OutputDirectory; ConfigPath = $configPath }
if ($NuGetConfig) { $arguments.NuGetConfig = $NuGetConfig }
& $script @arguments
