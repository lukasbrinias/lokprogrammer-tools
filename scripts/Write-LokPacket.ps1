<#
.SYNOPSIS
    Puts DCC or Motorola packets on the LokProgrammer's track.

.DESCRIPTION
    DCC: sends up to 8 packets, each in a 34 frame of its own, all before reading any reply. The device queues
    them, so the track carries them back to back (protocol.md, section 5). Then receives one reply per frame and
    reports, for each frame with a listening window, whether a decoder acknowledged its packet.
    Once its queue is empty, the device repeats the last packet until the next one arrives (section 6.5.3):
    end a call with resets where a repeat of its last packet would matter.
    Motorola: sends one packet in one 30 frame; Motorola has no acknowledgement.
    Receives every reply before checking any, then throws on the first that answers another frame or is
    refused. See protocol.md, sections 5, 6.4 and 6.5.

.PARAMETER Session
    The session, as Connect-LokPort returned it.

.PARAMETER Dcc
    DCC packets.

.PARAMETER Motorola
    A Motorola packet, MM2.

.PARAMETER Mode
    DCC only. Main or Programming: sets the packets' bit lengths.

.PARAMETER Frame
    DCC only. One to 8 frames, each a hashtable of three keys:
    Repeat, how many times the packet goes on the track;
    Window, how long the device listens for an acknowledgement: about 2,4 ms per step, each time the packet goes
    on the track; 0 for not at all;
    Packet, the packet, its checksum included.

.PARAMETER Packet
    Motorola only. The three packet bytes.

.OUTPUTS
    DCC: one value per frame, in order: $true if a decoder acknowledged its packet, $false if not, $null for a
    frame with Window 0.
    Motorola: nothing.

.EXAMPLE
    The first command sequence after power-on, procedures.md, section 1: 3 resets, verify bit 7 of CV 8 five times, 3 resets.

    $reset = 0x00, 0x00, 0x00
    $acks = Write-LokPacket $session -Dcc -Mode Programming -Frame @(
        @{ Repeat = 3; Window = 0; Packet = $reset },
        @{ Repeat = 5; Window = 5; Packet = 0x78, 0x07, 0xEF, 0x90 },
        @{ Repeat = 3; Window = 0; Packet = $reset }
    )
    $acks[1]
#>

function Write-LokPacket {
    # A call uses the parameters of one set only: -Dcc with -Mode and -Frame, or -Motorola with -Packet.
    # A [switch] is a flag: true when the caller writes it. A [hashtable] is a set of named values,
    # @{ Repeat = 5; Window = 0; Packet = ... }, and $Frame[0].Repeat reads one of them.
    param(
        # Positional, as in the other routines: a function with parameter sets gives no position by itself.
        [Parameter(Position = 0)] $Session,
        [Parameter(Mandatory, ParameterSetName = 'Dcc')] [switch] $Dcc,
        [Parameter(Mandatory, ParameterSetName = 'Motorola')] [switch] $Motorola,
        [Parameter(Mandatory, ParameterSetName = 'Dcc')] [ValidateSet('Main', 'Programming')] [string] $Mode,
        [Parameter(Mandatory, ParameterSetName = 'Dcc')]
        [ValidateCount(1, 8)] [hashtable[]] $Frame,
        [Parameter(Mandatory, ParameterSetName = 'Motorola')] [byte[]] $Packet
    )

    if ($Motorola) {
        # Command, then six bytes sent as ESU's software sends them, then the packet: section 6.4.
        $payloads = [byte[][]]::new(1)
        $payloads[0] = [byte[]] (@(0x30, 0x1A, 0xB6, 0x14, 0x0A, 0x02, 0x12) + $Packet)
    } else {
        # Settings, section 6.5: the half-bit length of a 1 and of a 0 in µs, a byte whose meaning is not known
        # (unknowns.md, section 3.1), the mode as in 10.
        if ($Mode -eq 'Main') {
            $settings = 0x3A, 0x74, 0x14, 0x01
        } else {
            $settings = 0x3A, 0x64, 0x12, 0x02
        }

        foreach ($entry in $Frame) {
            if (-not ($entry.ContainsKey('Repeat') -and $entry.ContainsKey('Window') -and $entry.ContainsKey('Packet'))) {
                throw 'A frame needs Repeat, Window and Packet.'
            }
        }

        # Command, settings, head (repeat count, listening window), packet.
        # + joins arrays end to end.
        $payloads = [byte[][]]::new($Frame.Count)

        for ($i = 0; $i -lt $Frame.Count; $i++) {
            $payloads[$i] = [byte[]] (@(0x34) + $settings + @($Frame[$i].Repeat, $Frame[$i].Window) + $Frame[$i].Packet)
        }
    }

    # Send every frame before reading any reply, so the device queues them. The device buffers about 13 frames;
    # a call sends at most 8, so none is lost (section 5).
    $sent = [byte[][]]::new($payloads.Count)

    for ($i = 0; $i -lt $payloads.Count; $i++) {
        $sent[$i] = Send-LokFrame $Session $payloads[$i]
    }

    # Receive every reply before checking any, so a refusal leaves none unread.
    $replies = [byte[][]]::new($payloads.Count)

    for ($i = 0; $i -lt $payloads.Count; $i++) {
        $replies[$i] = Receive-LokFrame $Session
    }

    # Each reply answers its own frame (section 5) and says it was carried out (section 6.2).
    for ($i = 0; $i -lt $payloads.Count; $i++) {
        if ($replies[$i][3] -ne $sent[$i][3] -or $replies[$i][5] -ne 0x00) {
            throw ('{0:X2} answered {1}' -f $payloads[$i][0], [Convert]::ToHexString($replies[$i]))
        }
    }

    if ($Motorola) {
        return
    }

    # The acknowledgement is byte 6, after the status (byte 4, the track's state) and the result (byte 5):
    # sections 6.2 and 6.5.2.
    # An array that can hold $true, $false and $null: a frame without a listening window has no answer.
    $acks = [object[]]::new($Frame.Count)

    for ($i = 0; $i -lt $Frame.Count; $i++) {
        if ($Frame[$i].Window -ne 0) {
            $acks[$i] = $replies[$i][6] -ne 0x00
        }
    }

    # The comma keeps the answers one array for the caller, as in Send-LokFrame.
    return , $acks
}
