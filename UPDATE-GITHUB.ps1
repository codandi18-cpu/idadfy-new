$ErrorActionPreference = 'Stop'
function GitRun { & git @args; if ($LASTEXITCODE -ne 0) { throw "Git failed: $args" } }
$src = $PSScriptRoot
$work = Join-Path ([System.IO.Path]::GetTempPath()) ('idadfy-update-' + [guid]::NewGuid().ToString('N'))
GitRun clone --branch main --single-branch https://github.com/ak7maxx-sys/idadtify.git $work
Push-Location $work
try {
    foreach ($item in @('IDADFY','Vendor','tests','project.yml','build-unsigned.sh','README.md','.github/workflows/ios.yml','.github/workflows/build-final.yml')) {
        $from = Join-Path $src $item
        if (!(Test-Path -LiteralPath $from)) { throw "Missing source: $item" }
        if (Test-Path -LiteralPath $item) { Remove-Item -LiteralPath $item -Recurse -Force }
        $parent = Split-Path -Parent $item
        if ($parent) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Copy-Item -LiteralPath $from -Destination $item -Recurse -Force
    }
    GitRun add -- IDADFY Vendor tests project.yml build-unsigned.sh README.md .github/workflows/ios.yml .github/workflows/build-final.yml
    GitRun diff --cached --stat
    if ((Read-Host 'Replace listed app files on GitHub main? Type YES') -ne 'YES') { Write-Host 'Cancelled; no push.'; return }
    GitRun commit -m 'IDADFY 0.4.10 build 18 metadata and workflow fix'
    GitRun push origin main
    Write-Host 'Uploaded. Open GitHub Actions and run the IDADFY FINAL BUILD - 0.4.10 FIX workflow.'
} finally { Pop-Location; Write-Host "Local clone: $work" }
