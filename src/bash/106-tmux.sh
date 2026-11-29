# shellcheck shell=bash
# shellcheck disable=SC1091,SC2034,SC2142,SC2154

alias tx='tmux'
alias txl='tmux ls'
alias txks='tmux kill-server'
alias txrc='tmux source-file ~/.tmux.conf'   # "txr" avoided: TXR language

txa()  { tmux attach ${1:+-t "$1"}; }        # txa = last session, txa name = that session
txn()  { tmux new -s "${1:-main}"; }         # new session, default name "main"
txna() { tmux new -A -s "${1:-main}"; }      # attach if it exists, create otherwise
txk()  { tmux kill-session ${1:+-t "$1"}; }  # kill current or named session

# Tab completion on session names
_tx_sessions() {
    COMPREPLY=()
    local session
    while IFS= read -r session; do
        COMPREPLY+=("$session")
    done < <(compgen -W "$(tmux ls -F '#S' 2>/dev/null)" -- "${COMP_WORDS[COMP_CWORD]}")
}
complete -F _tx_sessions txa txna txk
