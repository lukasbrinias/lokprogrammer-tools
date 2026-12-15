<#
.SYNOPSIS
    Sends one frame to the LokProgrammer.

.DESCRIPTION
    Wraps the payload in a frame, see protocol.md, section 5.

.PARAMETER Session
    The session, as Connect-LokPort returned it. Its sequence number moves on by one.

.PARAMETER Payload
    The command and its bytes, unescaped.

.OUTPUTS
    The frame as sent, escapes and end byte included.
    Byte 3 is its sequence number; the device's reply carries the same one.
#>

function Send-LokFrame {
    param($Session, [byte[]] $Payload)

    # The sequence number, 00 to 7E, is the number of the frame sent.
    $seq = $Session.Sequence
    $Session.Sequence = ($seq + 1) % 0x7F

    # Room for every payload byte escaped, plus the four header bytes and the end.
    $frame = [byte[]]::new(2 * $Payload.Length + 5)

    # Start: a frame begins.
    $frame[0] = 0x7F
    $frame[1] = 0x7F

    # Direction: the sender, here the host.
    $frame[2] = 0x01

    # Sequence: 00 to 7E; the reply carries the same number.
    $frame[3] = $seq
    $n = 4

    # Payload: a 7F, 80 or 81 goes out with 80 in front of it.
    foreach ($b in $Payload) {
        if ($b -ge 0x7F -and $b -le 0x81) {
            $frame[$n] = 0x80
            $n++
        }

        $frame[$n] = $b
        $n++
    }

    # End: the frame ends.
    $frame[$n] = 0x81
    $n++

    # Send it, and return the frame as sent, escapes and end byte included.
    $Session.Serial.Write($frame, 0, $n)

    # Return the frame as sent, escapes and end byte included.
    return , [byte[]] $frame[0..($n - 1)]
}
