[CmdletBinding()]
param(
    [string]$AdminUsername = "",
    [string]$TestUsername = "",
    [string]$ApiBaseUrl = "http://127.0.0.1:5080"
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
$settingsPath = Join-Path $projectRoot "local.settings.json"
$stdoutPath = Join-Path $projectRoot ".local-api.out.log"
$stderrPath = Join-Path $projectRoot ".local-api.err.log"

function New-RandomSecret {
    $bytes = New-Object byte[] 48
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $rng.GetBytes($bytes)
    }
    finally {
        $rng.Dispose()
    }
    return [Convert]::ToBase64String($bytes)
}

function New-RandomPassword {
    param([int]$Length = 18)
    $alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%"
    $bytes = New-Object byte[] $Length
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $rng.GetBytes($bytes)
    }
    finally {
        $rng.Dispose()
    }
    $chars = New-Object char[] $Length
    for ($i = 0; $i -lt $Length; $i++) {
        $chars[$i] = $alphabet[$bytes[$i] % $alphabet.Length]
    }
    return -join $chars
}

if (-not (Test-Path $settingsPath)) {
    throw "Missing local.settings.json. Copy local.settings.example.json and fill in the Atlas connection string."
}

$settings = Get-Content -Path $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
$mongoConnectionString =
    ([string]$settings.Mongo.ConnectionString).Trim()
if ($mongoConnectionString -notmatch "^mongodb(\+srv)?://") {
    throw "Edit local.settings.json first and replace Mongo.ConnectionString with the real Atlas Cluster0 connection string."
}

if ([string]::IsNullOrWhiteSpace($AdminUsername)) {
    $AdminUsername = [string]$settings.Bootstrap.AdminUsername
}
if ([string]::IsNullOrWhiteSpace($TestUsername)) {
    $TestUsername = [string]$settings.Bootstrap.VipUsername
}
$adminPassword = [string]$settings.Bootstrap.AdminPassword
$testPassword = [string]$settings.Bootstrap.VipPassword
if ($adminPassword.Length -lt 6 -or $adminPassword -notmatch "^[\x20-\x7E]+$") {
    $adminPassword = New-RandomPassword
}
if ($testPassword.Length -lt 6 -or $testPassword -notmatch "^[\x20-\x7E]+$") {
    $testPassword = New-RandomPassword
}

$settings.Mongo.ConnectionString = $mongoConnectionString
$settings.Mongo.DatabaseName = "GuMu"
$settings.Mongo.UsersCollectionName = "users"
$settings.Bootstrap.AdminUsername = $AdminUsername
$settings.Bootstrap.AdminPassword = $adminPassword
$settings.Bootstrap.VipUsername = $TestUsername
$settings.Bootstrap.VipPassword = $testPassword
$jwtKey = [string]$settings.Jwt.Key
if ($jwtKey.Length -lt 32 -or $jwtKey -notmatch "^[\x20-\x7E]+$") {
    $settings.Jwt.Key = New-RandomSecret
}
$settings | ConvertTo-Json -Depth 8 | Set-Content -Path $settingsPath -Encoding UTF8

$existing = $null
try {
    $existing = Invoke-RestMethod -Uri "$ApiBaseUrl/health" -TimeoutSec 2
}
catch {
}
if ($existing -and $existing.status -eq "healthy") {
    throw "The API URL is already in use: $ApiBaseUrl. Stop the old service and retry."
}

Write-Host "Building API..." -ForegroundColor Cyan
& dotnet build (Join-Path $projectRoot "GuMu.Api.csproj") --nologo -v:minimal
if ($LASTEXITCODE -ne 0) {
    throw "API build failed."
}

$process = $null
try {
    $process = Start-Process `
        -FilePath "dotnet" `
        -ArgumentList @("run", "--no-build", "--urls", $ApiBaseUrl) `
        -WorkingDirectory $projectRoot `
        -WindowStyle Hidden `
        -RedirectStandardOutput $stdoutPath `
        -RedirectStandardError $stderrPath `
        -PassThru

    Write-Host "Waiting for Atlas connection..." -ForegroundColor Cyan
    $deadline = [DateTime]::UtcNow.AddSeconds(90)
    $healthy = $false
    while ([DateTime]::UtcNow -lt $deadline) {
        if ($process.HasExited) {
            throw "API failed to start. Check $stderrPath."
        }
        try {
            $health = Invoke-RestMethod -Uri "$ApiBaseUrl/health" -TimeoutSec 3
            if ($health.status -eq "healthy") {
                $healthy = $true
                break
            }
        }
        catch {
        }
        Start-Sleep -Seconds 2
    }
    if (-not $healthy) {
        throw "Atlas/API was not ready within 90 seconds. Check Atlas network access and the connection string."
    }

    $adminBody = @{
        username = $AdminUsername
        password = $adminPassword
    } | ConvertTo-Json
    try {
        $adminLogin = Invoke-RestMethod `
            -Uri "$ApiBaseUrl/api/auth/login" `
            -Method Post `
            -ContentType "application/json" `
            -Body $adminBody
    }
    catch {
        throw "Admin login failed. For an existing admin, use its current password."
    }

    $headers = @{ Authorization = "Bearer $($adminLogin.token)" }
    $createBody = @{
        username = $TestUsername
        password = $testPassword
        role = "vip"
    } | ConvertTo-Json
    $created = $true
    try {
        Invoke-RestMethod `
            -Uri "$ApiBaseUrl/api/admin/users" `
            -Method Post `
            -Headers $headers `
            -ContentType "application/json" `
            -Body $createBody | Out-Null
    }
    catch {
        $statusCode = 0
        if ($_.Exception.Response) {
            $statusCode = [int]$_.Exception.Response.StatusCode
        }
        if ($statusCode -eq 409) {
            $created = $false
        }
        else {
            throw
        }
    }

    $testLogin = Invoke-RestMethod `
        -Uri "$ApiBaseUrl/api/auth/login" `
        -Method Post `
        -ContentType "application/json" `
        -Body (@{
            username = $TestUsername
            password = $testPassword
        } | ConvertTo-Json)

    Write-Host ""
    Write-Host "Account is ready:" -ForegroundColor Green
    Write-Host "  Username: $TestUsername"
    Write-Host "  Password: $testPassword"
    Write-Host "  Role: $($testLogin.user.role)"
    Write-Host "  Admin: $AdminUsername"
    Write-Host "  Admin password: $adminPassword"
    Write-Host "  API: $ApiBaseUrl"
    $createdText = if ($created) { "created" } else { "already existed and login verified" }
    Write-Host "  VIP account: $createdText"
    Write-Host ""
    Write-Host "Keep the Unity API URL set to $ApiBaseUrl for local testing."
    Write-Host "API log: $stdoutPath"
}
catch {
    if ($process -and -not $process.HasExited) {
        Stop-Process -Id $process.Id -Force
    }
    if (Test-Path $stderrPath) {
        Write-Host "API error log:" -ForegroundColor Yellow
        Get-Content $stderrPath -Tail 30
    }
    throw
}
finally {
    $mongoConnectionString = $null
    $adminPassword = $null
    $testPassword = $null
}
