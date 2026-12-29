# Ubuntu's /etc/zsh/zshrc runs a second, full compinit; .zshrc already does it.
skip_global_compinit=1

[[ -r "$HOME/.cargo/env" ]] && . "$HOME/.cargo/env"

# Here, not in .zshrc: tmux popups (yazi) run a non-interactive zsh.
export NVIM_APPNAME=nvim-mini
