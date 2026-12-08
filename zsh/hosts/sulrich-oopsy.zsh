# host specific functions for interacting w/internal services
fpath=(/usr/local/share/zsh-completions $fpath)

[ -S "$HOME/.ssh/agent.sock" ] && export SSH_AUTH_SOCK="$HOME/.ssh/agent.sock"
