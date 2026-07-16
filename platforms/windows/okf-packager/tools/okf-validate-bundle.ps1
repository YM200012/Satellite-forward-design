param(
  [Parameter(Mandatory = $true)]
  [string]$BundleRoot
)

$errors = New-Object System.Collections.Generic.List[string]

if (-not (Test-Path -LiteralPath $BundleRoot -PathType Container)) {
  $errors.Add("BundleRoot not found: $BundleRoot")
}

$logPath = Join-Path $BundleRoot 'log.md'
if (-not (Test-Path -LiteralPath $logPath -PathType Leaf)) {
  $errors.Add("Missing log.md at bundle root: $logPath")
}

$dirs = Get-ChildItem -LiteralPath $BundleRoot -Directory -Recurse
foreach ($dir in $dirs) {
  if ($dir.Name -ieq 'figures') { continue }
  $indexPath = Join-Path $dir.FullName 'index.md'
  if (-not (Test-Path -LiteralPath $indexPath -PathType Leaf)) {
    $errors.Add("Missing index.md: $indexPath")
  }
}

$mdFiles = Get-ChildItem -LiteralPath $BundleRoot -File -Recurse -Filter '*.md'
foreach ($file in $mdFiles) {
  if ($file.Name -ieq 'index.md') { continue }
  if ($file.Name -ieq 'log.md') { continue }

  $content = Get-Content -LiteralPath $file.FullName -Raw
  if (-not ($content -match '(?s)^---\s*\r?\n.*?\r?\n---\s*\r?\n')) {
    $errors.Add("Missing YAML frontmatter: $($file.FullName)")
    continue
  }

  $frontmatter = [regex]::Match($content, '(?s)^---\s*\r?\n(.*?)\r?\n---\s*\r?\n').Groups[1].Value
  if (-not ($frontmatter -match '(?m)^\s*type\s*:\s*\S+')) {
    $errors.Add("Frontmatter missing type: $($file.FullName)")
  }
  if (-not ($frontmatter -match '(?m)^\s*title\s*:\s*\S+')) {
    $errors.Add("Frontmatter missing title: $($file.FullName)")
  }
  if (-not ($frontmatter -match '(?m)^\s*description\s*:\s*\S+')) {
    $errors.Add("Frontmatter missing description: $($file.FullName)")
  }
}

if ($errors.Count -gt 0) {
  $errors.ToArray()
  exit 1
}

'OKF bundle validation passed.'

