<#
.SYNOPSIS
    Sets the LokProgrammer's track or its acknowledgement detection.

.DESCRIPTION
    -Track sends one 10 frame: off, or the main or programming track with a current. "Track" is the device's
    output, as in protocol.md; what is connected to it is not the device's to know. To change the mode or the
    current, set the track off first: while the track is on, the device refuses any 10 but off.
    See protocol.md, section 6.3.3.

    -Acknowledgement switches on acknowledgement detection with 14 01 0C 05, the one payload of 14 known.
    Without it, the device finds no acknowledgement. It probably sets the detection to RCN-216's 60 mA
    (0C, in steps of 5 mA) for 5 ms (05); what 01 means is unknown, and no payload that switches it off is
    known. The device cannot report the setting: Get-LokDevice does not read it back. Whether the setting
    survives the track going off, a port close or a power cycle has not been tested.
    See protocol.md, section 6.3.4.

    Throws if the reply answers another frame or is refused.

.PARAMETER Session
    The session, as Connect-LokPort returned it.

.PARAMETER Track
    Off, Main or Programming. Off is accepted in any state.

.PARAMETER Current
    With Main or Programming: the maximum current in mA, in steps of 10; the device takes a tenth of it. It
    accepts 0 to 1120 mA on the main track and 0 to 400 mA on the programming track: protocol.md, section 6.3.3.

.PARAMETER Acknowledgement
    Switches on acknowledgement detection, which reads need (procedures.md, section 1).

.EXAMPLE
    Set-LokDevice $session -Track Off
    Set-LokDevice $session -Track Programming -Current 400
    Set-LokDevice $session -Acknowledgement
#>

function Set-LokDevice {
    # A call may use the parameters of one set only: -Track with -Current, or -Acknowledgement.
    param(
        [Parameter(Position = 0)] $Session,
        [Parameter(Mandatory, ParameterSetName = 'Track')] [ValidateSet('Off', 'Main', 'Programming')] [string] $Track,
        [Parameter(ParameterSetName = 'Track')] [ValidateRange(0, 1120)] [int] $Current,
        [Parameter(Mandatory, ParameterSetName = 'Acknowledgement')] [switch] $Acknowledgement
    )

    if ($Current % 10 -ne 0) {
        throw "The current goes in steps of 10 mA; not $Current."
    }

    if ($Acknowledgement) {
        # 14 01 0C 05: section 6.3.4.
        $payload = 0x14, 0x01, 0x0C, 0x05
    } elseif ($Track -eq 'Off') {
        # $PSBoundParameters holds what the caller passed: true if -Current was written.
        if ($PSBoundParameters.ContainsKey('Current')) {
            throw 'Off takes no current.'
        }

        # 10 00 00 00 00.
        $payload = 0x10, 0x00, 0x00, 0x00, 0x00
    } else {
        if (-not $PSBoundParameters.ContainsKey('Current')) {
            throw "$Track needs a current."
        }

        # The parameter allows the main track's 1120 mA; the programming track stops at 400 mA.
        if ($Track -eq 'Programming' -and $Current -gt 400) {
            throw 'The programming track takes up to 400 mA.'
        }

        # 10, mode, 00, current, 19: mode 01 for the main track, 02 for the programming track.
        $code = if ($Track -eq 'Main') { 0x01 } else { 0x02 }
        $payload = 0x10, $code, 0x00, ($Current / 10), 0x19
    }

    # Send the frame and receive the reply.
    $sent = Send-LokFrame $Session $payload
    $reply = Receive-LokFrame $Session

    # The reply to this frame (section 5), and carried out (section 6.2).
    if ($reply[3] -ne $sent[3] -or $reply[5] -ne 0x00) {
        throw ('{0:X2} answered {1}' -f $payload[0], [Convert]::ToHexString($reply))
    }
}
