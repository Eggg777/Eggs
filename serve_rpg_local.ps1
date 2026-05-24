$RootPath = $PSScriptRoot
$Port = 8130
$LogPath = Join-Path $RootPath "serve_rpg_local.log"

function Write-Log {
  param([string]$Message)
  Add-Content -LiteralPath $LogPath -Value "$(Get-Date -Format s) $Message"
}

function Send-Response {
  param(
    [System.Net.Sockets.NetworkStream]$Stream,
    [string]$Status,
    [string]$ContentType,
    [byte[]]$Body
  )

  $header = "HTTP/1.1 $Status`r`nContent-Type: $ContentType`r`nContent-Length: $($Body.Length)`r`nConnection: close`r`n`r`n"
  $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($header)
  $Stream.Write($headerBytes, 0, $headerBytes.Length)
  if ($Body.Length -gt 0) {
    $Stream.Write($Body, 0, $Body.Length)
  }
}

try {
  $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Parse("127.0.0.1"), $Port)
  $listener.Start()
  Write-Log "started http://127.0.0.1:$Port/"

  while ($true) {
    $client = $listener.AcceptTcpClient()
    try {
      $stream = $client.GetStream()
      $reader = [System.IO.StreamReader]::new($stream, [System.Text.Encoding]::ASCII, $false, 1024, $true)
      $requestLine = $reader.ReadLine()

      while ($true) {
        $line = $reader.ReadLine()
        if ($null -eq $line -or $line -eq "") { break }
      }

      if ($requestLine -notmatch "^GET\s+(\S+)") {
        Send-Response $stream "405 Method Not Allowed" "text/plain; charset=utf-8" ([System.Text.Encoding]::UTF8.GetBytes("Method Not Allowed"))
        continue
      }

      $rawPath = $matches[1].Split("?")[0]
      $relativePath = [System.Uri]::UnescapeDataString($rawPath.TrimStart("/")).Replace("/", [System.IO.Path]::DirectorySeparatorChar)
      if ([string]::IsNullOrWhiteSpace($relativePath)) {
        $relativePath = "index.html"
      }

      $rootFull = [System.IO.Path]::GetFullPath($RootPath)
      $fullPath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($rootFull, $relativePath))

      if (-not $fullPath.StartsWith($rootFull) -or -not [System.IO.File]::Exists($fullPath)) {
        Send-Response $stream "404 Not Found" "text/plain; charset=utf-8" ([System.Text.Encoding]::UTF8.GetBytes("Not Found"))
        continue
      }

      $extension = [System.IO.Path]::GetExtension($fullPath).ToLowerInvariant()
      $contentType = switch ($extension) {
        ".html" { "text/html; charset=utf-8" }
        ".css" { "text/css; charset=utf-8" }
        ".js" { "application/javascript; charset=utf-8" }
        ".json" { "application/json; charset=utf-8" }
        default { "application/octet-stream" }
      }

      Send-Response $stream "200 OK" $contentType ([System.IO.File]::ReadAllBytes($fullPath))
    } catch {
      Write-Log "request error: $($_.Exception.Message)"
    } finally {
      $client.Close()
    }
  }
} catch {
  Write-Log "server error: $($_.Exception.ToString())"
  throw
}
