param(
    [string]$SourceIcon = "",
    [string]$HorizontalLightLogo = "",
    [string]$HorizontalDarkLogo = ""
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$RepoRoot = Split-Path -Parent $PSScriptRoot
if (-not $SourceIcon) {
    $SourceIcon = Join-Path $RepoRoot "logo-multinet.png"
}
if (-not (Test-Path -LiteralPath $SourceIcon)) {
    throw "Source icon not found: $SourceIcon"
}

$ParentLogosDir = Join-Path (Split-Path -Parent $RepoRoot) "MULTINET CONSULTING\Logos"
if (-not $HorizontalLightLogo) {
    $candidate = Join-Path $ParentLogosDir "logo-horizontal-oscuro.png"
    if (Test-Path -LiteralPath $candidate) { $HorizontalLightLogo = $candidate }
}
if (-not $HorizontalDarkLogo) {
    $candidate = Join-Path $ParentLogosDir "logo-horizontal-blanco.png"
    if (Test-Path -LiteralPath $candidate) { $HorizontalDarkLogo = $candidate }
}

function New-ResizedBitmap {
    param(
        [System.Drawing.Image]$Image,
        [int]$Width,
        [int]$Height
    )
    $bmp = New-Object System.Drawing.Bitmap($Width, $Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality

        $scale = [Math]::Min(($Width / [double]$Image.Width), ($Height / [double]$Image.Height))
        $drawW = [Math]::Max(1, [int][Math]::Round($Image.Width * $scale))
        $drawH = [Math]::Max(1, [int][Math]::Round($Image.Height * $scale))
        $offsetX = [int][Math]::Floor(($Width - $drawW) / 2.0)
        $offsetY = [int][Math]::Floor(($Height - $drawH) / 2.0)

        $rect = New-Object System.Drawing.Rectangle($offsetX, $offsetY, $drawW, $drawH)
        $g.DrawImage($Image, $rect)
    } finally {
        $g.Dispose()
    }
    return $bmp
}

function Save-PngResized {
    param(
        [System.Drawing.Image]$Image,
        [string]$OutPath,
        [int]$MaxWidth,
        [int]$MaxHeight,
        [bool]$SquareCanvas = $true
    )
    $dir = Split-Path -Parent $OutPath
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    if ($SquareCanvas) {
        $targetW = $MaxWidth
        $targetH = $MaxHeight
    } else {
        $scale = [Math]::Min(($MaxWidth / [double]$Image.Width), ($MaxHeight / [double]$Image.Height))
        $targetW = [Math]::Max(1, [int][Math]::Round($Image.Width * $scale))
        $targetH = [Math]::Max(1, [int][Math]::Round($Image.Height * $scale))
    }
    $bmp = New-ResizedBitmap -Image $Image -Width $targetW -Height $targetH
    try {
        $bmp.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $bmp.Dispose()
    }
}

function Convert-BitmapToDibBytes {
    param([System.Drawing.Bitmap]$Bitmap)
    $w = $Bitmap.Width
    $h = $Bitmap.Height
    $andStride = [int]([Math]::Ceiling($w / 32.0) * 4)
    $xorSize = $w * $h * 4
    $andSize = $andStride * $h

    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    try {
        # BITMAPINFOHEADER (40 bytes), height doubled for XOR + AND masks
        $bw.Write([uint32]40)
        $bw.Write([int32]$w)
        $bw.Write([int32]($h * 2))
        $bw.Write([uint16]1)
        $bw.Write([uint16]32)
        $bw.Write([uint32]0)
        $bw.Write([uint32]($xorSize + $andSize))
        $bw.Write([int32]0)
        $bw.Write([int32]0)
        $bw.Write([uint32]0)
        $bw.Write([uint32]0)

        # Bottom-up BGRA XOR mask
        for ($y = $h - 1; $y -ge 0; $y--) {
            for ($x = 0; $x -lt $w; $x++) {
                $c = $Bitmap.GetPixel($x, $y)
                $bw.Write([byte]$c.B)
                $bw.Write([byte]$c.G)
                $bw.Write([byte]$c.R)
                $bw.Write([byte]$c.A)
            }
        }

        # Bottom-up 1-bit AND mask (padded to 32-bit boundary per row)
        $rowBytes = New-Object byte[] $andStride
        for ($y = $h - 1; $y -ge 0; $y--) {
            [Array]::Clear($rowBytes, 0, $andStride)
            for ($x = 0; $x -lt $w; $x++) {
                $c = $Bitmap.GetPixel($x, $y)
                if ($c.A -eq 0) {
                    $byteIndex = [int][Math]::Floor($x / 8)
                    $bitIndex = 7 - ($x % 8)
                    $rowBytes[$byteIndex] = $rowBytes[$byteIndex] -bor (1 -shl $bitIndex)
                }
            }
            $bw.Write($rowBytes)
        }
        $bw.Flush()
        return ,$ms.ToArray()
    } finally {
        $bw.Dispose()
        $ms.Dispose()
    }
}

function Convert-BitmapToPngBytes {
    param([System.Drawing.Bitmap]$Bitmap)
    $ms = New-Object System.IO.MemoryStream
    try {
        $Bitmap.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        return ,$ms.ToArray()
    } finally {
        $ms.Dispose()
    }
}

function Save-IcoFile {
    param(
        [System.Drawing.Image]$Image,
        [string]$OutPath,
        [int[]]$Sizes
    )
    $dir = Split-Path -Parent $OutPath
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }

    $frames = @()
    foreach ($sz in $Sizes) {
        $bmp = New-ResizedBitmap -Image $Image -Width $sz -Height $sz
        try {
            if ($sz -ge 256) {
                $payload = Convert-BitmapToPngBytes -Bitmap $bmp
            } else {
                $payload = Convert-BitmapToDibBytes -Bitmap $bmp
            }
            $frames += [PSCustomObject]@{
                Size = $sz
                Bytes = [byte[]]$payload
            }
        } finally {
            $bmp.Dispose()
        }
    }

    $fs = [System.IO.File]::Open($OutPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write)
    $bw = New-Object System.IO.BinaryWriter($fs)
    try {
        # ICONDIR header
        $bw.Write([uint16]0)
        $bw.Write([uint16]1)
        $bw.Write([uint16]$frames.Count)

        $offset = [uint32](6 + 16 * $frames.Count)
        foreach ($frame in $frames) {
            $dimByte = if ($frame.Size -ge 256) { [byte]0 } else { [byte]$frame.Size }
            $bw.Write($dimByte)
            $bw.Write($dimByte)
            $bw.Write([byte]0)
            $bw.Write([byte]0)
            $bw.Write([uint16]1)
            $bw.Write([uint16]32)
            $bw.Write([uint32]$frame.Bytes.Length)
            $bw.Write([uint32]$offset)
            $offset += [uint32]$frame.Bytes.Length
        }

        foreach ($frame in $frames) {
            [byte[]]$buf = $frame.Bytes
            $bw.Write($buf, 0, $buf.Length)
        }
        $bw.Flush()
    } finally {
        $bw.Dispose()
        $fs.Dispose()
    }
}

$srcImg = [System.Drawing.Image]::FromFile($SourceIcon)
try {
    $multiSizes = @(16, 20, 24, 32, 40, 48, 64, 96, 128, 256)

    # Multi-DPI Windows .ico files
    Save-IcoFile -Image $srcImg -OutPath (Join-Path $RepoRoot "res\icon.ico") -Sizes $multiSizes
    Save-IcoFile -Image $srcImg -OutPath (Join-Path $RepoRoot "flutter\windows\runner\resources\app_icon.ico") -Sizes $multiSizes
    Save-IcoFile -Image $srcImg -OutPath (Join-Path $RepoRoot "flutter\assets\icon.ico") -Sizes $multiSizes

    # System tray .ico (32x32 32bpp DIB)
    Save-IcoFile -Image $srcImg -OutPath (Join-Path $RepoRoot "res\tray-icon.ico") -Sizes @(32)

    # Square PNG icons
    Save-PngResized -Image $srcImg -OutPath (Join-Path $RepoRoot "res\32x32.png") -MaxWidth 32 -MaxHeight 32
    Save-PngResized -Image $srcImg -OutPath (Join-Path $RepoRoot "res\64x64.png") -MaxWidth 64 -MaxHeight 64
    Save-PngResized -Image $srcImg -OutPath (Join-Path $RepoRoot "res\128x128.png") -MaxWidth 128 -MaxHeight 128
    Save-PngResized -Image $srcImg -OutPath (Join-Path $RepoRoot "res\128x128@2x.png") -MaxWidth 256 -MaxHeight 256
    Save-PngResized -Image $srcImg -OutPath (Join-Path $RepoRoot "res\icon.png") -MaxWidth 512 -MaxHeight 512
    Save-PngResized -Image $srcImg -OutPath (Join-Path $RepoRoot "flutter\assets\icon.png") -MaxWidth 256 -MaxHeight 256

    # Flutter sidebar banner logos (max 300x60 logical -> 600x120 @2x)
    if ($HorizontalLightLogo -and (Test-Path -LiteralPath $HorizontalLightLogo)) {
        $lightImg = [System.Drawing.Image]::FromFile($HorizontalLightLogo)
        try {
            Save-PngResized -Image $lightImg -OutPath (Join-Path $RepoRoot "flutter\assets\logo_light.png") -MaxWidth 600 -MaxHeight 120 -SquareCanvas $false
            Save-PngResized -Image $lightImg -OutPath (Join-Path $RepoRoot "flutter\assets\logo.png") -MaxWidth 600 -MaxHeight 120 -SquareCanvas $false
        } finally {
            $lightImg.Dispose()
        }
    } else {
        Save-PngResized -Image $srcImg -OutPath (Join-Path $RepoRoot "flutter\assets\logo.png") -MaxWidth 120 -MaxHeight 120
    }

    if ($HorizontalDarkLogo -and (Test-Path -LiteralPath $HorizontalDarkLogo)) {
        $darkImg = [System.Drawing.Image]::FromFile($HorizontalDarkLogo)
        try {
            Save-PngResized -Image $darkImg -OutPath (Join-Path $RepoRoot "flutter\assets\logo_dark.png") -MaxWidth 600 -MaxHeight 120 -SquareCanvas $false
        } finally {
            $darkImg.Dispose()
        }
    }
} finally {
    $srcImg.Dispose()
}

Write-Output "Multinet icons and logos generated successfully."
