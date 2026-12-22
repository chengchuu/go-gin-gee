function New-TestIrbJpeg([byte[]]$Jpeg, [byte[]]$Exif = @()) {
  # APP13 resource signature "BIM" followed by byte 04 instead of "8BIM".
  $irb = [Text.Encoding]::ASCII.GetBytes("Photoshop 3.0" + [char]0 + 'BIM') + [byte[]](4,4,0,0,0,0,0,0,0)
  $segment = [byte[]](255,237,0,($irb.Length + 2)) + $irb
  return ,([byte[]]($Jpeg[0..1] + $Exif + $segment + $Jpeg[2..($Jpeg.Length - 1)]))
}
