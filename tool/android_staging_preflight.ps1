<#
.SYNOPSIS
    Offline, fail-closed validation for an approved Android staging build.

.DESCRIPTION
    This script validates explicit build inputs only. It does not start Flutter,
    Gradle, Android, backend, or network processes and does not change files.

    Once the team supplies the approved staging origin, pass it separately from
    the build origin, for example:

    $env:WAYHUNTER_APPROVED_STAGING_ORIGIN = '<team-approved-HTTPS-origin>'
    $env:WAYHUNTER_API_BASE_URL = '<same-team-approved-HTTPS-origin>'
    .\tool\android_staging_preflight.ps1 `
      -AndroidFlavor staging `
      -WayhunterEnvironment staging `
      -BuildOrigin $env:WAYHUNTER_API_BASE_URL `
      -ApprovedStagingOrigin $env:WAYHUNTER_APPROVED_STAGING_ORIGIN

    Replace placeholders only with values provided through the authorized team
    configuration. Values are never echoed by this script.
#>
[CmdletBinding()]
param(
    [string] $AndroidFlavor,

    [string] $WayhunterEnvironment,

    [AllowEmptyString()]
    [string] $BuildOrigin,

    [AllowEmptyString()]
    [string] $ApprovedStagingOrigin,

    [string[]] $EnabledApprovalDependentFlags = @(),

    [string] $GradleFilePath
)

$script:DefaultGradleFilePath = Join-Path $PSScriptRoot '..\android\app\build.gradle.kts'

$script:DeniedStagingFlags = @(
    'WAYHUNTER_ENABLE_TRIP_SESSION_DISCOVERY',
    'WAYHUNTER_ENABLE_LIVE_AI_TRIP_GENERATION',
    'WAYHUNTER_ENABLE_HOME_DASHBOARD_READS',
    'WAYHUNTER_ENABLE_LIVE_HUNTER_DRAFT_MUTATIONS',
    'WAYHUNTER_ENABLE_LIVE_GAME_DRAFT_MUTATIONS',
    'WAYHUNTER_ENABLE_LIVE_GAME_ATTEMPT_WRITES',
    'WAYHUNTER_ENABLE_LIVE_VOUCHER_REDEMPTION'
)

function ConvertTo-ValidatedOrigin {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string] $Value,

        [Parameter(Mandatory = $true)]
        [string] $InputName
    )

    if ([string]::IsNullOrWhiteSpace($Value) -or $Value -cne $Value.Trim()) {
        throw "$InputName is required and must be a valid HTTPS origin."
    }
    if ($Value.Contains('?')) { throw "$InputName cannot contain a query." }
    if ($Value.Contains('#')) { throw "$InputName cannot contain a fragment." }
    if ($Value -match '[\x00-\x20\x7f]' -or
        $Value -notmatch '(?i)^https://[^/?#]+/?$') {
        throw "$InputName must be a valid HTTPS origin."
    }

    $uri = $null
    if (-not [Uri]::TryCreate($Value, [UriKind]::Absolute, [ref] $uri)) {
        throw "$InputName must be a valid HTTPS origin."
    }
    $authority = $uri.Authority
    if ($uri.Scheme -cne 'https' -or
        [string]::IsNullOrWhiteSpace($uri.Host) -or
        $authority.Contains('@') -or
        $Value.Contains('?') -or
        $Value.Contains('#') -or
        -not [string]::IsNullOrEmpty($uri.UserInfo) -or
        $uri.Query.Length -gt 0 -or
        $uri.Fragment.Length -gt 0 -or
        ($uri.AbsolutePath -ne '/' -and $uri.AbsolutePath.Length -gt 0)) {
        throw "$InputName must be an HTTPS origin without credentials, path, query, or fragment."
    }

    # Strip terminal DNS dots for the loopback checks only.
    $hostName = $uri.IdnHost.TrimEnd('.').ToLowerInvariant()
    if ($hostName -eq 'localhost' -or $hostName.EndsWith('.localhost')) {
        throw "$InputName cannot use a loopback or localhost host."
    }

    $ipAddress = $null
    $ipLiteral = $hostName.Trim('[', ']')
    if ([System.Net.IPAddress]::TryParse($ipLiteral, [ref] $ipAddress) -and
        ([System.Net.IPAddress]::IsLoopback($ipAddress) -or
         ($ipAddress.IsIPv4MappedToIPv6 -and
          [System.Net.IPAddress]::IsLoopback($ipAddress.MapToIPv4())))) {
        throw "$InputName cannot use a loopback or localhost host."
    }

    # Uri canonicalization mirrors Dart Uri equality for scheme/host casing,
    # IDN host normalization, and default HTTPS port normalization.
    return $uri.GetLeftPart([UriPartial]::Authority).TrimEnd('/').ToLowerInvariant()
}

function Test-WayhunterStagingPreflight {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string] $AndroidFlavor,
        [Parameter(Mandatory = $true)][string] $WayhunterEnvironment,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string] $BuildOrigin,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string] $ApprovedStagingOrigin,
        [string[]] $EnabledApprovalDependentFlags = @(),
        [string] $GradleFilePath
    )

    if ([string]::IsNullOrWhiteSpace($GradleFilePath)) {
        $GradleFilePath = $script:DefaultGradleFilePath
    }
    if ([string]::IsNullOrWhiteSpace($AndroidFlavor)) {
        throw 'Android flavor must be explicitly set to staging.'
    }
    if ($AndroidFlavor -cne 'staging') {
        throw 'Android flavor must be explicitly set to staging.'
    }
    if ([string]::IsNullOrWhiteSpace($WayhunterEnvironment)) {
        throw 'WAYHUNTER_ENV must be explicitly set to staging.'
    }
    if ($WayhunterEnvironment -cne 'staging') {
        throw 'WAYHUNTER_ENV must be explicitly set to staging.'
    }

    $approved = ConvertTo-ValidatedOrigin -Value $ApprovedStagingOrigin -InputName 'Approved staging origin'
    $build = ConvertTo-ValidatedOrigin -Value $BuildOrigin -InputName 'Build origin'
    if (-not [string]::Equals($approved, $build, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Build origin does not match the separately approved staging origin.'
    }

    foreach ($flag in $EnabledApprovalDependentFlags) {
        if ([string]::IsNullOrWhiteSpace($flag) -or
            $script:DeniedStagingFlags -cnotcontains $flag.Trim()) {
            throw 'An unrecognized or unapproved feature flag was supplied as enabled.'
        }
        throw "Approval-dependent feature flag is enabled: $($flag.Trim())"
    }

    if (-not (Test-Path -LiteralPath $GradleFilePath -PathType Leaf)) {
        throw 'Android Gradle flavor configuration could not be verified.'
    }
    $gradle = Get-Content -LiteralPath $GradleFilePath -Raw
    $hasBaseId = $gradle -match '(?m)^\s*applicationId\s*=\s*"lk\.wayhunter\.wayhunter_mobile"\s*$'
    $hasStagingFlavor = $gradle -match '(?s)create\("staging"\)\s*\{(?:(?!\n\s*create\().)*?applicationIdSuffix\s*=\s*"\.staging"'
    if (-not $hasBaseId -or -not $hasStagingFlavor) {
        throw 'Android Gradle configuration does not match the approved staging package ID.'
    }

    return 'Staging preflight passed: flavor, environment, HTTPS origin, disabled approval flags, and package ID verified.'
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        Test-WayhunterStagingPreflight `
            -AndroidFlavor $AndroidFlavor `
            -WayhunterEnvironment $WayhunterEnvironment `
            -BuildOrigin $BuildOrigin `
            -ApprovedStagingOrigin $ApprovedStagingOrigin `
            -EnabledApprovalDependentFlags $EnabledApprovalDependentFlags `
            -GradleFilePath $GradleFilePath
    }
    catch {
        [Console]::Error.WriteLine("Staging preflight failed: $($_.Exception.Message)")
        exit 1
    }
}
