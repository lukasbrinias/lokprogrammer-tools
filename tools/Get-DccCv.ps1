<#
.SYNOPSIS
    Reads CVs from a decoder on an ESU LokProgrammer's programming track.

.DESCRIPTION
    Reads each CV bit by bit with RCN-216's direct-mode packets, then
    checks the value with "verify byte".
    Close the LokProgrammer software first: only one program can hold the port.
    Everything goes through Invoke-LokProgrammer.

    The sequence: procedures.md, section 1. Reading a CV: section 2.

.EXAMPLE
    ./Get-DccCv.ps1 -Port COM7 -Cv 8, 7
#>
[CmdletBinding()]
param(
    [string] $Port = 'COM7',
    [ValidateRange(1, 1024)] [int[]] $Cv = @(7, 8)
)

$ErrorActionPreference = 'Stop'

. $PSScriptRoot/LokProgrammer.ps1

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

    foreach ($number in $Cv) {
        # CV 1 is sent as 0; CVs above 256 put their two high bits into the
        # instruction byte.
        $index = $number - 1
        $high = $index -shr 8
        $low = $index -band 0xFF

        # Eight "verify bit" packets ask "is bit n zero?"; an acknowledgement
        # means it is.
        $value = 0

        for ($bit = 0; $bit -lt 8; $bit++) {
            $first = 0x78 -bor $high
            $data = 0xE0 -bor $bit           # 111K DBBB: K = 0, D = 0, BBB = bit
            $check = $first -bxor $low -bxor $data

            if (-not (Invoke-LokProgrammer -Session $session -Packet $first, $low, $data, $check -Tail 3)) {
                $value = $value -bor (1 -shl $bit)
            }
        }

        # One "verify byte" packet checks the value built from the eight bits.
        $first = 0x74 -bor $high
        $check = $first -bxor $low -bxor $value
        $confirmed = Invoke-LokProgrammer -Session $session -Packet $first, $low, $value, $check -Tail 3

        [pscustomobject] @{ CV = $number; Value = $value; Confirmed = $confirmed }
    }

    # Run-out: resets for at least 100 ms after the last window (step 5).
    Invoke-LokProgrammer -Session $session -Reset 13
} finally {
    # Off (step 6), however the read ended.
    try {
        Invoke-LokProgrammer -Session $session -Track Off
    } catch {
        Write-Warning "The track may still be on: $_"
    }

    Invoke-LokProgrammer -Session $session -Close
}
