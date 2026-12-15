<#
.SYNOPSIS
    Discards the frames waiting to be read from the LokProgrammer.

.DESCRIPTION
    Reads frames until none arrives within the silence (250 ms by default), and discards them, a frame not from the device included.
    Waiting frames are replies left unread, even by an earlier run: replies the device still owed when the
    port closed arrive after it opens again. See protocol.md, section 5.

    It empties what has arrived, not what is still owed: a reply to a frame whose packets are still going
    out on the track can come later than 250 ms. Such a reply carries the number of its frame, which a new
    session's count, restarted at 00, can meet again.

.PARAMETER Session
    The session, as Connect-LokPort returned it.

.PARAMETER Silence
    How long nothing may arrive before it stops, in ms. 250 by default.
#>

function Clear-LokFrame {
    param($Session, [int] $Silence = 250)

    # Change the host's choice of how long to wait for a reply.
    $timeout = $Session.Serial.ReadTimeout
    $Session.Serial.ReadTimeout = $Silence

    try {
        while ($true) {
            try {
                # $null = throws the frame away.
                $null = Receive-LokFrame $Session
            } catch [System.IO.InvalidDataException] {
                # A frame not from the device: discarded like the rest.
            } catch [TimeoutException] {
                # Nothing within 250 ms: done.
                break
            }
        }
    } finally {
        # Restore the host's choice of how long to wait for a reply.
        $Session.Serial.ReadTimeout = $timeout
    }
}
