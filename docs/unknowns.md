# LokProgrammer serial protocol: unknowns

What [`protocol.md`](protocol.md) leaves open: commands, fields and values we send or receive without knowing what they mean, with what has been seen and what we suspect. Notation and terms are those of [`protocol.md`](protocol.md#2-notation); _probably_ and _perhaps_ mark a hypothesis.

## 1. Commands

### 1.1 `00`: session start

`00` probably starts a new session. ESU's software sends it right after the first `01`, and at the start of every later session while the port stays open.

> In a burst of stray one-byte frames, the frames after a `00` failed.

### 1.2 `12`: countdown

`12` answers one byte that counts down after the track comes on. It is `01` before the first DCC packet. Right after one, it reads `05` or `04` and drops by one about every 15 ms, reaching `01` within 100 ms, where it stays. What it counts is unknown. ESU's software sends `12` in its service-mode setup; reads work without it.

### 1.3 `14 01 0C 05`: acknowledgement detection

Reads find no acknowledgement without `14 01 0C 05`. It probably sets the detection: **[RCN-216](https://normen.railcommunity.de/RCN-216.pdf)** asks for at least 60 mA (`0C` × 5 mA) for 5 ms (`05`).

### 1.4 `16`

`16` takes one byte, `00`, `01` or `02`; what it does is unknown.

- ESU's software sends `16 02` in the service-mode setup, `16 01` after a main-track `10`, and `16 02` then `16 00` before a block read.
- A block request without `16 00` before it is refused with result `04`. Without `16 02`, the _ESU 50719_ still answered an information request.
- On a **LokSound 5**, `16 02` together with a reset sent with head `00 00` made "verify byte" fail at random ([`protocol.md`](protocol.md#101-session)).

### 1.5 `19`

`19` takes one byte. ESU's software sends it before a block read, with several values, starting with `19 10`. What it selects is unknown, and whether a block read needs it has not been tested.

> An ESU decoder answered all three values tried (`10`, `0E`, `12`), and the **ESU 50719** every value from `0A` to `26`. A decoder of another maker answered none: each fetch returned `07 00 7F`. ESU's software gave up after 15 values, from `0A` to `26`, and fell back to service mode, reading CV 7 and CV 8 and nothing else.

## 2. Reply

### 2.1 Status bit `04`

What bit `04` stands for is unknown.

- **Set:** in programming mode with nothing on the track; on the main track with a decoder on it, apart from single replies while a sound decoder's functions came on.
- **Clear:** on the main track with nothing on it; while a short on the track output held it off (the device then retries every few seconds); in the reply to `00`.

### 2.2 Queries `02 02`, `02 03` and `02 08`

ESU's device read does not show them. `02 02` and `02 03` answer `FF FF FF FF`, `02 08` answers `00 00 00 00`, the same in both track modes and after every setup step.

## 3. Track

### 3.1 `10`: track current and the constant bytes

On the main track, `2D` and `64` are ESU's two settings, 500 mA and 1000 mA; the scale between and beyond them is unknown. In every captured frame that switches the track on, the second byte is `00` and the fourth `19`.

> With nothing on the track, the third byte (`20`, `28` or `2D`) changed neither the track voltage nor the timing.

### 3.2 `34`: third settings byte

The third settings byte is `14` on the main track and `12` in service mode. It changes nothing visible on idle packets without a load.

### 3.3 Acknowledgement value

The last reply byte is not `00` on an acknowledgement; what its value means is unknown.

| Decoder | Byte on an acknowledgement |
| --- | --- |
| **train-o-matic**, _ESU 50719_ | `06` or `07` |
| _LokSound 5 Nano_ | `09` or `0A` |

The byte is perhaps the acknowledgement's length in milliseconds (_RCN-216_: about 6 ms). What bit `01` stands for (`06` against `07`) is unknown.

> ESU's software takes both `06` and `07` as an acknowledgement. Which comes back does not depend on the packet: the same "verify bit" to the same decoder got `06` in one read and `07` in the next, in two captures with different decoders. Across the captures, `06` came 50 times and `07` 12 times.

## 4. Motorola frame

Of the captured frame `30 1A B6 14 0A 02 12 30 04 40`, `1A` and `B6` match Motorola's pulse lengths, 26 µs and 182 µs. If the frame is laid out like `34`'s ([`protocol.md`](protocol.md#91-command-34)), head `02` would repeat each packet twice, as Motorola sends them. The rest is unknown, and no Motorola packet has been sent from our script.

## 5. Block read

### 5.1 The `34` frames without a packet

After `10 02 00 20 19`, ESU's software sends `34 0C 0C 64 64 00 00`, `34 14 14 14 0A 00 00` and `34 64 64 04 02 00 00`. If their first two bytes are half-bit lengths, as in DCC packets, they set 12, 20 and 100 µs; what goes on the track has not been measured.

### 5.2 `14 79`

Every request and fetch carries `14 79` after its command byte. What it stands for is unknown.

### 5.3 Information indexes `01` to `09`

Information index `00` answers `97 00 00 00`, ESU's NMRA manufacturer ID. What the other nine answer is unknown.

## 6. Frames

### 6.1 Checksums and escaping

Checksums inside a payload are probably computed over the bytes before escaping, since escaping is applied to the finished payload. No checksum of `7F` to `81` has been tested.
