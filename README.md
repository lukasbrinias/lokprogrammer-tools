# LokProgrammer Tools

Read and write the CVs of a DCC decoder with an **[ESU LokProgrammer](https://www.esu.eu/en/products/lokprogrammer/)**, from PowerShell, without ESU's software. Under the tools sits open documentation of the device's [serial protocol](docs/protocol.md) and a [reference implementation](docs/how-it-works.md) of it.

This project is not affiliated with or endorsed by ESU. _LokProgrammer_ and _LokSound_ are ESU's product names, used here only to say what this works with.

## Contents

| Path | What |
| --- | --- |
| [`docs/`](docs/) | How to use the tools, how it works, the protocol and what is still unknown |
| [`scripts/`](scripts/) | The reference implementation of the protocol |
| [`tools/`](tools/) | Reading and writing CVs |

## What you need

- A _LokProgrammer_ with its USB adapter, powered as ESU describes.
- A locomotive with a DCC decoder, on the programming track and nothing else on it.
- Windows 10 or 11. Its own Windows PowerShell 5.1 is enough; there is nothing to install besides these files.
- ESU's software closed. Only one program can hold the port.

## Installation

1. **Get the files.** On the [project's page](https://github.com/lukasbrinias/lokprogrammer-tools) choose _Code_, then _Download ZIP_, and unzip it where you like. With Git, `git clone https://github.com/lukasbrinias/lokprogrammer-tools.git` does the same.

2. **Open PowerShell in that folder.** In Explorer, open the folder, click the address bar, type `powershell` and press Enter.

3. **Allow the scripts to run.** Windows does not run downloaded scripts by default. Neither command needs administrator rights:

   ```powershell
   Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
   Get-ChildItem -Recurse -File | Unblock-File
   ```

   The first lets your account run scripts that are on your computer. The second removes the "downloaded from the internet" mark that the ZIP put on every file. Without them, PowerShell stops with "running scripts is disabled on this system" or "is not digitally signed".

4. **Find the port.** The USB adapter shows up as a COM port. In _Device Manager_, under _Ports (COM & LPT)_, look for "USB Serial Port (COM7)". If there are several, unplug the adapter and see which one disappears. This lists them all:

   ```powershell
   Get-CimInstance Win32_PnPEntity | Where-Object Name -Match 'COM\d+' | Select-Object Name
   ```

   The tools assume `COM7`. For any other port, add `-Port COM5` (or whichever it is) to every command below.

5. **Try it.** Put the locomotive on the programming track and read CV 1, the decoder's address:

   ```powershell
   .\tools\Get-DccCv.ps1 -Cv 1
   ```

   It takes about three seconds and prints:

   ```text
   CV Value Confirmed
   -- ----- ---------
    1     3      True
   ```

   A factory-new decoder has address 3. If you see this, everything works. If you see an error, see [Troubleshooting](docs/tools.md#troubleshooting).

Reading more CVs and writing them is in [Using the tools](docs/tools.md).

## Tested with

| Item | Version |
| --- | --- |
| _LokProgrammer_ | 3.7 |
| Firmware | 0.1.135 |
| Bootloader | 0.1.93 |
| ESU's software | 5.3.0 |
| Decoders | ESU, train-o-matic |
| PowerShell | 5.1 on Windows 11 |

Reports from other firmware versions and decoders are welcome.

## Contributing

[`docs/unknowns.md`](docs/unknowns.md) lists the open questions. A capture of ESU's software doing something not yet described, or a probe that settles an unknown, is the most useful contribution.

## License

The code is licensed under the [GNU General Public License v3.0](LICENSE). The documentation in [`docs/`](docs/) is licensed under [Creative Commons Attribution 4.0 International](docs/LICENSE).
