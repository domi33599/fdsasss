param([string]$Root = "build_web", [int]$Port = 8060)
# Minimal static file server for testing the Godot web export locally (127.0.0.1 only).
$root = (Resolve-Path $Root).Path
$l = New-Object System.Net.HttpListener
$l.Prefixes.Add("http://127.0.0.1:$Port/")
$l.Start()
Write-Host "Serving $root on http://127.0.0.1:$Port/"
$mime = @{ ".html"="text/html; charset=utf-8"; ".js"="application/javascript"; ".wasm"="application/wasm"; ".pck"="application/octet-stream"; ".png"="image/png" }
while ($l.IsListening) {
    $ctx = $l.GetContext()
    try {
        $p = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath.TrimStart('/'))
        if ($p -eq "") { $p = "index.html" }
        $f = [IO.Path]::GetFullPath((Join-Path $root $p))
        if ($f.StartsWith($root) -and (Test-Path $f -PathType Leaf)) {
            $b = [IO.File]::ReadAllBytes($f)
            $ext = [IO.Path]::GetExtension($f).ToLower()
            $ctx.Response.ContentType = if ($mime[$ext]) { $mime[$ext] } else { "application/octet-stream" }
            $ctx.Response.Headers.Add("Cache-Control", "no-store")
            $ctx.Response.OutputStream.Write($b, 0, $b.Length)
        } else { $ctx.Response.StatusCode = 404 }
    } catch {} finally { $ctx.Response.Close() }
}
