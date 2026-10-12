# mkdir -p + cd (was oh-my-zsh's `take`)
function take() {
  mkdir -p -- "$1" && builtin cd -- "$1"
}

# yazi, exiting into the directory it left off in
function y() {
  local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
  yazi "$@" --cwd-file="$tmp"
  IFS= read -r -d '' cwd < "$tmp"
  [ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && builtin cd -- "$cwd"
  rm -f -- "$tmp"
}

# if [[ "$START_YAZI" == "1" && -o interactive ]]; then
#   unset START_YAZI
#   y
# fi