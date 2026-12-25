# Converts flat Codex images in assets_raw/ into 32px pixel atlases in assets_32/
$root = Split-Path $PSScriptRoot -Parent
Add-Type -Path "$PSScriptRoot\SpriteProc.cs" -ReferencedAssemblies System.Drawing
$raw = "$root\assets_raw"; $out = "$root\assets_32"
$prev = "$root\assets_32\preview"
New-Item -ItemType Directory -Force $prev | Out-Null
function Do-One($name, [scriptblock]$f) {
  if (Test-Path "$raw\$name.png") { $r = & $f; "$name : $r"; [SpriteProc]::Preview("$out\$name.png", "$prev\$name.png", 6) }
  else { "$name : (missing)" }
}
foreach ($g in 'ground_frigia','ground_nebula','ground_volta','ground_path') { Do-One $g { [SpriteProc]::Texture("$raw\$g.png", "$out\$g.png", 128) } }
foreach ($g in 'soil_dry','soil_wet') { Do-One $g { [SpriteProc]::Texture("$raw\$g.png", "$out\$g.png", 32) } }
# crops: per-row uniform scale for growth stages, produce column fitted separately, bottom anchored
foreach ($g in 'crops_a','crops_b') { Do-One $g { [SpriteProc]::Sheet("$raw\$g.png", "$out\$g.png", 4, 5, 32, "row", "bottom", $true, 1) } }
Do-One 'character' { [SpriteProc]::Sheet("$raw\character.png", "$out\character.png", 4, 4, 32, "all", "bottom", $false, 1) }
Do-One 'objects'   { [SpriteProc]::Sheet("$raw\objects.png", "$out\objects.png", 4, 4, 32, "each", "bottom", $false, 1) }
Do-One 'icons'     { [SpriteProc]::Sheet("$raw\icons.png", "$out\icons.png", 4, 4, 32, "each", "center", $false, 2) }
foreach ($u in @(@('ui_panel',48,48),@('ui_frame',32,32),@('ui_button',48,18),@('ui_button_hot',48,18),@('ui_button_gold',48,18),@('ui_slot',32,32),@('ui_slot_sel',32,32),@('ui_tab',32,16),@('fence_post',8,16),@('fence_rail_h',32,9),@('fence_rail_v',5,32))) {
  $n=$u[0]; Do-One $n { [SpriteProc]::Fit("$raw\$n.png", "$out\$n.png", $u[1], $u[2]) }
}
Do-One 'research_icons' { [SpriteProc]::Sheet("$raw\research_icons.png", "$out\research_icons.png", 5, 5, 32, "each", "center", $false, 1) }
Do-One 'aliens' { [SpriteProc]::Sheet("$raw\aliens.png", "$out\aliens.png", 4, 4, 32, "all", "bottom", $false, 1) }
if (Test-Path "$raw\aliens.png") { [SpriteProc]::Sheet("$raw\aliens.png", "$out\alien_items.png", 4, 4, 32, "each", "bottom", $false, 1) | Out-Null; [SpriteProc]::Preview("$out\alien_items.png", "$prev\alien_items.png", 6) }
Do-One 'buildings' { [SpriteProc]::Sheet("$raw\buildings.png", "$out\buildings.png", 2, 2, 64, "each", "bottom", $false, 1) }


Do-One 'plot_sign' { [SpriteProc]::Sheet("$raw\plot_sign.png", "$out\plot_sign.png", 1, 1, 32, "each", "bottom", $false, 1) }
