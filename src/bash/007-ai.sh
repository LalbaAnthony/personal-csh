# shellcheck shell=bash
# shellcheck disable=SC1091,SC2034,SC2142,SC2154

alias ocinstall='npm install -g @opencode/cli'

oc() {
    opencode "$@" # First argument is the initial prompt of the session
}

alias ccinstall='npm install -g @anthropic-ai/claude-code'
alias ccgo='cd ~/.claude'
alias ccusage='npx -y ccusage@latest'

cc() {
    claude "$@" # First argument is the initial prompt of the session
}

ccu() {
    # open the claude.ai usage page in the default browser
    xopen 'https://claude.ai/new#settings/usage'
}

cctn() {
    claude --continue
}

ccr() {
    claude --resume
}

cclater() {
    # Wait <seconds>, then continue the most recent conversation of the current
    # directory in headless mode with <prompt>
    #   cclater 1800 "Continue the work in progress"
    if [ $# -ne 2 ] || ! [[ $1 =~ ^[0-9]+$ ]] || [ -z "$2" ]; then
        echo "Usage: cclater <seconds> <prompt>"
        return 1
    fi

    sleep "$1" && claude --continue -p "$2"
}

pwclean() {
    find .playwright-mcp -mindepth 1 -delete
}

cscratchpad() {
    # list the 30 most recently modified files across all Claude Code scratchpads
    local base="${TMPDIR:-${TEMP:-/tmp}}/claude"

    if [ ! -d "$base" ]; then
        echo "no claude temp dir found at $base" >&2
        return 1
    fi

    {
        printf 'LastWriteTime\tProject\tSession\tName\tLength\tFullName\n'
        find "$base" -type f -path '*/scratchpad/*' \
            -printf '%T@\t%TY-%Tm-%Td %TH:%TM:%TS\t%P\t%s\t%p\n' 2>/dev/null |
            sort -t $'\t' -k1,1 -rn |
            head -30 |
            awk -F'\t' '{
                n = split($3, p, "/")
                printf "%s\t%s\t%s\t%s\t%s\t%s\n", substr($2, 1, 19), p[1], substr(p[2], 1, 8), p[n], $4, $5
            }'
    } | column -t -s $'\t'
}

ccom() {
    # Suggest a commit message using Claude Code (headless mode). Describes the staged
    # diff when something is staged, otherwise the whole working tree including
    # untracked files, so 'git add' is not required.
    # The instructions live in the 'git:commit-message' skill (plugin 'git' of the
    # LalbaAnthony/ai-skills marketplace); ccom fails when that skill is not loaded.
    # Requires jq to read Claude Code's JSON output.
    # Built for pipelines: on success, stdout carries the one-line message and nothing
    # else is written anywhere. On failure, stdout stays empty, stderr gets exactly one
    # 'ccom: <reason>' line and the status is 1. git warnings and Claude Code notices
    # are discarded, never replayed.
    #   ccom
    #   ccom | git commit -F -
    local skill='git:commit-message'
    local diff scope untracked file log prompt raw status init result text msg

    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        echo "ccom: not a git repository." >&2
        return 1
    fi

    if ! command -v claude >/dev/null 2>&1; then
        echo "ccom: Claude Code CLI not found in PATH." >&2
        return 1
    fi

    if ! command -v jq >/dev/null 2>&1; then
        echo "ccom: jq not found in PATH." >&2
        return 1
    fi

    # Lockfiles and minified assets carry no intent worth describing
    local exclude=(-- . ':(exclude)*.min.*')

    # Every git call discards stderr (on Windows, git diff warns about line endings
    # there) and is judged by its exit status instead.
    # What is staged is what will be committed, so it wins when it exists
    if ! diff=$(git diff --cached "${exclude[@]}" 2>/dev/null); then
        echo "ccom: git diff failed." >&2
        return 1
    fi
    scope="staged changes"

    if [ -z "${diff//[[:space:]]/}" ]; then
        scope="working tree (nothing staged)"
        diff=""

        # On an unborn HEAD there is no commit to diff against yet
        if git rev-parse --verify HEAD >/dev/null 2>&1; then
            if ! diff=$(git diff HEAD "${exclude[@]}" 2>/dev/null); then
                echo "ccom: git diff failed." >&2
                return 1
            fi
        fi

        if ! untracked=$(git ls-files --others --exclude-standard "${exclude[@]}" 2>/dev/null); then
            echo "ccom: git ls-files failed." >&2
            return 1
        fi

        # git diff never reports untracked files; synthesise one diff per file.
        # --no-index exits 1 whenever the two sides differ, i.e. always here
        while IFS= read -r file; do
            [ -n "$file" ] || continue
            diff+=$'\n'$(git diff --no-index -- /dev/null "$file" 2>/dev/null)
        done <<<"$untracked"
    fi

    if [ -z "${diff//[[:space:]]/}" ]; then
        echo "ccom: nothing to describe, the working tree is clean." >&2
        return 1
    fi
    diff=${diff:0:60000}

    # Recent history to match the repo's existing style; empty on an unborn HEAD
    log=$(git log --oneline -10 2>/dev/null)

    # A slash command at the very start of the prompt loads the skill without leaving
    # it to the model. Claude Code appends piped stdin to the prompt after a newline,
    # and passes everything after the skill name, the diff included, as the skill's
    # arguments
    prompt=$(cat <<EOF
/$skill
The diff below covers the $scope.

Recent history:
$log

Diff:
EOF
)

    # stream-json (which needs --verbose in print mode) is the only output format
    # that reports the loaded skills. Claude Code prints startup notices (e.g. the
    # sandbox warning) on stderr. The group discards them, and a broken-pipe error
    # from printf too
    raw=$({ printf '%s\n' "$diff" | claude -p --model haiku --output-format stream-json --verbose "$prompt"; } 2>/dev/null)
    status=$?

    # One JSON event per line; 'fromjson?' skips any line that is not one.
    # An unknown /name is answered by Claude Code itself, without querying the model,
    # so the init event's skill list is what tells a missing skill apart
    init=$(printf '%s\n' "$raw" | jq -R -c 'fromjson? | select(.type == "system" and .subtype == "init")' 2>/dev/null)
    if [ -n "$init" ] && ! printf '%s\n' "$init" | jq -r '.skills[]?' 2>/dev/null | tr -d '\r' | grep -qxF "$skill"; then
        echo "ccom: skill '$skill' not found (plugin 'git' of the ai-skills marketplace)." >&2
        return 1
    fi

    if [ "$status" -ne 0 ]; then
        echo "ccom: Claude Code failed (exit $status)." >&2
        return 1
    fi

    if [ -z "$init" ]; then
        echo "ccom: Claude Code did not report its loaded skills." >&2
        return 1
    fi

    result=$(printf '%s\n' "$raw" | jq -R -c 'fromjson? | select(.type == "result")' 2>/dev/null | tail -n 1)
    if [ -z "$result" ] || [ "$(printf '%s\n' "$result" | jq -r '.is_error' 2>/dev/null | tr -d '\r')" != "false" ]; then
        echo "ccom: Claude Code returned an error result." >&2
        return 1
    fi
    text=$(printf '%s\n' "$result" | jq -r '.result // ""' 2>/dev/null)

    # Keep the first line shaped like a Conventional Commits subject: drops code
    # fences, blank lines and any preamble Claude adds despite the skill. Double
    # quotes become single quotes whatever the skill obtained
    msg=$(printf '%s\n' "$text" |
        tr -d '\r' |
        sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e "s/\"/'/g" |
        grep -E -m 1 '^[a-z]+(\([^()]+\))?!?: [^[:space:]]')

    if [ -z "$msg" ]; then
        echo "ccom: Claude Code returned no valid commit message." >&2
        return 1
    fi

    printf '%s\n' "$msg"
}
