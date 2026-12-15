<#
.SYNOPSIS
    Asks the LokProgrammer the queries 02 00 to 02 08.

.DESCRIPTION
    Returns the four answer bytes of each query, undecoded. Throws if a
    reply answers another frame or is refused. See protocol.md, section 6.3.2.

.PARAMETER Session
    The session, as Connect-LokPort returned it.

.OUTPUTS
    Nine byte arrays of four bytes each; the answer to 02 n is at index n.
#>

function Get-LokDevice {
    param($Session)

    # Nine byte arrays, one answer each.
    $answers = [byte[][]]::new(9)

    # 02 and an index, 00 to 08: protocol.md, section 6.3.2.
    for ($index = 0; $index -le 8; $index++) {
        $sent = Send-LokFrame $Session @(0x02, $index)
        $reply = Receive-LokFrame $Session

        # The reply to this frame (section 5), and carried out (section 6.2).
        if ($reply[3] -ne $sent[3] -or $reply[5] -ne 0x00) {
            throw ('02 {0:X2} answered {1}' -f $index, [Convert]::ToHexString($reply))
        }

        # The four data bytes, after the frame's header, status and result.
        $answers[$index] = $reply[6..9]
    }

    # Return the nine answers, 02 00 to 02 08.
    return , $answers
}
