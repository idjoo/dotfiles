#!/usr/bin/env sh

if [ -z "${SSH_AUTH_SOCK:-}" ]; then
  eval "$(keychain env --shell sh)"
fi

# Git ends its SSH invocation with the destination and a quoted pack command.
# Inspect the destination of this transfer, including clones and secondary remotes.
command=
for arg do
  host=$command
  command=$arg
done

case "${host:-}" in
  git@git.idjo.cc) key=id_ed25519 ;;
  git@github.com)
    case "$command" in
      "git-upload-pack '"*"'" | "git-receive-pack '"*"'" | "git-upload-archive '"*"'") ;;
      *) exec ssh "$@" ;;
    esac
    repo=${command#*\'}
    repo=${repo%\'}
    repo=${repo#/}
    repo=$(printf '%s' "$repo" | tr '[:upper:]' '[:lower:]')
    repo=${repo%.git}
    settings=${T3CODE_HOME:-"$HOME/.t3"}/userdata/settings.json
    login=
    if [ -r "$settings" ]; then
      login=$(jq -r --arg repo "$repo" '
        .sourceControlHosts.github.hosts["github.com"]
        | select(.enabled != false)
        | .repositories[$repo] // .owners[($repo | split("/")[0])] // .account // empty
      ' "$settings") || exit 1
    fi
    case "$login" in
      vian-paulsjob) key=id_ed25519_paulsjob ;;
      "") case "$repo" in
        hyrdrocks/*|vian-paulsjob/*) key=id_ed25519_paulsjob ;;
        *) key=id_ed25519 ;;
      esac ;;
      *) key=id_ed25519 ;;
    esac ;;
  *) exec ssh "$@" ;;
esac

exec ssh -o IdentitiesOnly=yes -i "$HOME/.ssh/$key" "$@"
