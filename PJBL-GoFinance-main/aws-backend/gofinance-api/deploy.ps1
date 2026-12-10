# ============================================================================
# Go Finance - upload lambda_function.py ke Lambda "gofinance-api".
#
# Pemakaian (PowerShell, dari folder aws-backend\gofinance-api):
#   powershell -ExecutionPolicy Bypass -File .\deploy.ps1
#
# Prasyarat: AWS CLI sudah login (file %USERPROFILE%\.aws\credentials).
# Library pymysql berasal dari Lambda Layer "pymysql-layer", jadi zip cukup 1 file.
# ============================================================================
param(
  [string]$FunctionName = 'gofinance-api',
  [string]$Region = 'us-east-1'
)
$ErrorActionPreference = 'Stop'
$Here = (Get-Item (Split-Path -Parent $MyInvocation.MyCommand.Path)).FullName
$Aws = 'aws'
if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
  $Aws = 'C:\Program Files\Amazon\AWSCLIV2\aws.exe'
  if (-not (Test-Path $Aws)) { throw 'AWS CLI belum terpasang: winget install -e --id Amazon.AWSCLI' }
}

function Invoke-Aws([string[]]$AwsArgs) {
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try { $all = & $Aws @AwsArgs --region $Region --output json 2>&1; $code = $LASTEXITCODE }
  finally { $ErrorActionPreference = $prev }
  if ($code -ne 0) {
    $err = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } |
        ForEach-Object { $_.Exception.Message }) -join "`n"
    if ($err -match 'ExpiredToken') { throw 'Kunci AWS kedaluwarsa. Start Lab lagi, salin ulang AWS Details ke file credentials.' }
    throw "aws $($AwsArgs[0]) $($AwsArgs[1]) gagal:`n$err"
  }
}

Write-Host '==> Mengecek sintaks Python...'
$py = Get-Command python -ErrorAction SilentlyContinue
if ($py) {
  & python -m py_compile (Join-Path $Here 'lambda_function.py')
  if ($LASTEXITCODE -ne 0) { throw 'lambda_function.py punya error sintaks. Deploy dibatalkan.' }
}

Write-Host '==> Membuat zip...'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zipPath = Join-Path $env:TEMP 'gofinance-api.zip'
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
  $null = [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
    $zip, (Join-Path $Here 'lambda_function.py'), 'lambda_function.py')
} finally { $zip.Dispose() }

Write-Host "==> Upload ke Lambda $FunctionName..."
Invoke-Aws @('lambda', 'update-function-code', '--function-name', $FunctionName,
  '--zip-file', "fileb://$($zipPath -replace '\\', '/')")
Invoke-Aws @('lambda', 'wait', 'function-updated-v2', '--function-name', $FunctionName)
Remove-Item $zipPath -Force
Write-Host 'Selesai. Kode baru sudah aktif.' -ForegroundColor Green
