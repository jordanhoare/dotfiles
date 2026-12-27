#!/usr/bin/env bash
#MISE description="restore keys and gh logins from proton pass, decrypt secrets"
#MISE raw=true
# The decrypt needs ~/.ssh/personal, which this restore writes.
#MISE depends_post=["decrypt"]
set -euo pipefail

# gh ignores stored credentials whenever GH_TOKEN/GITHUB_TOKEN is set, so every
# gh call here runs with both stripped to force file-based credential storage.
gh() { command env -u GH_TOKEN -u GITHUB_TOKEN gh "$@"; }

# The session outlives the shell and stays unlocked, so end it however this exits.
trap 'pass-cli logout' EXIT
if ! pass-cli info >/dev/null 2>&1; then
  pass-cli login
fi

mkdir -p ~/.ssh

# Print one field of an SSH Key item in the Dotfiles vault.
read_field() {
  pass-cli item view --vault-name Dotfiles --item-title "$1" --field "$2"
}

# Restore one account: its SSH key plus the GitHub PAT held in a hidden custom
# field named "pat" on the same SSH Key item. gh logs in from the PAT, no browser.
restore_account() {
  local name="$1" key pat
  # Read both before writing anything, so a failed run leaves no stub key behind.
  key=$(read_field "${name}" private_key)
  pat=$(read_field "${name}" pat)
  if [[ -z "${key}" || -z "${pat}" ]]; then
    echo "error: empty private key or 'pat' field on Proton Pass item '${name}'" >&2
    exit 1
  fi

  (umask 077 && printf '%s\n' "${key}" >~/.ssh/"${name}")
  chmod 600 ~/.ssh/"${name}"
  printf '%s\n' "${pat}" | gh auth login --hostname github.com --git-protocol ssh --with-token
}

restore_account personal
restore_account private

personal_user=$(git config --file ~/.config/git/personal github.user)
gh auth switch --hostname github.com --user "${personal_user}"
