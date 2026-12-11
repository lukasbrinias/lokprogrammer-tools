<#
.SYNOPSIS
    Reads CVs from a decoder on an ESU LokProgrammer's programming track.

.DESCRIPTION
    Reference implementation of protocol.md, section 10.1 and 10.2.
    Close the LokProgrammer software first: only one program can hold the port.

.EXAMPLE
    ./Get-Cv.ps1 -Port COM7 -Cv 8, 7
#>
[CmdletBinding()]
param(
    [string] $Port = 'COM7',
    [int[]]  $Cv = @(8, 7)
)

$ErrorActionPreference = 'Stop'
$script:Sequence = 0

# Frame: protocol.md, section 5.
function Write-LokFrame {
    param([System.IO.Ports.SerialPort] $Serial, [byte[]] $Payload)

    $seq = $script:Sequence
    $script:Sequence = ($seq + 1) % 0x7F
    $escaped = foreach ($b in $Payload) {
        if ($b -ge 0x7F -and $b -le 0x81) { 0x80 }
        $b
    }
    [byte[]] $frame = @(0x7F, 0x7F, 0x01, $seq) + $escaped + @(0x81)
    $Serial.Write($frame, 0, $frame.Length)
    Write-Verbose ('TX {0}' -f [Convert]::ToHexString($frame))
    return $seq
}

# Reads a frame and returns the sequence number and payload.
function Read-LokFrame {
    param([System.IO.Ports.SerialPort] $Serial)

    $reply = [System.Collections.Generic.List[byte]]::new()
    while ($true) {
        $b = $Serial.ReadByte()
        if ($b -eq 0x80) { $reply.Add([byte] $Serial.ReadByte()); continue }
        $reply.Add([byte] $b)
        if ($b -eq 0x81) { break }
    }
    Write-Verbose ('RX {0}' -f [Convert]::ToHexString($reply.ToArray()))
    [pscustomobject] @{
        Sequence = $reply[3]
        Payload  = $reply.GetRange(4, $reply.Count - 5).ToArray()
    }
}

# Sends the frames back to back, then waits for one reply each.
function Send-LokFrame {
    param([System.IO.Ports.SerialPort] $Serial, [byte[][]] $Payloads)

    $sent = foreach ($p in $Payloads) { Write-LokFrame $Serial $p }
    $replies = [System.Collections.Generic.List[byte[]]]::new()
    while ($replies.Count -lt $Payloads.Count) {
        $reply = Read-LokFrame $Serial
        if ($reply.Sequence -eq @($sent)[$replies.Count]) { $replies.Add($reply.Payload) }
    }
    return , $replies
}

# Service-mode packets: protocol.md, sections 9.1 to 9.3.
function New-DccFrame {
    param([byte[]] $Head, [byte[]] $Packet)
    return , [byte[]] (@(0x34, 0x3A, 0x64, 0x12, 0x02) + $Head + $Packet)
}

$Reset = New-DccFrame @(0x01, 0x00) @(0x00, 0x00, 0x00)

# Acknowledgement: protocol.md, section 10.2.
function Test-DccAck {
    param([System.IO.Ports.SerialPort] $Serial, [byte] $Instruction, [int] $CvNumber, [byte] $Data)

    $index = $CvNumber - 1
    [byte] $first  = $Instruction -bor ($index -shr 8)
    [byte] $second = $index -band 0xFF
    [byte] $check  = $first -bxor $second -bxor $Data
    $verify  = New-DccFrame @(0x05, 0x05) @($first, $second, $Data, $check)
    $replies = Send-LokFrame $Serial @($verify, $Reset, $Reset, $Reset)
    return $replies[0][-1] -ne 0x00
}

# Reading a CV: protocol.md, section 10.2.
function Get-DccCv {
    param([System.IO.Ports.SerialPort] $Serial, [int] $CvNumber)

    $value = 0
    for ($bit = 0; $bit -lt 8; $bit++) {
        if (-not (Test-DccAck $Serial 0x78 $CvNumber (0xE0 -bor $bit))) { $value = $value -bor (1 -shl $bit) }
    }
    [pscustomobject] @{ CV = $CvNumber; Value = $value; Confirmed = (Test-DccAck $Serial 0x74 $CvNumber $value) }
}

$serial = [System.IO.Ports.SerialPort]::new($Port, 115200, 'None', 8, 'One')
$serial.RtsEnable = $true
$serial.Open()

# Session: protocol.md, section 10.1.
try {
    $serial.ReadTimeout = 250
    for ($try = 1; $true; $try++) {
        try { $null = Send-LokFrame $serial @(, [byte[]] @(0x01)); break }
        catch { if ($_.Exception.InnerException -isnot [TimeoutException] -or $try -ge 10) { throw } }
    }
    $serial.ReadTimeout = 1000

    foreach ($payload in @(@(0x00), @(0x01))) { $null = Send-LokFrame $serial @(, [byte[]] $payload) }
    for ($i = 0; $i -le 8; $i++) { $null = Send-LokFrame $serial @(, [byte[]] @(0x02, $i)) }

    $null = Send-LokFrame $serial @(, [byte[]] @(0x10, 0x02, 0x00, 0x28, 0x19))
    $null = Send-LokFrame $serial @(, [byte[]] @(0x14, 0x01, 0x0C, 0x05))
    1..3 | ForEach-Object { $null = Send-LokFrame $serial @($Reset, $Reset, $Reset, $Reset, $Reset) }

    foreach ($n in $Cv) { Get-DccCv $serial $n }
}
finally {
    try { $null = Send-LokFrame $serial @(, [byte[]] @(0x10, 0x00, 0x00, 0x00, 0x00)) } catch { }
    $serial.Close()
}
