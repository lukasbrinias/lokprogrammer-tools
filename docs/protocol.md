# LokProgrammer serial protocol

How to talk to an **[ESU LokProgrammer](https://www.esu.eu/en/products/lokprogrammer/)** device over its serial port, as learned by capturing the traffic of the _ESU LokProgrammer_ software (version `5.3.0`), from my own probes over the serial port, and from measurements of the signal on the track. What is sent without being understood is in [`unknowns.md`](unknowns.md).

## 1. Overview

The _LokProgrammer_ is a track driver with an acknowledgement detector, a gateway between two links: the serial link to the host and the track to the decoder. For any DCC decoder, the host builds every packet; the device puts it on the track and reports whether the decoder acknowledged it.

```text
host  --- frames -->  LokProgrammer  -- track signal -->  decoder
host  <-- replies --  LokProgrammer  <-- ack current ---  decoder
```

This document describes the serial link, and the track only as far as the host's commands change it; the DCC packets themselves are defined by RCN. A faster **[block read](procedures.md#4-esu-block-read)** of ESU's own decoders is supported. It receives no **[RailCom](https://normen.railcommunity.de/RCN-217.pdf)** ([section 6.5](#65-34-dcc-packets)).

## 2. Notation

In this document, bytes are hexadecimal, with two digits each: `7F`. DCC packets keep RCN's byte order. A value that a byte encodes stays with the byte (`3A`, 58 µs). A measured number lives in the section of what it describes.

Everything here was seen in captures or probes; _probably_ marks the few hypotheses left. Where a frame or field is used without being understood, a link to [`unknowns.md`](unknowns.md) says so.

A quoted paragraph holds what backs a statement, or what ESU's software does where the protocol leaves a choice; the protocol reads complete without them.

### 2.1 Terms

- **Host:** the computer that drives the device over the serial link ([section 4](#4-physical)).
- **Device:** the _LokProgrammer_, which the host drives ([section 1](#1-overview)).
- **Frame:** one message on the serial link, in either direction ([section 5](#5-data-link)).
- **Payload:** what a frame carries between its sequence number and its end byte ([section 5](#5-data-link)).
- **Command:** the first byte of a payload from the host ([section 6.3](#63-commands)).
- **Reply:** the device's frame in answer to one frame from the host ([section 6.2](#62-replies)).
- **Main track** and **programming track:** the two modes of the device's one track output, operating mode and DCC service mode ([section 6.3.3](#633-10-track-mode)).

## 3. Layers at a glance

The serial link is described in three layers. Each layer carries the one above it:

- **[Physical layer](#4-physical):** the serial port's settings, which carry the bytes.
- **[Data link layer](#5-data-link):** frames: how a payload is wrapped, numbered and matched with its reply.
- **[Application layer](#6-application):** what a payload says: commands, replies, and the packets for the track.

A frame from the host that asks a decoder whether CV 8 holds 78, and its reply:

```text
7F 7F   01    2C    34    3A 64 12 02   05 05   74 07 4E 3D   81
start   dir   seq   cmd   settings      head    DCC packet    end
                    └──────────────── payload ────────────┘

7F 7F   02    2C    07       00       06                      81
start   dir   seq   status   result   data                    end
                    └──────── payload ───┘
```

The serial link carries frames ([section 4](#4-physical) and [section 5](#5-data-link)). A frame carries a payload: a command from the host ([section 6.3](#63-commands)), a reply from the device ([section 6.2](#62-replies)). Command `34` carries a DCC packet for the track ([section 6.5](#65-34-dcc-packets)).

## 4. Physical

The device has an RS-232 port. The host opens its end of the link with these settings:

| Setting | Value |
| --- | --- |
| Baud | `115200` |
| Data bits | 8 |
| Parity bits | None |
| Stop bits | 1 |
| Flow control | None |
| Data Terminal Ready | Disabled |
| Request To Send | Enabled |

The device sends only while `RTS` is on. With `RTS` off it holds its replies, and frames sent meanwhile get lost once its buffer is full.

> ESU's own software switches `DTR` on at open and off again about 3 ms later. However, this had no observable effect: the device answers without the pulse, and pulsing `DTR` or holding it on with the track on changed neither its replies nor the track.

## 5. Data link

Everything on the link travels in frames. A frame wraps one payload in a start, its sender, a sequence number and an end, in this order:

| Field | Length | Value | Meaning |
| --- | --- | --- | --- |
| start | 2 | `7F 7F` | a frame begins |
| direction | 1 | `01`, `02` | the sender: the host, the device |
| sequence | 1 | `00` to `7E` | the frame's number; a reply carries the number of the frame it answers |
| payload | 1 or more | | a command or a reply ([section 6](#6-application)) |
| end | 1 | `81` | the frame ends |

The sequence number counts up by one per frame and goes from `7E` back to `00`, so it never needs escaping. It carries on while the port stays open; after the port reopens, a count restarted at `00` is accepted. The device does not check the number: it answers each frame with the number it carried.

The device has no sessions: it keeps its state when the port closes and needs nothing when it opens. Where the scripts and [procedures](procedures.md#5-starting-a-session) say _session_, they mean the host's: the open port and its count.

> A query sent twice with the same number was answered twice, each with that number; a query after four skipped numbers was answered.

Inside the payload, a `7F`, `80` or `81` is sent with `80` in front of it: `7F` as `80 7F`, `80` as `80 80`, `81` as `80 81`. The device removes the `80` before it uses the payload, and escapes its replies the same way. One reply breaks the rule: when a block fetch gets no answer from the decoder, the device answers `07 00 7F` with the `7F` bare ([procedures](procedures.md#4-esu-block-read)). A reader therefore takes a bare `7F` between a frame's start and its end as data. Escaped data cannot produce `7F 7F` inside a reply.

> ESU's software sends the DCC packet `03 3D 97 80 29` as `03 3D 97 80 80 29`.
>
> In a capture of ESU's software reading a _LokSound 5 Nano_, 14 block replies carried 10 880 data bytes: 115 `80`, 7 `7F` and 4 `81`, each escaped, none bare. Unescaped, the 12 memory blocks had the length their requests asked for, and all 14 a matching checksum.
>
> From our own script, every fetch that got no answer from the decoder came back as `7F 7F 02`, sequence, `07 00 7F 81`, the `7F` bare: 11 in a row on the D XI's _LokSound 5 Nano_, and in a capture of ESU's software of 2026-12-11.

A frame carries no checksum of its own. Some payloads carry one: a DCC packet ends in its checksum ([RCN-211](https://normen.railcommunity.de/RCN-211.pdf)), and so do the block read's requests and replies ([procedures](procedures.md#4-esu-block-read)). Escaping is applied to the finished payload, after those checksums are computed.

> On a decoder, reads of CV 128, 129 and 130, whose CV byte is `7F`, `80` and `81`, and verifies whose DCC checksum was `7F`, `80` or `81` were answered correctly: each bit acknowledged in exactly one of its two values, each verify byte acknowledged.

Nothing tells the host when to stop sending. The device buffers about 13 frames and handles them in order; each reply means a frame has been handled. Frames sent beyond the buffer are lost, so the host keeps at most 8 waiting for their reply. Replies the device still owes when the port closes arrive after it opens again; replies already received but unread are gone with the close.

A reply comes once the device has handled its frame and every frame queued before it. A `34` frame is handled when its packets have gone out, so the wait for a reply grows with the repeat counts queued ahead of it ([section 6.5.1](#651-the-head)). A host that sends one frame for each reply it receives keeps the queue full without overrunning it.

> A burst of 48 frames lost the 14th and all after it. Sending a frame for each reply, with 4 frames waiting, lost none of 226 main-track frames.
>
> Three queries left unread for 300 ms before the close: nothing waited after reopening. Two frames of 255 idle packets, the port closed at once and reopened 4 s later: both replies were waiting.

Replies owed from before a close carry the numbers of their frames. A host tells them from new replies by continuing its count after reopening, or by sending nothing until they have arrived.

The first frame after the port opens may go unanswered; the host resends it. A resent frame is carried out again, with the same number or the next one, since the device does not check it; a resent `34` frame whose first copy arrived probably puts its packets on the track twice.

> ESU's software resends its first `01` after about 200 ms.

## 6. Application

### 6.1 Encoding

Numbers longer than a byte (query answers, the block read's offsets) are sent low byte first, in both directions. Dates count seconds from 2000-01-01.

### 6.2 Replies

| Field | Bytes | Meaning |
| --- | --- | --- |
| status | one byte | the track's state |
| result | one byte | whether the command was carried out |
| data | any length, often none | the command's answer |

| Status | Meaning |
| --- | --- |
| `05` | no packet since the track came on, or the track off |
| `07` | a packet, DCC or Motorola, since the track came on |
| `01`, `03` | the same, with bit `04` clear ([unknowns](unknowns.md#21-status-bit-04)) |
| `09` | overcurrent: the device has switched the track off; DCC packets are refused with `04` ([unknowns](unknowns.md#21-status-bit-04) for a short) |

Bit `02` sets with the first packet after `10`, not with `10` itself, and stays set until `10 00 00 00 00` or `00`. From then on the track carries a signal, since the device repeats the last packet ([section 6.5.3](#653-between-packets)).

> After `10` alone, bit `02` stayed clear, polled for 2,5 s.
>
> With the main track on at current `00`, the first packet tripped the device: four packet frames answered status `09` and result `04`, the yellow LED blinked slowly, and a `10 00 00 00 00` straight after was accepted with status `05`.

| Result | Meaning |
| --- | --- |
| `00` | carried out |
| `02` | no such command: a command byte not in [section 6.3](#63-commands) |
| `03` | no such query: `02 09` and above; a current out of range in `10`; a frame too short or too long for its command |
| `04` | refused: a DCC packet with the track off, a change of mode or current in `10` while the track is on, or a block request without `16 00` before it |

> With the track off, `02`, `10` and `34` alone, `10 00 00 00` and `02 00 00` each answered `05 03`; `64` alone answered `05 02`, and the device answered normally after it.

### 6.3 Commands

Every command byte is listed here. `30` and `34` put packets on the track, and `2A` and `2B` carry the block read; their own sections describe them. `12`, `16` and `19` are not understood, and `00`, `14` and `30` only in part.

| Command | Payload | Reply data | Section |
| --- | --- | --- | --- |
| `00` | `00` | none | [6.3.1](#631-00-and-01) |
| `01` | `01` | none | [6.3.1](#631-00-and-01) |
| `02` | `02`, index | four bytes | [6.3.2](#632-02-query) |
| `10` | `10`, mode, `00`, current, `19`; off is `10 00 00 00 00` | none | [6.3.3](#633-10-track-mode) |
| `12` | `12` | one byte | [unknowns](unknowns.md#11-12-countdown) |
| `14` | `14 01 0C 05` | none | [6.3.4](#634-14-acknowledgement-detection) |
| `16` | `16`, one byte | none | [unknowns](unknowns.md#12-16) |
| `18` | `18`, delay | none | [6.3.5](#635-18-wait) |
| `19` | `19`, one byte | none | [unknowns](unknowns.md#13-19) |
| `2A` | `2A 14 79`, request | none | [procedures](procedures.md#4-esu-block-read) |
| `2B` | `2B 14 79`, one byte | block data | [procedures](procedures.md#4-esu-block-read) |
| `30` | `30 1A B6 14 0A 02 12`, packet | none | [6.4](#64-30-motorola-packets) |
| `34` | `34`, settings, head, packet | acknowledgement, with a listening window | [6.5](#65-34-dcc-packets) |

#### 6.3.1 `00` and `01`

ESU's software sends `01`, `00`, `01` right after the port opens, and `00`, `01` before each CV. The device needs neither: right after opening it answers `02 00`, and a read works with nothing else before the setup. `00` switches the track off, as `10 00 00 00 00` does.

> Sent with the track on, `00` answered status `01`, and the `10 02 00 28 19` after it was accepted, which `10` refuses while the track is on.

#### 6.3.2 `02`: query

`02` and an index from `00` to `08` answer four bytes, a number ([section 6.1](#61-encoding)). Indexes `09` and above give result `03`.

| Query | Field in ESU's device read | Example |
| --- | --- | --- |
| `02 00` | ManId, manufacturer | `97 00 00 00`: 151, ESU |
| `02 01` | ProId, product | `FD 00 00 01`: `010000FD` |
| `02 02`, `02 03` | not shown ([unknowns](unknowns.md#22-queries-02-02-02-03-and-02-08)) | `FF FF FF FF` |
| `02 04` | BCode, bootloader version | `5D 00 01 00`: 0.1.93 |
| `02 05` | BDate, bootloader date | `4B 8D 90 2B`: 2023-02-28 |
| `02 06` | ACode, firmware version | `87 00 01 00`: 0.1.135 |
| `02 07` | ADate, firmware date | `96 8D 90 2B`: 2023-02-28 |
| `02 08` | not shown ([unknowns](unknowns.md#22-queries-02-02-02-03-and-02-08)) | `00 00 00 00` |

#### 6.3.3 `10`: track mode

`10` switches the track. The first byte after the command is the mode, the third the maximum track current in steps of 10 mA.

| Frame | Mode | Current |
| --- | --- | --- |
| `10 00 00 00 00` | off | |
| `10 01 00`, current, `19` | main track | `00` to `70`, 0 to 1120 mA |
| `10 02 00`, current, `19` | programming track | `00` to `28`, 0 to 400 mA |

A current out of range is refused with result `03`. ESU's software sends `2D` (450 mA) and `64` (1000 mA) on the main track, its settings of 500 mA and 1000 mA, and on the programming track `28` (400 mA) for DCC service mode and `20` (320 mA) for its block read.

To change mode or current, switch the track off first: while the track is on, any `10` but off is refused with result `04`, the same mode and current included.

> Main track: `00`, `01`, `0F`, `14`, `2D`, `32`, `64`, `65` and `70` accepted; `71` to `7E` and `80` refused. Programming track: `00`, `01`, `10`, `20`, `27` and `28` accepted; `29` to `70` refused. With the main track on at `2D`, `10 01 00 64 19` was refused with `04`, and so was `10 01 00 2D 19`, the frame that had switched it on.
>
> ESU's software follows a main-track `10` with `16 01`.

The device keeps the track's state when the port closes: a track left on stays on, repeating its last packet ([section 6.5.3](#653-between-packets)), until a host switches it off.

> After the port was closed with the track on and reopened, `10 02 00 28 19` was refused with `04`. Closing the port, dropping `RTS` and opening it again changed nothing on the track. With the port closed for 60 s after one idle packet, the idle kept going out.

#### 6.3.4 `14`: acknowledgement detection

`14 01 0C 05` is needed for reads: without it, no acknowledgement is found. It probably sets the detection: **[RCN-216](https://normen.railcommunity.de/RCN-216.pdf)** asks for at least 60 mA (`0C` × 5 mA) for 5 ms (`05`).

#### 6.3.5 `18`: wait

`18` delays the fetch's reply by about its value in milliseconds. ESU's software sends it between a block request and its fetch ([procedures](procedures.md#4-esu-block-read)).

> Against `01`, `18 20` added 29 ms and `18 4B` 60 ms.

### 6.4 `30`: Motorola packets

| Field | Bytes | Meaning |
| --- | --- | --- |
| command | `30` | |
| settings and head | `1A B6 14 0A 02 12` | sent as captured; what they set is not confirmed ([unknowns](unknowns.md#4-motorola-frame)) |
| packet | three bytes | an MM2 packet |

Motorola goes on the main track: ESU's software sends it after `10 01 00 2D 19` and `16 01`, as for DCC, and cycles its frames without pause. The reply carries status and result and nothing more; Motorola has no acknowledgement.

The packet is Märklin's Motorola format, MM2, in the layout of ZIMO's **[MM2 library](https://github.com/ZIMO-Elektronik/MM2)** (`include/mm2/rx/base.hpp`, with Dr. König's format description in its `docs/`): 8 address bits, 2 bits for F0, then 8 data bits in the order A E B F C G D H. The low six bits of the third byte stay clear.

- **Address:** 4 trits, two bits each (`00` for 0, `11` for 1, `10` for open), lowest trit first. `C0` is address 1, `80` address 2, `30` to `20` addresses 3 to 6, `38` address 21; `A9`, address 255, uses the pair `01`, like the library's table for addresses above 80. The decoder's address is CV 1.
- **Speed:** A B C D, A the lowest bit: 0 stop, 1 MM1's reverse, 2 to 15 steps 1 to 14.
- **E F G H:** the direction, or one of F1 to F4 with its state, with MM2's exceptions at speeds 2, 3, 5, 6, 10, 11, 13 and 14. Seen at a stop and at step 1: `0101` forward, `1011` reverse.
- **Functions F5 and on:** packets to the follow-up addresses, the next ones up (_LokSound 5_ manual, CV 49 bit 3).

| Packet | Address | F0 | Speed | E F G H |
| --- | --- | --- | --- | --- |
| `38 04 40` | 21 | off | stop | `0101`, forward |
| `38 11 40` | 21 | off | stop | `1011`, reverse |
| `38 0C 40` | 21 | off | step 1 | `0101`, forward |
| `38 19 40` | 21 | off | step 1 | `1011`, reverse |
| `38 D1 40` | 21 | on | stop | `1011`, reverse |

> 2026-12-13, ESU's software driving addresses 1 and 255 through every direction, speed step and function: all 115 distinct `30` frames decode this way, as speed steps 0 to 14 both ways, F0 on and off, and F1 to F4 on and off at a stop. Address 1 came with F1 to F4 packets for address 2, and a new project's address 3 with packets for 4 to 6.
>
> 2026-12-14, a _LokSound 5 micro_ at address 21 with Motorola switched on (CV 47 = 15): the packets in the table above, from ESU's software. From our own script, `30 1A B6 14 0A 02 12 38 0C 40` after `10 01 00 2D 19` and `16 01` drove the locomotive forward: 660 frames in 15 s, each answered `07 00`.

### 6.5 `34`: DCC packets

| Field | Bytes | Meaning |
| --- | --- | --- |
| command | `34` | |
| settings | four bytes | half-bit lengths of a 1 and a 0, unknown, mode |
| head | two bytes | repeat count, listening window |
| packet | any length | the DCC packet as [RCN-211](https://normen.railcommunity.de/RCN-211.pdf) builds it, checksum included; it ends where the frame ends |

| Use | Settings | Head |
| --- | --- | --- |
| Service mode, reset packets | `3A 64 12 02` | `01 00` |
| Service mode, other packets | `3A 64 12 02` | `05 05` |
| Main track | `3A 74 14 01` | `01 00` |

The settings bytes, in order:

1. Half-bit length of a 1 in µs: `3A`, 58 µs.
2. Half-bit length of a 0 in µs: `74`, 116 µs on the main track; `64`, 100 µs in service mode.
3. `14` on the main track, `12` in service mode ([unknowns](unknowns.md#31-34-third-settings-byte)).
4. The mode, as in `10`.

> On the track, the half-bit of a 0 in service mode measured 99,8 µs.

The device makes no _RailCom_ cutout: the track signal runs straight from a packet's end bit into the next preamble. RCN-217 has a decoder send only in the cutout, so the device receives no _RailCom_.

> Speed (`3F`, 128 steps) and function packets, resent every 0,2 s, drove a **LokSound 5 Nano** with its lights and sounds at 500 mA.
>
> The cutout was missing for each settings and `10` value ESU's software uses, changed one at a time. A POM read (programming on the main) of CV 8 and ESU's decoder test on the main track got only `07 00` in reply.

The device does not hold a service-mode packet back while the main track is on: it puts it on the track. Service-mode packets carry no address, so one sent there reaches every decoder on the track. The device cannot report its mode (status `05` reads the same with the track off and on, [section 6.2](#62-replies)), so the host keeps the mode itself: it begins with `10 00 00 00 00`, which is accepted in any state, and sends service-mode packets only after its own `10 02`.

> With the main track on at `32`, `34 3A 64 12 02 05 05 74 07 00 73` (verify byte, CV 8 = 0) answered status `03`, result `00`, acknowledgement `00`, with no decoder on the track.

#### 6.5.1 The head

The first head byte is the repeat count: how often the packet goes on the track. **[RCN-216](https://normen.railcommunity.de/RCN-216.pdf)** asks for at least five identical service-mode packets. As the first packet after `10`, a repeat count of `00` puts nothing on the track, and the status does not count it as a packet; after other packets its effect is unknown ([unknowns](unknowns.md#33-repeat-count-00-after-a-packet)). ESU's setup sends one reset with head `00 00`, and one with head `14 00`, a repeat count of 20.

> As the first packet after `10`, a reset with head `00 00` answered `05 00`, and the rails stayed at 0 V until off.

The second is how long the device listens for the decoder's acknowledgement: about 2,4 ms per step, per packet sent. With `00`, no acknowledgement is found, apart from the first reset after the track switches on ([section 6.5.2](#652-the-acknowledgement)).

> Reads also worked with a repeat count of two, and took longer with ten. They worked with a listening window from `01` up.

The device handles a frame in about the time its packets take on the track: a service-mode reset about 7,7 ms, and about 9,8 ms each for the function and speed packets to a long address measured on the main track. A packet's time follows from its bits: a 1 takes 116 µs, a 0 200 µs in service mode and 232 µs on the main track.

> 525 resets, 21 frames of 25, took 4,05 s from the first frame to the last reply. Main-track frames of 8 repeats, 4 waiting at a time: a median of 78,1 ms from one reply to the next (46,7 to 125,3 ms, 226 frames).

#### 6.5.2 The acknowledgement

With a listening window other than `00`, the reply to a `34` frame carries one more byte after status and result, on both tracks: not `00` when the decoder acknowledged, `00` when it did not; its value differs between decoders ([unknowns](unknowns.md#32-acknowledgement-value)). With window `00` the reply ends after the result, apart from the first reset below.

The first reset after the track switches on can report one even with listening window `00`, probably the decoder's current draw as it powers up.

> That reset once answered `07 00 06`.
>
> With nothing on the track, resets with head `01 00` and `00 00` answered `07 00`, with `01 05` and `00 05` `07 00 00`; on the main track, idle packets with head `01 00` answered `03 00`, with `01 05` `03 00 00`.

#### 6.5.3 Between packets

The device puts only the host's packets on the track; it makes no idle packets of its own. Once its queue is empty, it repeats the last packet, back to back, until the next packet or `10 00 00 00 00`. The track has three states:

| When | Track |
| --- | --- |
| After `10`, before the first packet | not driven: 0 V across the rails |
| While packets go out | the packets |
| After the last packet | the last packet, repeated |

So the last packet a host sends is what the track carries until it sends another: a speed packet sent last keeps a locomotive running. The preamble read off one capture each was 19 bits for a service-mode reset and 20 for a main-track idle packet; _RCN-216_ asks for at least 20 in service mode.

> One probe on each rail, a meter across them, nothing on the track unless said: 0 V on both rails after `10` alone. After one reset in service mode, the reset repeated for 300 s: 20 one bits (the end bit and the preamble) between runs of zero bits, read off a capture, about 6,3 kHz, 9,1 V AC across the rails. After one idle packet on the main track, the idle repeated for 300 s: `FF 00 FF` with 29 one bits between packets (`FF`, the end bit and the preamble), about 7,05 kHz, 13,1 V AC; the same with a _LokSound 5_ on the track. After 525 resets, the last repeated for 60 s, with no DC across the rails.
