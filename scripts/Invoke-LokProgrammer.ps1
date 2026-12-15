<#
.SYNOPSIS
    One entry point to the LokProgrammer: session, queries, track and packets.

.DESCRIPTION
    Sketch. Each job hands over to the routine that does it; opening also starts the session
    (procedures.md, section 5).

.EXAMPLE
    $session = Invoke-LokProgrammer -Port COM7
    Invoke-LokProgrammer -Session $session -Query
    Invoke-LokProgrammer -Session $session -Track Programming -Current 400
    Invoke-LokProgrammer -Session $session -Acknowledgement
    Invoke-LokProgrammer -Session $session -Reset 28
    Invoke-LokProgrammer -Session $session -Packet 0x78, 0x07, 0xE8, 0x97 -Tail 3
    Invoke-LokProgrammer -Session $session -Track Off
    Invoke-LokProgrammer -Session $session -Close
#>

function Invoke-LokProgrammer {
    # Each ParameterSetName is one job: a call uses the parameters of one set only, and the set it used tells the code which job to run.
    [CmdletBinding()]
    param(
        # Session.
        [Parameter(Mandatory, ParameterSetName = 'Open')] [string] $Port,
        [Parameter(Mandatory, ParameterSetName = 'Close')] [switch] $Close,

        # Queries.
        [Parameter(Mandatory, ParameterSetName = 'Query')] [switch] $Query,

        # Track.
        [Parameter(Mandatory, ParameterSetName = 'Track')] [ValidateSet('Off', 'Main', 'Programming')] [string] $Track,
        [Parameter(ParameterSetName = 'Track')] [int] $Current,

        # Acknowledgement detection.
        [Parameter(Mandatory, ParameterSetName = 'Acknowledgement')] [switch] $Acknowledgement,

        # Packets.
        [Parameter(Mandatory, ParameterSetName = 'Packet')] [byte[]] $Packet,
        [Parameter(Mandatory, ParameterSetName = 'Packet')] [ValidateRange(1, 255)] [byte] $Tail,
        [Parameter(Mandatory, ParameterSetName = 'Reset')] [byte] $Reset,

        # The session, for every job but opening it.
        [Parameter(Mandatory, ParameterSetName = 'Close')]
        [Parameter(Mandatory, ParameterSetName = 'Query')]
        [Parameter(Mandatory, ParameterSetName = 'Track')]
        [Parameter(Mandatory, ParameterSetName = 'Acknowledgement')]
        [Parameter(Mandatory, ParameterSetName = 'Packet')]
        [Parameter(Mandatory, ParameterSetName = 'Reset')]
        $Session
    )

    if ($PSCmdlet.ParameterSetName -eq 'Open') {
        # Open the port.
        # $Session is the -Session parameter, unused when opening: it holds the new session.
        try {
            $Session = Connect-LokPort $Port
        } catch {
            # PowerShell wraps an error of a .NET method in a MethodInvocationException; the cause is its inner exception.
            # Each new exception below keeps it as its own inner exception, and its type, so a caller can still catch it by type.
            $reason = $_.Exception.InnerException

            if ($reason -is [System.UnauthorizedAccessException]) {
                throw [System.UnauthorizedAccessException]::new("$Port is in use by another program, such as ESU's software, or by an earlier run that did not close it.", $reason)
            } elseif ($reason -is [System.IO.FileNotFoundException] -or $reason -is [System.ArgumentException]) {
                # GetPortNames lists the serial ports the host has.
                $present = [System.IO.Ports.SerialPort]::GetPortNames() -join ', '
                throw [System.IO.FileNotFoundException]::new("There is no serial port $Port. Ports present: $present.", $reason)
            }

            # Any other reason: pass the error on as it is.
            throw
        }

        try {
            # Start of a session, procedures.md, section 5: discard replies owed from before, then query until the device answers. The track stays as it is.
            Clear-LokFrame $Session

            $timeout = $Session.Serial.ReadTimeout
            $Session.Serial.ReadTimeout = 250

            try {
                for ($try = 1; $true; $try++) {
                    try {
                        $sent = Send-LokFrame $Session @(0x02, 0x00)
                        $reply = Receive-LokFrame $Session
                        break
                    } catch [TimeoutException] {
                        # No answer: the first frame after opening may go unanswered (section 5). Try again, up to 10 times,
                        # then say what it means: the port opened, so it exists, but nothing on it answers.
                        if ($try -ge 10) {
                            throw [System.TimeoutException]::new("Nothing on $Port answered 02 00 in 10 tries. Is it the LokProgrammer's port, and is the LokProgrammer powered?", $_.Exception)
                        }
                    }
                }

                # An answer to a later try, or one with another number, may be a reply owed from before: its number can
                # equal ours, since the count restarted at 00. Let the device's queue run dry (a frame of 255 repeats takes
                # up to about 2,5 s, so 5 s without a reply), then ask once more, with nothing else in flight.
                if ($try -gt 1 -or $reply[3] -ne $sent[3]) {
                    Clear-LokFrame $Session -Silence 5000
                    $sent = Send-LokFrame $Session @(0x02, 0x00)
                    $reply = Receive-LokFrame $Session
                }
            } finally {
                $Session.Serial.ReadTimeout = $timeout
            }

            if ($reply[3] -ne $sent[3] -or $reply[5] -ne 0x00) {
                throw ('02 00 answered {0}' -f [Convert]::ToHexString($reply))
            }
        } catch {
            # A session that did not start is no session: give the port back.
            Disconnect-LokPort $Session
            throw
        }

        return $Session
    } elseif ($PSCmdlet.ParameterSetName -eq 'Close') {
        Disconnect-LokPort $Session
    } elseif ($PSCmdlet.ParameterSetName -eq 'Query') {
        return Get-LokDevice $Session
    } elseif ($PSCmdlet.ParameterSetName -eq 'Track') {
        # Hand over only what the caller wrote, so that Set-LokDevice judges it: -Current is passed on
        # if it was given, and left out if not.
        $arguments = @{ Track = $Track }

        # $PSBoundParameters holds what the caller passed: true if -Current was written.
        if ($PSBoundParameters.ContainsKey('Current')) {
            $arguments.Current = $Current
        }

        # @arguments hands the hashtable over as parameters: -Track and, if present, -Current.
        Set-LokDevice $Session @arguments
    } elseif ($PSCmdlet.ParameterSetName -eq 'Acknowledgement') {
        Set-LokDevice $Session -Acknowledgement
    } elseif ($PSCmdlet.ParameterSetName -eq 'Packet') {
        # Service mode only: the command of procedures.md, section 1, step 4: the packet 5 times with a listening window,
        # then -Tail resets until the window has passed. The resets before it are the caller's (-Reset): 25 plus 3 at power-on,
        # none after another command. Main-track packets: not built yet.
        $resetPacket = 0x00, 0x00, 0x00
        $acks = Write-LokPacket $Session -Dcc -Mode Programming -Frame @(
            # Listening window 1: it found every acknowledgement on two ESU decoders and a train-o-matic (unknowns.md, section 3.6).
            # A decoder whose reads come back wrong, or not confirmed, is the first place to look for a longer one.
            @{ Repeat = 5; Window = 1; Packet = $Packet },
            @{ Repeat = $Tail; Window = 0; Packet = $resetPacket }
        )

        return $acks[0]
    } elseif ($PSCmdlet.ParameterSetName -eq 'Reset') {
        # Resets alone, service mode: the power-on and the run-out of procedures.md, section 1, steps 3 and 5.
        $null = Write-LokPacket $Session -Dcc -Mode Programming -Frame @{ Repeat = $Reset; Window = 0; Packet = 0x00, 0x00, 0x00 }
    }
}
