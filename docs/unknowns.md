# LokProgrammer serial protocol: unknowns

What [`protocol.md`](protocol.md) leaves open: commands, fields and values we send or receive without knowing what they mean, with what has been seen and what we suspect. Notation and terms are those of [`protocol.md`](protocol.md#2-notation); _probably_ and _perhaps_ mark a hypothesis.

## 1. Commands

### 1.1 `12`: countdown

`12` answers one byte that counts down after the track comes on. It is `01` before the first DCC packet. Right after one, it reads `05` or `04` and drops by one about every 15 ms, reaching `01` within 100 ms, where it stays. What it counts is unknown. ESU's software sends `12` in its service-mode setup; reads work without it.

### 1.2 `16`

`16` takes one byte, `00`, `01` or `02`; what it does is unknown.

- ESU's software sends `16 02` in the service-mode setup, `16 01` after a main-track `10`, and `16 02` then `16 00` before a block read.
- A block request without `16 00` before it is refused with result `04`. Without `16 02`, the _ESU 50719_ still answered an information request, and the _LokSound 5 Nano_ information and memory requests.
- On a **LokSound 5**, `16 02` together with a reset sent with head `00 00` made "verify byte" fail at random ([`procedures.md`](procedures.md#1-reads-and-writes)).

### 1.3 `19`

`19` takes one byte. ESU's software sends it before a block read, with several values, starting with `19 10`. A block read needs it once after the device powers up, and the device keeps the value until it loses power ([`procedures.md`](procedures.md#4-esu-block-read)). What it selects is unknown. On the _LokSound 5 Nano_ it works over a wide band with a soft upper edge, which looks like a timing or tolerance for reading the decoder's answer (a guess).

> On the D XI's _LokSound 5 Nano_, the even values from `0A` to `20` each got all 12 requests answered (indexes `00` to `0A`, one memory block). At `22`, one of 12 in the first run and none in three more; several fetches returned one stray byte before a bare `7F` (`07 00 83 7F`, `07 00 86 7F`, `07 00 8C 7F`). At `24` and `26`, none; `19 10` afterwards answered all 12 again.
>
> An ESU decoder answered all three values tried (`10`, `0E`, `12`), and the **ESU 50719** every value tried from `0A` to `26`. A decoder of another maker answered none: each fetch returned `07 00 7F`. ESU's software gave up after 15 values between `0A` and `26`, and fell back to service mode, reading CV 7 and CV 8 and nothing else.

### 1.4 `10`: last byte

The last byte of a `10` that switches a track on is `19` in every frame seen: `10 02 00 28 19`, `10 02 00 20 19`, `10 01 00 2D 19` and `10 01 00 64 19`, ESU's software and our script alike. The off frame, `10 00 00 00 00`, ends in `00`. What `19` stands for is unknown, and no other value is recorded. It equals the command byte `19` ([section 1.3](#13-19)); whether that means anything is unknown.
## 2. Reply

### 2.1 Status bit `04`

What bit `04` stands for is unknown.

- **Set:** in programming mode with nothing on the track; on the main track with a decoder on it, apart from single replies while a sound decoder's functions came on.
- **Clear:** on the main track with nothing on it; while a short on the track output held it off (the device then retries every few seconds; whether its status was `09` then was not recorded); in the reply to `00`.
- **Motorola, with a decoder on the main track:** both. In ESU's run it cleared about 2,5 s into step 1 and stayed clear, apart from about 1 s near a loss of contact. In our 3 s run at step 1 it cleared and the locomotive did not move. In our 15 s run it stayed set, and the locomotive moved now and then.

### 2.2 Queries `02 02`, `02 03` and `02 08`

ESU's device read does not show them. `02 02` and `02 03` answer `FF FF FF FF`, `02 08` answers `00 00 00 00`, the same in both track modes and after every setup step.

## 3. Track

### 3.1 `34`: third settings byte

The third settings byte is `14` on the main track and `12` in service mode. It changes nothing visible on idle packets without a load.

### 3.2 Acknowledgement value

The last reply byte is not `00` on an acknowledgement; what its value means is unknown.

| Decoder | Byte on an acknowledgement |
| --- | --- |
| **train-o-matic**, _ESU 50719_ | `06` or `07` |
| _LokSound 5 Nano_ | `09` or `0A` |

The byte is perhaps the acknowledgement's length in milliseconds (_RCN-216_: about 6 ms). What bit `01` stands for (`06` against `07`) is unknown.

> ESU's software takes both `06` and `07` as an acknowledgement. Which comes back does not depend on the packet: the same "verify bit" to the same decoder got `06` in one read and `07` in the next, in two captures with different decoders. Across the captures, `06` came 50 times and `07` 12 times.

### 3.3 Repeat count `00` after a packet

As the first packet after `10`, a repeat count of `00` puts nothing on the track ([`protocol.md`](protocol.md#651-the-head)). ESU's setup sends one reset with head `00 00` after `10` ([`procedures.md`](procedures.md#1-reads-and-writes)). What it does after other packets, while the device repeats the last one, is unknown: it might stop the repeat, or change nothing.

### 3.4 `34`: mode byte

The fourth settings byte is the mode, `01` on the main track and `02` in service mode, as in `10` ([`protocol.md`](protocol.md#65-34-dcc-packets)). What it selects beyond the half-bit lengths of the two bytes before it is unknown. Nor is it recorded whether a frame whose mode differs from the track's `10` mode is treated differently from one that agrees: `protocol.md` records only that a service-mode packet goes out while the main track is on.

### 3.5 Acknowledgement detection: how long it holds

`14 01 0C 05` is needed for reads ([`protocol.md`](protocol.md#634-14-acknowledgement-detection)), and the device cannot report whether it is set. Whether the setting survives `10 00 00 00 00`, a port close or a power cycle has not been tested. Our scripts send it after each programming-track `10`, as ESU's software does ([`procedures.md`](procedures.md#1-reads-and-writes)).

### 3.6 Acknowledgement: where in the sequence it falls

The device finds an acknowledgement only while a frame's listening window is not `00` ([`protocol.md`](protocol.md#652-the-acknowledgement)). On the two _ESU_ decoders tried it came during the command packets and never in the resets after them; on a _train-o-matic_ it came in both. So a decoder can acknowledge after the command packets, and for how long after, and whether any decoder does so only then, is unknown. Window 1 on the command packets found every acknowledgement on all three, and `Invoke-LokProgrammer` uses it.

> A _Fleischmann_ decoder that ESU's software drives on address 3 but cannot read CV 7 and CV 8 from answered our reads with 255 or stray zeros, a different bit each time, none confirmed. Whether it acknowledges too weakly for the device to detect or not at all is unknown.

## 4. Motorola frame

Every `30` frame captured starts with the same seven bytes, `30 1A B6 14 0A 02 12`, followed by an MM2 packet ([`protocol.md`](protocol.md#64-30-motorola-packets)). What the six after the command set is not confirmed; sent unchanged, they drive a decoder. `1A` and `B6` match Motorola's pulse lengths, 26 µs and 182 µs. If the frame is laid out like `34`'s ([`protocol.md`](protocol.md#65-34-dcc-packets)), head `02` would repeat each packet twice, as Motorola sends them, and `12` is perhaps the packet's length in bits: 18, a Motorola packet's length, where `34` carries no length.

Whether Motorola needs `16 01` after the main-track `10` is unknown: ESU's software sends it, and our script, copying it, never sent Motorola without it ([section 1.2](#12-16)).

## 5. Block read

### 5.1 The `34` frames without a packet

The block read's setup and start send `34` frames without a packet ([`procedures.md`](procedures.md#4-esu-block-read)): settings `0C 0C 64 64` with head `00 00` and `64 00`, `14 14 14 0A` with head `00 00` and `04 00`, and `64 64 04 02` with head `00 00`. If their first two bytes are half-bit lengths, as in DCC packets, they set 12, 20 and 100 µs; what goes on the track has not been measured, nor what the repeat counts `64` and `04` repeat.

A `34` frame without a packet but with DCC settings and head `01 00`, sent as the first after `10`, answered `07 00` in service mode and `03 00` on the main track, and the track toggled until off. What it carried could not be read: the capture held only short windows.

### 5.2 `14 79`

Every request and fetch carries `14 79` after its command byte. What it stands for is unknown.

### 5.3 Page `0000`

Page `0000` begins with `01 00 01 00`, then the metadata's address and length ([`procedures.md`](procedures.md#4-esu-block-read)), and ends with 32 bytes that look random, perhaps a hash. What the first four bytes and the last 32 mean is unknown; on the D XI they are no SHA-256 of pages `0001` to `0180`, whole or trimmed of their trailing zeros, nor of page `0000` before them.
