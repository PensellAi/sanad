# Creates the permanent Android signing key (once) and stores it as GitHub secrets.
# The key stays OUTSIDE the repository, in <user folder>\sanad-signing. Back that folder up:
# without it, installed apps can never be updated again.
# This script never prints the key or the password, so its output is safe to show.
$repo = 'PensellAi/sanad'
$dir = Join-Path $HOME 'sanad-signing'
function Fail($m) { Write-Host "FAILED: $m"; exit 1 }

$openssl = @(
  "$env:ProgramFiles\Git\usr\bin\openssl.exe",
  "$env:ProgramFiles\Git\mingw64\bin\openssl.exe",
  "$env:LOCALAPPDATA\Programs\Git\usr\bin\openssl.exe",
  (Get-Command openssl -ErrorAction SilentlyContinue | Select-Object -First 1).Source
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $openssl) { Fail 'openssl not found. Install Git for Windows.' }
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Fail 'GitHub CLI (gh) not found.' }
Write-Host "Using $openssl"

$existing = gh secret list --repo $repo
if ($LASTEXITCODE -ne 0) {
  # A limited token in the environment overrides the normal gh login
  Remove-Item Env:GH_TOKEN, Env:GITHUB_TOKEN -ErrorAction SilentlyContinue
  $existing = gh secret list --repo $repo
  if ($LASTEXITCODE -ne 0) { Fail 'gh cannot read the repository secrets. Run: gh auth login -s repo' }
}

New-Item -ItemType Directory -Force $dir | Out-Null
Set-Location -LiteralPath $dir   # relative names below, so any user folder name works
if (Test-Path sanad.jks) {
  Write-Host 'Existing key found, reusing it.'
} else {
  # Never replace a key that GitHub already uses
  if ("$existing" -match 'ANDROID_KEYSTORE_BASE64') { Fail 'GitHub already has a signing key. Restore the sanad-signing folder.' }
  $env:KS_PASS = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
  Set-Content password.txt $env:KS_PASS -Encoding ASCII
  Set-Content openssl.cnf "[req]`ndistinguished_name = dn`n[dn]" -Encoding ASCII
  $env:OPENSSL_CONF = 'openssl.cnf'
  & $openssl req -x509 -newkey rsa:2048 -sha256 -days 10000 -nodes -config openssl.cnf -keyout key.pem -out cert.pem -subj '/CN=Sanad'
  if ($LASTEXITCODE -ne 0) { Fail 'openssl could not create the key (see the message above).' }
  & $openssl pkcs12 -export -name sanad -inkey key.pem -in cert.pem -out new.jks -passout env:KS_PASS
  if ($LASTEXITCODE -ne 0) { Fail 'openssl could not create the keystore (see the message above).' }
  Move-Item new.jks sanad.jks
  Remove-Item key.pem, openssl.cnf
  Remove-Item Env:KS_PASS, Env:OPENSSL_CONF
}

$jks = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $dir 'sanad.jks')))
gh secret set ANDROID_KEYSTORE_BASE64 --repo $repo --body $jks
if ($LASTEXITCODE -ne 0) { Fail 'gh could not save ANDROID_KEYSTORE_BASE64.' }
gh secret set ANDROID_KEYSTORE_PASSWORD --repo $repo --body (Get-Content password.txt -Raw).Trim()
if ($LASTEXITCODE -ne 0) { Fail 'gh could not save ANDROID_KEYSTORE_PASSWORD.' }

Write-Host "DONE. Back up this folder and never share it: $dir"
& $openssl x509 -in cert.pem -noout -fingerprint -sha1
& $openssl x509 -in cert.pem -noout -fingerprint -sha256
exit 0
