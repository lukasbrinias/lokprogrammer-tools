<#
.SYNOPSIS
    Receives the next frame from the LokProgrammer.

.DESCRIPTION
    Skips bytes up to the frame's start, then reads up to its end and removes the escapes.
    Throws InvalidDataException if the frame is not from the device. See protocol.md, section 5.

.PARAMETER Session
    The session, as Connect-LokPort returned it.

.OUTPUTS
    The frame as a byte array, unescaped, without its end byte.
    Byte 3 is the sequence number of the frame it answers; the payload starts at byte 4. In a reply the payload
    is the status (byte 4, the track's state), the result (byte 5, 00 when carried out), then the data
    (protocol.md, section 6.2).
#>

function Receive-LokFrame {
    param($Session)

    # Start: skip to 7F 7F. Escaped data cannot produce it, so it marks a frame.
    $previous = -1

    while ($true) {
        # ReadByte waits for the next byte and throws a TimeoutException if none comes within the read timeout.
        $b = $Session.Serial.ReadByte()

        if ($previous -eq 0x7F -and $b -eq 0x7F) {
            break
        }

        $previous = $b
    }

    # A stray 7F just before the start makes three in a row: skip the rest.
    $b = $Session.Serial.ReadByte()

    while ($b -eq 0x7F) {
        $b = $Session.Serial.ReadByte()
    }

    # Direction: the sender, here the device.
    if ($b -ne 0x02) {
        # -f fills {0:X2} with $b as two hex digits.
        throw [System.IO.InvalidDataException]::new(('A frame from {0:X2}, not from the device.' -f $b))
    }

    # A list of bytes that grows as they arrive.
    $frame = [System.Collections.Generic.List[byte]]::new()
    $frame.Add(0x7F)
    $frame.Add(0x7F)
    $frame.Add(0x02)

    # Sequence and payload, up to the end 81. An 80 means the next byte is data. A bare 7F is data too: the
    # device sends one reply that way (section 5).
    while ($true) {
        $b = $Session.Serial.ReadByte()

        if ($b -eq 0x81) {
            break
        }

        if ($b -eq 0x80) {
            $b = $Session.Serial.ReadByte()
        }

        $frame.Add($b)
    }

    # Return the frame as a byte array, unescaped, without its end byte.
    return , $frame.ToArray()
}
