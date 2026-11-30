$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path $PSScriptRoot '..\..\tool\android_staging_preflight.ps1'
. $scriptPath

$gradlePath = Join-Path $PSScriptRoot '..\..\android\app\build.gradle.kts'
$testOrigin = 'https://staging-wayhunter.example.test'
$checks = 0

function Assert-PreflightPass {
    param([hashtable] $Overrides = @{})
    $arguments = @{
        AndroidFlavor = 'staging'
        WayhunterEnvironment = 'staging'
        BuildOrigin = $testOrigin
        ApprovedStagingOrigin = $testOrigin
        EnabledApprovalDependentFlags = @()
        GradleFilePath = $gradlePath
    }
    foreach ($key in $Overrides.Keys) { $arguments[$key] = $Overrides[$key] }
    $null = Test-WayhunterStagingPreflight @arguments
    $script:checks++
}

function Assert-PreflightFail {
    param(
        [Parameter(Mandatory = $true)][hashtable] $Overrides,
        [Parameter(Mandatory = $true)][string] $ExpectedMessage
    )
    $arguments = @{
        AndroidFlavor = 'staging'
        WayhunterEnvironment = 'staging'
        BuildOrigin = $testOrigin
        ApprovedStagingOrigin = $testOrigin
        EnabledApprovalDependentFlags = @()
        GradleFilePath = $gradlePath
    }
    foreach ($key in $Overrides.Keys) { $arguments[$key] = $Overrides[$key] }
    try {
        $null = Test-WayhunterStagingPreflight @arguments
        throw 'Expected preflight rejection did not occur.'
    }
    catch {
        if ($_.Exception.Message -eq 'Expected preflight rejection did not occur.') { throw }
        if ($_.Exception.Message -notlike "*$ExpectedMessage*") {
            throw "Unexpected rejection category: $($_.Exception.Message)"
        }
        if ($_.Exception.Message.Contains($testOrigin)) {
            throw 'A failed validation exposed an origin in its error message.'
        }
        if ($_.Exception.Message.Contains('do-not-print')) {
            throw 'A failed validation exposed a query value in its error message.'
        }
        $script:checks++
    }
}

Assert-PreflightPass
Assert-PreflightPass @{ BuildOrigin = 'HTTPS://STAGING-WAYHUNTER.EXAMPLE.TEST:443' }
Assert-PreflightPass @{ BuildOrigin = "${testOrigin}."; ApprovedStagingOrigin = "${testOrigin}." }
Assert-PreflightFail @{ ApprovedStagingOrigin = '' } 'Approved staging origin is required'
Assert-PreflightFail @{ BuildOrigin = '' } 'Build origin is required'
Assert-PreflightFail @{ AndroidFlavor = 'production' } 'Android flavor'
Assert-PreflightFail @{ WayhunterEnvironment = 'production' } 'WAYHUNTER_ENV'
Assert-PreflightFail @{ BuildOrigin = 'http://staging-wayhunter.example.test' } 'HTTPS origin'
Assert-PreflightFail @{ BuildOrigin = 'https://localhost' } 'loopback or localhost'
Assert-PreflightFail @{ BuildOrigin = 'https://127.0.0.1' } 'loopback or localhost'
Assert-PreflightFail @{ BuildOrigin = 'https://[::1]' } 'loopback or localhost'
foreach ($loopbackOrigin in @(
    'https://localhost.',
    'https://sub.localhost',
    'https://Sub.LocalHost.',
    'https://127.0.0.1.',
    'https://127.1',
    'https://[0:0:0:0:0:0:0:1]',
    'https://[::ffff:127.0.0.1]'
)) {
    Assert-PreflightFail @{ BuildOrigin = $loopbackOrigin } 'Build origin cannot use a loopback or localhost host.'
    Assert-PreflightFail @{ ApprovedStagingOrigin = $loopbackOrigin } 'Approved staging origin cannot use a loopback or localhost host.'
}
Assert-PreflightFail @{ BuildOrigin = 'https://user:pass@staging-wayhunter.example.test' } 'credentials'
Assert-PreflightFail @{ BuildOrigin = 'https://staging-wayhunter.example.test?token=do-not-print' } 'query'
Assert-PreflightFail @{ BuildOrigin = 'https://staging-wayhunter.example.test?' } 'query'
Assert-PreflightFail @{ BuildOrigin = 'https://staging-wayhunter.example.test/#private' } 'fragment'
Assert-PreflightFail @{ BuildOrigin = 'https://staging-wayhunter.example.test/#' } 'fragment'
Assert-PreflightFail @{ BuildOrigin = 'https://staging-wayhunter.example.test/path' } 'valid HTTPS origin'
Assert-PreflightFail @{ BuildOrigin = 'https://staging-wayhunter.example.test/a/..' } 'valid HTTPS origin'
Assert-PreflightFail @{ BuildOrigin = 'https://[' } 'valid HTTPS origin'
Assert-PreflightFail @{ BuildOrigin = 'https://other.example.test' } 'does not match'
Assert-PreflightFail @{ BuildOrigin = "${testOrigin}." } 'does not match'
foreach ($flag in @(
    'WAYHUNTER_ENABLE_TRIP_SESSION_DISCOVERY',
    'WAYHUNTER_ENABLE_LIVE_AI_TRIP_GENERATION',
    'WAYHUNTER_ENABLE_HOME_DASHBOARD_READS',
    'WAYHUNTER_ENABLE_LIVE_HUNTER_DRAFT_MUTATIONS',
    'WAYHUNTER_ENABLE_LIVE_GAME_DRAFT_MUTATIONS',
    'WAYHUNTER_ENABLE_LIVE_GAME_ATTEMPT_WRITES',
    'WAYHUNTER_ENABLE_LIVE_VOUCHER_REDEMPTION'
)) {
    Assert-PreflightFail @{ EnabledApprovalDependentFlags = @($flag) } 'flag is enabled'
}
Assert-PreflightFail @{ EnabledApprovalDependentFlags = @('UNKNOWN_APPROVAL_FLAG') } 'unrecognized or unapproved'

$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
    $scriptPath, [ref] $tokens, [ref] $parseErrors
)
if ($parseErrors.Count -gt 0) { throw 'Preflight script has a PowerShell parse error.' }
$commandNames = $ast.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.CommandAst]
}, $true) | ForEach-Object { $_.GetCommandName() }
if ($commandNames | Where-Object { $_ -match '^(Invoke-WebRequest|Invoke-RestMethod|Start-Process|flutter|gradle|adb)$' }) {
    throw 'Preflight script contains a prohibited network or process-launch command.'
}
if ($commandNames | Where-Object { $_ -match '^Write-(Host|Output|Information)$' }) {
    $scriptText = Get-Content -LiteralPath $scriptPath -Raw
    if ($scriptText -match '(?i)(Write-Host|Write-Output|Write-Information).*?(ApprovedStagingOrigin|BuildOrigin|MAPS_API_KEY|TOKEN|PASSWORD)') {
        throw 'Preflight script appears to print configuration or secret inputs.'
    }
}
$checks += 2

Write-Output "PASS: $checks offline preflight checks passed (synthetic origins only)."
