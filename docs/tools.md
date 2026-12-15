# Using the tools

The commands below run from the project folder, in PowerShell. Installing and finding the port come first: [Installation](../README.md#installation).

## Reading CVs

```powershell
.\tools\Get-DccCv.ps1 -Cv 29
.\tools\Get-DccCv.ps1 -Cv 1, 2, 3, 4, 5
.\tools\Get-DccCv.ps1 -Port COM5 -Cv 262
```

| Parameter | Meaning |
| --- | --- |
| `-Cv` | One or more CV numbers, 1 to 1024. Without it, CV 7 and CV 8 (the decoder's version and maker) |
| `-Port` | The COM port. `COM7` if left out |

It returns one row per CV:

| Column | Meaning |
| --- | --- |
| `CV` | The CV number |
| `Value` | The value read, 0 to 255 |
| `Confirmed` | `True` if the decoder, asked "is the value this?", said yes |

Trust a row only when `Confirmed` is `True`. The value is read bit by bit and then checked as a whole; a `False` means the read and the check disagree, and the value is probably wrong.

A read takes about 2 seconds, plus about 1 second for each CV. The track is switched off when it ends, however it ends.

## Writing CVs

```powershell
.\tools\Set-DccCv.ps1 -Cv 29 -Value 6
.\tools\Set-DccCv.ps1 -Cv 3, 4 -Value 10, 12
```

| Parameter | Meaning |
| --- | --- |
| `-Cv` | One or more CV numbers, 1 to 1024 |
| `-Value` | The value for each CV, 0 to 255. As many values as CVs: the first CV gets the first value |
| `-Port` | The COM port. `COM7` if left out |

It returns one row per CV:

| Column | Meaning |
| --- | --- |
| `CV` | The CV number |
| `Value` | The value written |
| `Acknowledged` | `True` if the decoder acknowledged the write |
| `Confirmed` | `True` if reading the CV back gave the value written |

`Confirmed` is the check. `Acknowledged` can be `False` for a write that worked: the decoder acknowledges once it has stored the value, which can be after the moment the device listens.

**Write down the old value first**, with `Get-DccCv.ps1`. A CV can hold several settings in its bits, and a wrong value is not undone by itself. A safe first try is CV 29 on a decoder you have read: bit 5 (value 32) chooses between the short address in CV 1 and the long one in CV 17 and CV 18. Read CV 29, write it with that bit flipped (38 becomes 6), try the locomotive on its address, then write the old value back.

**CV 7 and CV 8** hold the decoder's version and maker, and cannot be changed. A write to them is a command, and a write to CV 8 resets the decoder (the NMRA standard S-9.2.3 gives 8 as the value for a factory reset). They are not verified, so `Confirmed` is empty for them.

## Troubleshooting

| What you see | What it means | What to do |
| --- | --- | --- |
| "running scripts is disabled on this system", or "is not digitally signed" | Windows blocks the scripts | [Installation](../README.md#installation), step 3 |
| "There is no serial port COM7. Ports present: …" | The port does not exist | Use one of the ports in the message with `-Port`; if none is the adapter, check the cable and [installation](../README.md#installation), step 4 |
| "COM7 is in use by another program…" | ESU's software, or an earlier run, holds the port | Close ESU's software; if a run was cut off, close PowerShell and open it again |
| "Nothing on COM7 answered 02 00 in 10 tries…" | The port is not the LokProgrammer's, or the device is off | Check its power and the port number |
| `Confirmed` is `False`, or values like 255 and 0 that do not fit the decoder | The decoder does not answer reliably | Clean the wheels and the track contacts, try again; some decoders (a Fleischmann one did) cannot be read this way at all |
| `Acknowledged` is `False` after a write, `Confirmed` is `True` | Normal | Nothing |
| "The track may still be on" | The run ended and the track could not be switched off | Switch it off yourself, below |

To switch the track off by hand:

```powershell
. .\tools\LokProgrammer.ps1
$session = Invoke-LokProgrammer -Port COM7
Invoke-LokProgrammer -Session $session -Track Off
Invoke-LokProgrammer -Session $session -Close
```
