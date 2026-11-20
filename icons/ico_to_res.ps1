param(
  [Parameter(Mandatory)][string]$IcoPath,
  [Parameter(Mandatory)][string]$ResPath,
  [Parameter(Mandatory)][string]$Name,     # icon group resource name, e.g. PAUSEDICON
  [int]$FirstId = 201                      # RT_ICON ids; keep clear of the main icon's ids (1..n)
)
# Converts a .ico file into a compiled .res (RT_ICON images + one RT_GROUP_ICON) without needing
# a resource compiler. Delphi's brcc32 can't read icons with PNG-compressed images, and cgrc needs
# the Windows SDK's rc.exe. Usage:
#   pwsh icons\ico_to_res.ps1 -IcoPath icons\noscr_paused.ico -ResPath noscr_icons.res -Name PAUSEDICON
$ErrorActionPreference = 'Stop'

function Write-NameOrId([System.IO.BinaryWriter]$w, $value) {
  if ($value -is [int]) { $w.Write([uint16]0xFFFF); $w.Write([uint16]$value) }
  else { foreach ($ch in $value.ToUpperInvariant().ToCharArray()) { $w.Write([uint16]$ch) }; $w.Write([uint16]0) }
}

function Write-Resource([System.IO.BinaryWriter]$out, $type, $name, [byte[]]$data, [uint16]$flags) {
  $ms = [System.IO.MemoryStream]::new(); $h = [System.IO.BinaryWriter]::new($ms)
  $h.Write([uint32]$data.Length); $h.Write([uint32]0)          # DataSize, HeaderSize (patched below)
  Write-NameOrId $h $type; Write-NameOrId $h $name
  while ($ms.Length % 4) { $h.Write([byte]0) }
  $h.Write([uint32]0); $h.Write([uint16]$flags); $h.Write([uint16]0)   # DataVersion, MemoryFlags, LanguageId (neutral)
  $h.Write([uint32]0); $h.Write([uint32]0)                             # Version, Characteristics
  $h.Flush(); $hdr = $ms.ToArray()
  [BitConverter]::GetBytes([uint32]$hdr.Length).CopyTo($hdr, 4)
  $out.Write($hdr); $out.Write($data)
  for ($i = $data.Length; $i % 4; $i++) { $out.Write([byte]0) }
}

$ico = [System.IO.File]::ReadAllBytes((Resolve-Path $IcoPath))
$count = [BitConverter]::ToUInt16($ico, 4)
if ([BitConverter]::ToUInt16($ico, 2) -ne 1 -or $count -eq 0) { throw "$IcoPath is not an icon file" }

$fs = [System.IO.File]::Create($ResPath)
$out = [System.IO.BinaryWriter]::new($fs)
Write-Resource $out 0 0 ([byte[]]::new(0)) 0        # the empty entry every .res file starts with

$group = [System.IO.MemoryStream]::new(); $g = [System.IO.BinaryWriter]::new($group)
$g.Write([uint16]0); $g.Write([uint16]1); $g.Write([uint16]$count)
for ($i = 0; $i -lt $count; $i++) {
  $e = 6 + 16 * $i
  $size = [BitConverter]::ToUInt32($ico, $e + 8)
  $offset = [BitConverter]::ToUInt32($ico, $e + 12)
  $image = [byte[]]::new($size); [Array]::Copy($ico, $offset, $image, 0, $size)
  Write-Resource $out 3 ($FirstId + $i) $image 0x1010                  # RT_ICON
  $g.Write($ico, $e, 12)                                               # width..bytesInRes, as in the .ico
  $g.Write([uint16]($FirstId + $i))
}
$g.Flush()
Write-Resource $out 14 $Name $group.ToArray() 0x1030                  # RT_GROUP_ICON
$out.Close()
"Wrote $ResPath ($count images, group '$Name', ids $FirstId..$($FirstId + $count - 1))"
