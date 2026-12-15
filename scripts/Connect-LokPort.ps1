<#
.SYNOPSIS
    Opens the port to the LokProgrammer.

.DESCRIPTION
    Opens the port with the device's settings and starts the sequence number at 00; sends nothing.
    See protocol.md, sections 4 and 5.

.PARAMETER Port
    The device's serial port, such as COM7.

.OUTPUTS
    The session, for the other routines: Serial, the open port, and Sequence, the number of the next frame.
#>

function Connect-LokPort {
    param([string] $Port)

    # A serial port object for the named port; nothing is open yet.
    $serial = [System.IO.Ports.SerialPort]::new($Port)

    # The settings of protocol.md, section 4, in its order.
    $serial.BaudRate = 115200
    $serial.DataBits = 8
    $serial.Parity = 'None'
    $serial.StopBits = 'One'
    $serial.Handshake = 'None'
    $serial.DtrEnable = $false
    $serial.RtsEnable = $true

    # The host's choice, not the device's: how long to wait for a reply.
    $serial.ReadTimeout = 1000

    # Open it: from here the device can send.
    $serial.Open()

    # The session: the port and the number of the next frame, starting at 00 (protocol.md, section 5).
    return [pscustomobject] @{ Serial = $serial; Sequence = 0 }
}
