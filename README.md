# LokProgrammer Tools

Open documentation, reference scripts, and practical tools for the **[ESU LokProgrammer](https://www.esu.eu/en/products/lokprogrammer/)** and its serial protocol.

This project is not affiliated with or endorsed by ESU. _LokProgrammer_ and _LokSound_ are ESU's product names, used here only to say what this works with.

## What it is

The _LokProgrammer_ talks to its host over a USB serial port. For any DCC decoder, the host builds every packet; the device puts it on the track and reports whether the decoder acknowledged it. Once the protocol is known, any program can read and write CVs, read ESU decoders in blocks, or drive a locomotive on the main track, without ESU's software.

## How it was learned

From the outside only:

- The USB traffic of ESU's own software (version `5.3.0`), captured while it read and wrote decoders.
- Probes sent from our own scripts, one change at a time.
- Measurements of the signal on the track with an oscilloscope.

ESU's software was not decompiled or disassembled.

## Contents

| Path | What |
| --- | --- |
| [`docs/protocol.md`](docs/protocol.md) | The protocol: everything needed to talk to the device |
| [`docs/unknowns.md`](docs/unknowns.md) | What is sent without being understood, with what has been seen |
| [`reference/Read-Cv.ps1`](reference/Read-Cv.ps1) | A readable PowerShell script that reads CVs on the programming track |
| `tools/` | Practical tools, in progress |

## Tested with

| Item | Version |
| --- | --- |
| _LokProgrammer_ | 3.7 |
| Firmware | 0.1.135 |
| Bootloader | 0.1.93 |
| ESU's software | 5.3.0 |
| Decoders | ESU, train-o-matic |

Reports from other firmware versions and decoders are welcome.

## Running the reference script

It needs PowerShell 7 and has been run on Windows. Close ESU's software first: only one program can hold the port.

```powershell
./reference/Read-Cv.ps1 -Port COM7 -Cv 8, 7
```

## Contributing

[`docs/unknowns.md`](docs/unknowns.md) lists the open questions. A capture of ESU's software doing something not yet described, or a probe that settles an unknown, is the most useful contribution.

## License

The code is licensed under the [GNU General Public License v3.0](LICENSE). The documentation in [`docs/`](docs/) is licensed under [Creative Commons Attribution 4.0 International](docs/LICENSE).
