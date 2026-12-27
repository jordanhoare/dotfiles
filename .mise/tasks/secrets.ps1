#MISE description="restore keys and gh logins from proton pass, decrypt secrets"
#MISE raw=true
#MISE depends_post=["decrypt"]
#Requires -Version 5.1

<#
.SYNOPSIS
Windows counterpart to secrets.sh.

.DESCRIPTION
Restores ~/.ssh/personal and ~/.ssh/private, and logs gh in to each account
with the PAT held in the hidden 'pat' field of the same Proton Pass SSH Key item.
#>

$ErrorActionPreference = 'Stop'

# gh ignores stored credentials whenever GH_TOKEN/GITHUB_TOKEN is set.
Remove-Item Env:GH_TOKEN, Env:GITHUB_TOKEN -ErrorAction SilentlyContinue

$sshDir = Join-Path $env:USERPROFILE '.ssh'
New-Item -ItemType Directory -Force -Path $sshDir | Out-Null

# Read one field of an SSH Key item in the Dotfiles vault. A native command's
# failure does not trip 'Stop', so check the exit code.
function Read-Field([string]$name, [string]$field) {
    $value = (pass-cli item view --vault-name Dotfiles --item-title $name --field $field) -join "`n"
    if ($LASTEXITCODE -ne 0 -or -not $value) { throw "no '$field' on Proton Pass item '$name'" }
    $value
}

# Restore one account: its SSH key plus the GitHub PAT held in a hidden custom
# field named "pat" on the same SSH Key item. gh logs in from the PAT, no browser.
function Restore-Account([string]$name) {
    # Read both secrets before writing anything, so a failed run leaves no stub key behind.
    $key = Read-Field $name 'private_key'
    $pat = Read-Field $name 'pat'

    $keyPath = Join-Path $sshDir $name
    # OpenSSH refuses a key with CR line endings, so write LF explicitly.
    [IO.File]::WriteAllText($keyPath, ($key -replace "`r`n", "`n").TrimEnd("`n") + "`n")
    # OpenSSH refuses a private key readable by other accounts.
    icacls $keyPath /inheritance:r /grant:r "$($env:USERNAME):F" | Out-Null

    $pat | gh auth login --hostname github.com --git-protocol ssh --with-token
    Write-Host "Restored ~/.ssh/$name and logged gh in." -ForegroundColor Cyan
}

try {
    # Redirecting stderr under 'Stop' is a terminating error in PowerShell 5.1,
    # so a logged-out run shows pass-cli's error before the login prompt.
    pass-cli info | Out-Null
    if ($LASTEXITCODE -ne 0) {
        pass-cli login
        if ($LASTEXITCODE -ne 0) { throw 'pass-cli login failed' }
    }

    Restore-Account 'personal'
    Restore-Account 'private'
} finally {
    # The session outlives the shell and stays unlocked, so end it however this exits.
    pass-cli logout
}

# The last login becomes gh's active account; the personal one is the default.
$personalUser = git config --file (Join-Path $env:USERPROFILE '.config\git\personal') github.user
gh auth switch --hostname github.com --user $personalUser
