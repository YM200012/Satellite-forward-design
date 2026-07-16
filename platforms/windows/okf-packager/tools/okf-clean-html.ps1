param(
  [Parameter(Mandatory = $true)]
  [string]$InputHtmlPath,

  [Parameter(Mandatory = $true)]
  [string]$OutputPath
)

$html = Get-Content -Raw -LiteralPath $InputHtmlPath

$footnotesStart = [regex]::Match($html, '(?is)<hr[^>]*>\s*<a\s+name="foot1\)"')
if ($footnotesStart.Success) {
  $html = $html.Substring(0, $footnotesStart.Index)
}

$html = [regex]::Replace($html, '(?is)<sup[^>]*>\s*<a[^>]*href="#foot\d+%29"[^>]*>.*?</a>\s*</sup>', '')
$html = [regex]::Replace($html, '(?is)\bRef\.\s*<a[^>]*href="#@[^"]+"[^>]*>\s*\d+\)\s*</a>', '')
$html = [regex]::Replace($html, '(?is)<a[^>]*href="#@[^"]+"[^>]*>\s*\d+\)\s*</a>', '')

$doc = New-Object -ComObject 'HTMLFile'
$doc.IHTMLDocument2_write($html)
$doc.close()

$out = New-Object System.Collections.Generic.List[string]

$body = $doc.body
$firstHeadingEmitted = $false

for ($i = 0; $i -lt $body.childNodes.length; $i++) {
  $node = $body.childNodes.item($i)
  if ($null -eq $node) { continue }
  if ($node.nodeType -ne 1) { continue }

  $tag = $node.tagName
  if ($tag -eq 'P') {
    $inner = [string]$node.innerHTML
    $className = [string]$node.className
    $nodeId = [string]$node.id

    $imgs = $node.getElementsByTagName('img')
    if ($imgs.length -gt 0) {
      for ($j = 0; $j -lt $imgs.length; $j++) {
        $img = $imgs.item($j)
        if ($null -eq $img) { continue }
        $src = [string]$img.src
        $alt = [string]$img.alt
        if ([string]::IsNullOrWhiteSpace($src)) { continue }
        if ($src -match '^about:') { $src = $src.Substring(6) }
        if ([string]::IsNullOrWhiteSpace($alt)) { $alt = $src }
        $out.Add("![$alt]($src)")
        $out.Add("")
      }
      continue
    }

    $text = [string]$node.innerText
    if ([string]::IsNullOrWhiteSpace($text)) { continue }
    $text = ($text -replace '\s+', ' ').Trim()
    $text = [regex]::Replace($text, '^\d+\)\s*', '')
    $text = [regex]::Replace($text, '(?<=\s)\d+\)(?=\s|$)', '')
    $text = [regex]::Replace($text, '\bRef\.\s*\d+\)', '')
    $text = ($text -replace '\s+', ' ').Trim()
    if ([string]::IsNullOrWhiteSpace($text)) { continue }

    if ($text -match '^[\u2022\u00B7]\s*') {
      $text = '- ' + ($text -replace '^[\u2022\u00B7]\s*', '')
    } elseif (($className -in @('CLASS_4', 'CLASS_9')) -and ($text -match '^-+\s*')) {
      $text = '- ' + ($text -replace '^-+\s*', '')
    }

    if (-not $firstHeadingEmitted -and ($className -eq 'CLASS_11' -or $nodeId -match '\.1$' -or $inner -match 'size="\\+1"')) {
      $out.Add("# $text")
      $out.Add("")
      $firstHeadingEmitted = $true
      continue
    }

    if ($text -match '^Table\s+\d+:' ) {
      $out.Add("### $text")
      $out.Add("")
      continue
    }

    if ($text -match '^Figure\s+\d+:' ) {
      $out.Add("### $text")
      $out.Add("")
      continue
    }

    if ($inner -match 'size="\\+1"' -or $className -eq 'CLASS_8') {
      $out.Add("## $text")
      $out.Add("")
      continue
    }

    $out.Add($text)
    $out.Add("")
    continue
  }

  if ($tag -eq 'TABLE') {
    $tableHtml = [string]$node.outerHTML
    $tableHtml = [regex]::Replace($tableHtml, '(?is)<sup[^>]*>\s*<a[^>]*href="#foot\d+%29"[^>]*>.*?</a>\s*</sup>', '')
    $out.Add($tableHtml)
    $out.Add("")
    continue
  }
}

$final = ($out.ToArray() -join "`n").Trim() + "`n"
Set-Content -LiteralPath $OutputPath -Value $final -Encoding UTF8

