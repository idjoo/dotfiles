#!/data/data/com.termux/files/usr/bin/bash
# monkey (Termux) identity bootstrap. Safe to re-run.
#   curl -fsSL https://git.idjo.cc/idjo/dotfiles/raw/branch/master/hosts/monkey/bootstrap.sh | bash
#
# - Creates this device's SSH keys (never leave the phone):
#     ~/.ssh/id_ed25519           idjo@monkey      personal: Gitea, GitHub idjoo, GitLab idjo
#     ~/.ssh/id_ed25519_paulsjob  paulsjob@monkey  work: GitHub vian-paulsjob only
# - Trusts every personal device key published on Gitea (git.idjo.cc/idjo.keys),
#   which is fed from keys.nix in this repo.
# - Prints the public keys so they can be added to keys.nix and the forges.
set -euo pipefail

pkg install -y openssh git curl >/dev/null

mkdir -p ~/.ssh && chmod 700 ~/.ssh

gen() { # gen <file> <comment>
  if [ -f "$1" ] && grep -q " $2\$" "$1.pub" 2>/dev/null; then return; fi
  [ -e "$1" ] && mv "$1" "$1.retired-$(date +%F)" && mv "$1.pub" "$1.pub.retired-$(date +%F)" 2>/dev/null || true
  ssh-keygen -q -t ed25519 -N "" -C "$2" -f "$1"
}
gen ~/.ssh/id_ed25519 idjo@monkey
gen ~/.ssh/id_ed25519_paulsjob paulsjob@monkey

cat > ~/.ssh/config <<'EOF'
Host github.com gitlab.com git.idjo.cc
  User git
  IdentityFile ~/.ssh/id_ed25519
  IdentitiesOnly yes

# Work, same aliases as the dotfiles: git@paulsjob.ai:org/repo.git
Host paulsjob.ai vian.paulsjob.ai
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_ed25519_paulsjob
  IdentitiesOnly yes
EOF
chmod 600 ~/.ssh/config

keys=$(curl -fsSL https://git.idjo.cc/idjo.keys)
if [ -n "$keys" ]; then
  printf '%s\n' "$keys" > ~/.ssh/authorized_keys
  chmod 600 ~/.ssh/authorized_keys
fi

echo "--- personal ---"; cat ~/.ssh/id_ed25519.pub
echo "--- work ---";     cat ~/.ssh/id_ed25519_paulsjob.pub
echo "Send both lines back to Claude. sshd: run 'sshd' (port 8022)."
