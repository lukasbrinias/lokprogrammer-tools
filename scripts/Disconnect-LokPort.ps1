<#
.SYNOPSIS
    Closes the port to the LokProgrammer.

.DESCRIPTION
    Closes the port and nothing else. The track stays as it is, on included, until a host switches it off.
    Replies received but unread are lost; replies the device still owes arrive after the port opens again,
    where Clear-LokFrame discards them. See protocol.md, sections 5 and 6.3.3.

.PARAMETER Session
    The session, as Connect-LokPort returned it.
#>

function Disconnect-LokPort {
    param($Session)

    # Close the port, and nothing else.
    $Session.Serial.Close()
}
