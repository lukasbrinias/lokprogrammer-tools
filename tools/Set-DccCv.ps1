<#
.SYNOPSIS
    Writes CVs to a decoder on an ESU LokProgrammer's programming track.

.DESCRIPTION
    Writes each CV with RCN-216's direct-mode "write byte" packet, then checks it with "verify byte".
    Close the LokProgrammer software first: only one program can hold the port.
    Everything goes through Invoke-LokProgrammer.

    The sequence: procedures.md, section 1. Writing a CV: section 3.

    CV 7 and CV 8 hold the decoder's version and maker and cannot be changed; a write to them is a command, and a
    write to CV 8 resets the decoder. RCN-216 gives them a 1 s window, and nothing reads back, so they are not verified.

.EXAMPLE
    ./Set-DccCv.ps1 -Port COM7 -Cv 29 -Value 6

.EXAMPLE
    ./Set-DccCv.ps1 -Cv 3, 4 -Value 10, 12
#>
[CmdletBinding()]
param(
    [string] $Port = 'COM7',
    [Parameter(Mandatory)] [ValidateRange(1, 1024)] [int[]] $Cv,
    [Parameter(Mandatory)] [ValidateRange(0, 255)] [int[]] $Value
)

$ErrorActionPreference = 'Stop'

. $PSScriptRoot/LokProgrammer.ps1

# Checked before the port opens: nothing is sent for a call that cannot be carried out.
if ($Cv.Count -ne $Value.Count) {
    throw '-Cv and -Value need the same number of items: each CV gets its value.'
}

$session = Invoke-LokProgrammer -Port $Port

try {
    # Off for at least 1 s: the track may still be on from an earlier session (step 1).
    Invoke-LokProgrammer -Session $session -Track Off
    Start-Sleep -Seconds 1

    # Setup (step 2): the programming track at 400 mA, as ESU's software sends it, and acknowledgement detection.
    Invoke-LokProgrammer -Session $session -Track Programming -Current 400
    Invoke-LokProgrammer -Session $session -Acknowledgement

    # Power-on resets (step 3), with the 3 that open the first command sequence.
    Invoke-LokProgrammer -Session $session -Reset 28

    for ($i = 0; $i -lt $Cv.Count; $i++) {
        # CV 1 is sent as 0; CVs above 256 put their two high bits into the
        # instruction byte.
        $index = $Cv[$i] - 1
        $high = $index -shr 8
        $low = $index -band 0xFF

        # Not $value: names ignore case, and that is the -Value parameter.
        $byte = $Value[$i]

        # One "write byte" packet, 0111 11AA: the decoder stores the byte. Its window is 100 ms, which is 9 resets after
        # the command; 1 s for CV 7 and CV 8, which is 126 (section 1, step 4).
        if ($Cv[$i] -eq 7 -or $Cv[$i] -eq 8) {
            $tail = 126
        } else {
            $tail = 9
        }

        $first = 0x7C -bor $high
        $check = $first -bxor $low -bxor $byte
        $acknowledged = Invoke-LokProgrammer -Session $session -Packet $first, $low, $byte, $check -Tail $tail

        # CV 7 and CV 8 keep their value, so there is nothing to check: Confirmed is $null.
        $confirmed = $null

        # One "verify byte" packet checks what was stored. A write is acknowledged once the decoder has stored
        # the value, which can be after the command packets, where the device does not listen (unknowns.md,
        # section 3.6): Acknowledged can be false for a write that worked. Confirmed is the check.
        if ($Cv[$i] -ne 7 -and $Cv[$i] -ne 8) {
            $first = 0x74 -bor $high
            $check = $first -bxor $low -bxor $byte
            $confirmed = Invoke-LokProgrammer -Session $session -Packet $first, $low, $byte, $check -Tail 3
        }

        [pscustomobject] @{ CV = $Cv[$i]; Value = $byte; Acknowledged = $acknowledged; Confirmed = $confirmed }
    }

    # Run-out: resets for at least 100 ms after the last window (step 5).
    Invoke-LokProgrammer -Session $session -Reset 13
} finally {
    # Off (step 6), however the write ended.
    try {
        Invoke-LokProgrammer -Session $session -Track Off
    } catch {
        Write-Warning "The track may still be on: $_"
    }

    Invoke-LokProgrammer -Session $session -Close
}
