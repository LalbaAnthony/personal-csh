# shellcheck shell=bash
# shellcheck disable=SC1091,SC2034,SC2142,SC2154

alias gs='git status -sb'
alias ga='git add .'
alias gpl='git pull'
alias gplr='git pull --rebase'
alias gf='git fetch'
alias gplo='git pull origin'
alias gph='git log --oneline --graph --decorate --all'
alias gd='git diff origin/$(git rev-parse --abbrev-ref HEAD)'
alias gds='git diff --shortstat origin/$(git rev-parse --abbrev-ref HEAD)'
alias gdf='git diff --stat origin/$(git rev-parse --abbrev-ref HEAD)' # Same as gds, but one line per file
alias gbd='git branch -d'
alias gundo='git reset --soft HEAD~1'
alias gtags='git tag -l --sort=-creatordate | head -n 10'
alias gpf='git push --force-with-lease'
alias ghooks='git config core.hooksPath .githooks'
alias gunhooks='git config --unset core.hooksPath'

gacp () {
    if [[ -n "${1//[[:space:]]/}" ]]; then
        npx -y @lalba-anthony/git-companion acp --message="$1"
    else
        npx -y @lalba-anthony/git-companion acp
    fi
}

gsw () {
    npx -y @lalba-anthony/git-companion watch -i 2
}

gacpc () {
    CCOM="$(declare -f ccom); ccom" npx -y @lalba-anthony/git-companion acp -c 'bash -c "$CCOM"'
}

gacpcy () {
    CCOM="$(declare -f ccom); ccom" npx -y @lalba-anthony/git-companion acp -c 'bash -c "$CCOM"' -y
}

gsc () {
    npx -y @lalba-anthony/git-companion crawl -r ~/.claude -r ~/.tmux/plugins/tpm -f 0:~/projects -f 1:/var/www
}

gscc () {
    CCOM="$(declare -f ccom); ccom" npx -y @lalba-anthony/git-companion crawl -r ~/.claude -r ~/.tmux/plugins/tpm -f 0:~/projects -f 1:/var/www -c 'bash -c "$CCOM"'
}

gsccy () {
    CCOM="$(declare -f ccom); ccom" npx -y @lalba-anthony/git-companion crawl -r ~/.claude -r ~/.tmux/plugins/tpm -f 0:~/projects -f 1:/var/www -c 'bash -c "$CCOM"' -y
}

gst () {
    npx -y @lalba-anthony/git-companion stray -r ~/.claude -r ~/.tmux/plugins/tpm -f 0:~/projects -f 1:/var/www -b main -b master
}

guh () {
    npx -y @lalba-anthony/git-companion unhooked -r ~/.claude -r ~/.tmux/plugins/tpm -f 0:~/projects -f 1:/var/www -p .githooks -p .hooks
}

gitign () {
    npx -y @lalba-anthony/git-companion ignore $1
}

gps() {
    local branch
    branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) || {
        echo "Not on a branch (detached HEAD or not a git repository)."
        return 1
    }

    # Upstream already set: plain push honours push.default and the configured target
    if git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
        git push
        return
    fi

    # First push of this branch: create it on origin and track it
    git push --set-upstream origin "$branch"
}

gmep () {
    local target_branch=$1
    local initial_branch

    if [ -z "$target_branch" ]; then
        echo "Usage: gmep <branch_name>"
        return 1
    fi

    initial_branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) || {
        echo "Not on a branch (detached HEAD or not a git repository)."
        return 1
    }

    if [ "$target_branch" = "$initial_branch" ]; then
        echo "Target branch '$target_branch' is the current branch. Aborting."
        return 1
    fi

    git fetch

    # Pull the target branch changes into the initial branch (updated CHANGELOG, ...)
    git pull --rebase
    git pull origin "$target_branch"
    git push

    # Go to the target branch to integrate changes from the initial branch
    git checkout "$target_branch"

    # Update the target branch with the latest changes from the remote and the initial branch
    git pull --rebase
    git pull origin "$initial_branch"
    git push

    # Return to the initial branch after integrating changes
    git checkout "$initial_branch"
}

grecent () {
    git for-each-ref --sort=-committerdate refs/heads/ --format="%(committerdate:short) %(refname:short)" | head -n 15
}

gclear () {
    git reset --hard
    git clean -fd
}

grestore() {
    local file=$1
    local commit=$2

    if [ -z "$file" ]; then
        echo "Usage: grestore <file_path> [commit_hash]"
        return 1
    fi

    if [ -z "$commit" ]; then
        git restore "$file"
    else
        git restore --source "$commit" "$file"
    fi
}

gsince() {
    if [ -z "$1" ]; then
        echo "Usage: gsince <commit>"
        return 1
    fi

    local commit
    commit=$(git rev-parse --verify --quiet "$1^{commit}" 2>/dev/null) || {
        echo "Not a commit: $1"
        return 1
    }

    local status path
    local changed=() deleted=()
    # Net diff of the two trees: the commit itself is excluded, and a file added then
    # deleted in between appears in neither list
    # --no-renames splits a rename into delete + add, so each path lands in exactly one list
    # -z keeps paths with spaces, quotes or non-ASCII characters intact
    while IFS= read -r -d '' status && IFS= read -r -d '' path; do
        if [ "$status" = "D" ]; then
            deleted+=("$path")
        else
            changed+=("$path")
        fi
    done < <(git diff-tree -r -z --no-renames --name-status "$commit" HEAD)

    echo "From $(git log -1 --format='%h %s' "$commit") to HEAD, $(git rev-list --count "$commit..HEAD") commit(s)"

    echo "Added/updated (${#changed[@]}):"
    if [ ${#changed[@]} -gt 0 ]; then
        printf '  %s\n' "${changed[@]}"
    fi

    echo "Deleted (${#deleted[@]}):"
    if [ ${#deleted[@]} -gt 0 ]; then
        printf '  %s\n' "${deleted[@]}"
    fi
}

gbdel () {
    if [ -z "$1" ]; then
        echo "Usage: gbdel <branch_name>"
        return 1
    fi

    git branch -D "$1" ; git push origin --delete "$1"
}

gclone() {
    if [ -z "$1" ]; then
        echo "Usage: gclone <repo_url>"
        return 1
    fi

    local repo_name
    repo_name=$(basename "$1" .git)

    if ! git clone "$1"; then
        echo "Failed to clone repository: $1"
        return 1
    fi

    if command -v code >/dev/null 2>&1; then
        code "$repo_name"
    else
        cd "$repo_name" || return 1
    fi
}

groot() {
    local root
    root=$(git rev-parse --show-toplevel 2>/dev/null) || {
        echo "Not a git repository."
        return 1
    }

    cd "$root" || return 1
}

gck() {
    if [ -z "$1" ]; then
        echo "Usage: gck <branch_name>"
        return 1
    fi

    local branch=$1

    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
        echo "Not a git repository."
        return 1
    }

    # Existing local branch
    if git show-ref --verify --quiet "refs/heads/$branch"; then
        git checkout "$branch"
        return
    fi

    # Existing remote-tracking branch (run `git fetch` first if it is missing)
    if git show-ref --verify --quiet "refs/remotes/origin/$branch"; then
        git checkout --track "origin/$branch"
        return
    fi

    local confirm
    read -r -p "Branch '$branch' does not exist. Create it? [Y/n] " confirm
    if [[ "$confirm" =~ ^[Nn] ]]; then
        echo "Aborted."
        return 1
    fi

    git checkout -b "$branch"
}

gopen() {
    local remote=${1:-origin}
    local url web_url

    url=$(git remote get-url "$remote" 2>/dev/null) || {
        echo "No remote '$remote' found."
        return 1
    }

    if [[ "$url" =~ ^https?:// ]]; then
        # Drop any embedded credentials and the trailing .git
        web_url=$(sed -E 's#^(https?://)[^/@]+@#\1#; s#\.git/?$##' <<< "$url")
    elif [[ "$url" =~ ^(ssh://)?([^@/]+@)?[^:/]+(:[0-9]+)?[:/].+ ]]; then
        # scp-style (git@host:owner/repo.git) and ssh:// remotes
        web_url="https://$(sed -E 's#^ssh://##; s#^[^@/]+@##; s#:[0-9]+/#/#; s#:#/#; s#\.git/?$##' <<< "$url")"
    else
        echo "Cannot build a web URL from: $url"
        return 1
    fi

    echo "$web_url"
    xopen "$web_url"
}

gprune() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
        echo "Not a git repository."
        return 1
    }

    # Prune first, otherwise a stale ref cache makes "gone" meaningless
    git fetch --prune || {
        echo "Failed to fetch from the remote. Aborting."
        return 1
    }

    local current branch
    local deleted=() skipped=()
    # A gone upstream on these means the remote is broken, not that the branch is disposable
    local protected=" main master develop "

    current=$(git rev-parse --abbrev-ref HEAD)

    while read -r branch; do
        [ -n "$branch" ] || continue
        [ "$branch" != "$current" ] || continue
        if [[ "$protected" == *" $branch "* ]]; then
            continue
        fi
        # -d only, never -D: unmerged work must not disappear silently
        if git branch -d "$branch" >/dev/null 2>&1; then
            deleted+=("$branch")
        else
            skipped+=("$branch")
        fi
    done < <(git for-each-ref --format='%(refname:short) %(upstream:track)' refs/heads/ | awk '$2 == "[gone]" { print $1 }')

    if [ ${#deleted[@]} -eq 0 ] && [ ${#skipped[@]} -eq 0 ]; then
        echo "Nothing to delete: no local branch has a gone upstream."
        return 0
    fi

    if [ ${#deleted[@]} -gt 0 ]; then
        echo "Deleted ${#deleted[@]} branch(es):"
        printf '  %s\n' "${deleted[@]}"
    fi

    if [ ${#skipped[@]} -gt 0 ]; then
        echo "Skipped ${#skipped[@]} unmerged branch(es), use 'git branch -D <branch>' if you are sure:"
        printf '  %s\n' "${skipped[@]}"
    fi
}
