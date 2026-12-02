$ErrorActionPreference = "SilentlyContinue"

# ouvre une fenetre de commandes visible avec l'etat reseau, puis capture l'ecran
Start-Process -FilePath "cmd.exe" -ArgumentList "/k", "hostname & ipconfig & echo. & echo Poste configure - lab" -WindowStyle Maximized
Start-Sleep -Seconds 6

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$zone = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $zone.Width, $zone.Height
$graph = [System.Drawing.Graphics]::FromImage($bmp)
$graph.CopyFromScreen($zone.Location, [System.Drawing.Point]::Empty, $zone.Size)
$bmp.Save("C:\Users\jenos\ecran.png", [System.Drawing.Imaging.ImageFormat]::Png)
$graph.Dispose()
$bmp.Dispose()

Write-Output "capture terminee"
