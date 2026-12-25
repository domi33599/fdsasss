# Embeds assets_32/*.png and the NeoDunggeunmo font as base64 into src/game.html -> alien_farm.html (single file)
$root = Split-Path $PSScriptRoot -Parent
$names = 'crops_a','crops_b','character','objects','icons','buildings','ground_frigia','ground_nebula','ground_volta','ground_path','soil_dry','soil_wet',
         'ui_panel','ui_frame','ui_slot','ui_slot_sel','ui_button','ui_button_hot','ui_button_gold','research_icons','aliens','alien_items','fence_post','fence_rail_h','fence_rail_v','plot_sign'
$parts = foreach ($n in $names) {
  $b = [Convert]::ToBase64String([IO.File]::ReadAllBytes("$root\assets_32\$n.png"))
  "  ${n}:'data:image/png;base64,$b'"
}
$js = "const ASSETS = {`n" + ($parts -join ",`n") + "`n};"
$font = [Convert]::ToBase64String([IO.File]::ReadAllBytes("$root\assets_font\neodgm.woff2"))
$css = "@font-face{font-family:'NeoDunggeunmo';src:url(data:font/woff2;base64,$font) format('woff2');font-display:block}"
$html = [IO.File]::ReadAllText("$root\src\game.html", [Text.Encoding]::UTF8)
$html = $html.Replace('/*__ASSETS__*/', $js).Replace('/*__FONT__*/', $css)
[IO.File]::WriteAllText("$root\alien_farm.html", $html, (New-Object Text.UTF8Encoding $false))
"built alien_farm.html ($([math]::Round((Get-Item "$root\alien_farm.html").Length/1KB)) KB)"


