# How it works

The _LokProgrammer_ talks to its host over RS-232; ESU ships a USB adapter for it. For any DCC decoder, the host builds every packet; the device puts it on the track and reports whether the decoder acknowledged it. Once the protocol is known, any program can read and write CVs without ESU's software.

## How it was learned

From the outside only:

- The USB traffic of ESU's own software (version `5.3.0`), captured while it read and wrote decoders.
- Probes sent from our own scripts, one change at a time.
- Measurements of the signal on the track with an oscilloscope.

ESU's software was not decompiled or disassembled.

## Scripts

The scripts are a reference implementation of [`protocol.md`](protocol.md). The entry point is [`Invoke-LokProgrammer`](../scripts/Invoke-LokProgrammer.ps1). It opens the port and starts the session, then hands every other job to its routine:

```powershell
$session = Invoke-LokProgrammer -Port COM7
Invoke-LokProgrammer -Session $session -Query
Invoke-LokProgrammer -Session $session -Close
```

Each routine cites the sections it rests on. The routines hold only what is specific to the _LokProgrammer_; what a track protocol defines belongs to the tools. They are written to be read, with literal bytes, straight-line code and simple loops, so a port to any other language stays obvious:

| Layer | Routine | Does |
| --- | --- | --- |
| Physical | [`Connect-LokPort`](../scripts/Connect-LokPort.ps1) | Opens the port; returns the session: the port and the next sequence number |
| Physical | [`Disconnect-LokPort`](../scripts/Disconnect-LokPort.ps1) | Closes the port; leaves the track as it is |
| Data link | [`Send-LokFrame`](../scripts/Send-LokFrame.ps1) | Sends one frame; returns it as sent |
| Data link | [`Receive-LokFrame`](../scripts/Receive-LokFrame.ps1) | Receives the next frame; the caller matches and checks it |
| Data link | [`Clear-LokFrame`](../scripts/Clear-LokFrame.ps1) | Discards the frames waiting to be read |
| Application | [`Get-LokDevice`](../scripts/Get-LokDevice.ps1) | Asks the queries `02 00` to `02 08`; returns their raw answers |
| Application | [`Set-LokDevice`](../scripts/Set-LokDevice.ps1) | `-Track`: off, or on in a mode with a current; `-Acknowledgement`: switches on acknowledgement detection, which reads need |
| Application | [`Write-LokPacket`](../scripts/Write-LokPacket.ps1) | Puts up to 8 DCC packets on the track back to back, or one Motorola packet; returns each DCC packet's acknowledgement |

Every routine except for `Connect-LokPort` takes the session, and so does `Invoke-LokProgrammer` for every job but opening it. Whoever calls `Receive-LokFrame` receives every reply to what it sent, matches each by its sequence number and checks its result.

Calls go downwards only: the orchestrator calls the application layer, which calls the data link, which calls the physical layer. A lower layer never calls a higher one.

The session is a plain record, not a class: dot-sourcing a class again after an edit makes a second type of the same name, and a record ports to a struct in any language.

New to PowerShell? It writes its operators as words: `-eq` is `==`, `-ne` is `!=`, `-lt`, `-le`, `-gt` and `-ge` are `<`, `<=`, `>` and `>=`, `-and` and `-or` are `&&` and `||`, `-band`, `-bor` and `-bxor` are `&`, `|` and `^`, `-shl` and `-shr` are `<<` and `>>`. `%` is the remainder, `a..b` a range, and `-f` fills `{0}`, `{1}` in a string with its values. Variable names ignore case.
