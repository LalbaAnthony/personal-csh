function ocinstall { npm install -g @opencode/cli }

function oc {
    opencode @args # First argument is the initial prompt of the session
}

function ccinstall { npm install -g @anthropic-ai/claude-code }
function ccgo { Set-Location "$HOME\.claude" }
function ccusage { npx -y ccusage@latest }

function cc {
    claude @args # First argument is the initial prompt of the session
}

function ccu { 
    Start-Process 'https://claude.ai/new#settings/usage'
}

function cctn {
    claude --continue
}

function ccr {
    claude --resume
}

function cclater {
    # Wait <seconds>, then continue the most recent conversation of the current
    # directory in headless mode with <prompt>
    #   cclater 1800 "Continue the work in progress"
    param($seconds, $prompt)

    if ("$seconds" -notmatch '^[0-9]+$' -or -not $prompt -or $args.Count -gt 0) {
        Write-Host "Usage: cclater <seconds> <prompt>"
        return
    }

    Start-Sleep -Seconds ([int]$seconds)
    claude --continue -p $prompt
}

function pwclean {
    Get-ChildItem -LiteralPath .playwright-mcp -Force -ErrorAction SilentlyContinue |
        Remove-Item -Recurse -Force
}

function cscratchpad {
Get-ChildItem "$env:TEMP\claude" -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -like '*\scratchpad\*' } |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 30 LastWriteTime,
        @{n='Project';e={ ($_.FullName -split '\\claude\\')[1].Split('\')[0] }},
        @{n='Session';e={ ($_.FullName -split '\\claude\\')[1].Split('\')[1].Substring(0,8) }},
        Name, Length, FullName |
    Format-Table -AutoSize
}

function ccom {
    <#
    .SYNOPSIS
        Suggest a commit message using Claude Code (headless mode). Describes the staged
        diff when something is staged, otherwise the whole working tree including
        untracked files, so 'git add' is not required.
        The instructions live in the 'git:commit-message' skill (plugin 'git' of the
        LalbaAnthony/ai-skills marketplace); ccom fails when that skill is not loaded.
        Built for pipelines: on success, the output stream carries the one-line message
        and nothing else is written anywhere. On failure, nothing is output, stderr gets
        exactly one 'ccom: <reason>' line and $LASTEXITCODE is 1. git warnings and
        Claude Code notices are discarded, never replayed.
    .EXAMPLE
        ccom
        ccom | git commit -F -
    #>
    # 5.1 wraps redirected native stderr in ErrorRecords, which a caller's 'Stop'
    # preference would make fatal. Function scope only
    $ErrorActionPreference = 'Continue'

    $skill = 'git:commit-message'

    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    $OutputEncoding = [Text.Encoding]::UTF8

    # Straight to stderr: Write-Host lands on stdout when PowerShell runs as a child
    # process, and Write-Error adds a multi-line record around the reason
    $fail = {
        param([string]$Reason)
        [Console]::Error.WriteLine("ccom: $Reason")
        $global:LASTEXITCODE = 1
    }

    git rev-parse --is-inside-work-tree 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        & $fail 'not a git repository.'
        return
    }

    if (-not (Get-Command claude -ErrorAction SilentlyContinue)) {
        & $fail 'Claude Code CLI not found in PATH.'
        return
    }

    # Lockfiles and minified assets carry no intent worth describing
    $exclude = @('--', '.', ':(exclude)*.min.*')

    # Every git call discards stderr (on Windows, git diff warns about line endings
    # there) and is judged by its exit code instead.
    # What is staged is what will be committed, so it wins when it exists
    $diff = (git diff --cached @exclude 2>$null) -join "`n"
    if ($LASTEXITCODE -ne 0) {
        & $fail 'git diff failed.'
        return
    }
    $scope = 'staged changes'

    if ([string]::IsNullOrWhiteSpace($diff)) {
        $scope = 'working tree (nothing staged)'
        $diff = ''

        # On an unborn HEAD there is no commit to diff against yet
        git rev-parse --verify HEAD 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $diff = (git diff HEAD @exclude 2>$null) -join "`n"
            if ($LASTEXITCODE -ne 0) {
                & $fail 'git diff failed.'
                return
            }
        }

        $untracked = git ls-files --others --exclude-standard @exclude 2>$null
        if ($LASTEXITCODE -ne 0) {
            & $fail 'git ls-files failed.'
            return
        }

        # git diff never reports untracked files; synthesise one diff per file.
        # --no-index exits 1 whenever the two sides differ, i.e. always here
        foreach ($file in $untracked) {
            $diff += "`n" + ((git diff --no-index -- /dev/null $file 2>$null) -join "`n")
        }
    }

    if ([string]::IsNullOrWhiteSpace($diff)) {
        & $fail 'nothing to describe, the working tree is clean.'
        return
    }
    if ($diff.Length -gt 60000) { $diff = $diff.Substring(0, 60000) }

    # Recent history to match the repo's existing style; empty on an unborn HEAD
    $log = (git log --oneline -10 2>$null) -join "`n"

    # A slash command at the very start of the prompt loads the skill without leaving
    # it to the model. Claude Code appends piped stdin to the prompt after a newline,
    # and passes everything after the skill name, the diff included, as the skill's
    # arguments
    $prompt = @"
/$skill
The diff below covers the $scope.

Recent history:
$log

Diff:
"@

    # stream-json (which needs --verbose in print mode) is the only output format
    # that reports the loaded skills. Claude Code prints startup notices (e.g. the
    # sandbox warning) on stderr: discard them
    $out = $diff | claude -p --model haiku --output-format stream-json --verbose $prompt 2>$null
    $claudeExit = $LASTEXITCODE

    # One JSON event per line
    $events = @()
    foreach ($line in $out) {
        try {
            $events += "$line" | ConvertFrom-Json -ErrorAction Stop
        } catch {
            # Not an event: nothing but events matters on this stream
            continue
        }
    }

    # An unknown /name is answered by Claude Code itself, without querying the model,
    # so the init event's skill list is what tells a missing skill apart
    $init = $events |
        Where-Object { $_.type -eq 'system' -and $_.subtype -eq 'init' } |
        Select-Object -First 1
    if ($init -and -not (@($init.skills) -ccontains $skill)) {
        & $fail "skill '$skill' not found (plugin 'git' of the ai-skills marketplace)."
        return
    }

    if ($claudeExit -ne 0) {
        & $fail "Claude Code failed (exit $claudeExit)."
        return
    }

    if (-not $init) {
        & $fail 'Claude Code did not report its loaded skills.'
        return
    }

    $result = $events | Where-Object { $_.type -eq 'result' } | Select-Object -Last 1
    if (-not $result -or $result.is_error -ne $false) {
        & $fail 'Claude Code returned an error result.'
        return
    }

    # Keep the first line shaped like a Conventional Commits subject: drops code
    # fences, blank lines and any preamble Claude adds despite the skill. Double
    # quotes become single quotes whatever the skill obtained
    $msg = ("$($result.result)" -split "`r?`n") |
        ForEach-Object { "$_".Trim().Replace('"', "'") } |
        Where-Object { $_ -cmatch '^[a-z]+(\([^()]+\))?!?: \S' } |
        Select-Object -First 1

    if (-not $msg) {
        & $fail 'Claude Code returned no valid commit message.'
        return
    }

    $msg
}
