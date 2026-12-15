function hxy {
    param($location)

    npx -y @lalba-anthony/hexasky $location
}

function mdclean {
    param($file)

    npx -y @lalba-anthony/md-cleaner $file
}

function fzc {
    python -m filezilla_companion
}

function fzcc {
    python -m filezilla_companion --connect
}

function md2docx {
    npx -y prettier@3 --write "**/*.md"
}

function md2docx {
    param($path)

    if (-not $path) {
        Write-Host "Usage: md2docx <path>"
        return
    }

    $ErrorActionPreference = "Stop"

    $source = Resolve-Path -LiteralPath $path
    $output = [IO.Path]::ChangeExtension($source, ".docx")
    $body = [IO.File]::ReadAllBytes($source)

    Invoke-WebRequest -Method Post -Uri "https://md2-api.dev-it.app/v1/convert/default?format=docx" `
        -ContentType "text/markdown; charset=utf-8" -Body $body -OutFile $output -UseBasicParsing

    Write-Host "Written $output"
}

