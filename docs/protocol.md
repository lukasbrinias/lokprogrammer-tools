# LokProgrammer serial protocol

How to talk to an **[ESU LokProgrammer](https://www.esu.eu/en/products/lokprogrammer/)** device over its serial port, as learned by capturing the traffic of the _ESU LokProgrammer_ software (version `5.3.0`), from my own probes over the serial port, and from measurements of the signal on the track. What is sent without being understood is in [`unknowns.md`](unknowns.md).

## 1. Overview

The _LokProgrammer_ is a track driver with an acknowledgement detector. For any DCC decoder, the host builds every packet; the device puts it on the track and reports whether the decoder acknowledged it. Communication flows as follows:

```text
host  --- frames -->  LokProgrammer  -- track signal -->  decoder
host  <-- replies --  LokProgrammer  <-- ack current ---  decoder
```

A faster **[block read](#104-esu-block-read)** of ESU's own decoders is supported. It receives no **[RailCom](https://normen.railcommunity.de/RCN-217.pdf)** ([section 9.4](#94-main-track-packets)).

## 2. Notation

In this document, bytes are hexadecimal, with two digits each: `7F`. The device's own numbers longer than a byte (query answers, block offsets) are sent low byte first. DCC packets keep RCN's byte order. A value that a byte encodes stays with the byte (`3A`, 58 µs). Measured times and limits live only in [section 11](#11-timing-and-limits).

Everything here was seen in captures or probes; _probably_ marks the few hypotheses left. Where a frame or field is used without being understood, a link to [`unknowns.md`](unknowns.md) says so.

A quoted paragraph holds what backs a statement, or what ESU's software does where the protocol leaves a choice; the protocol reads complete without them.

### 2.1 Terms

- **Host:** the computer that drives the device over the serial link ([section 4](#4-the-serial-link)).
- **Device:** the _LokProgrammer_, which the host drives ([section 1](#1-overview)).
- **Frame:** one message on the serial link, in either direction ([section 5](#5-frame)).
- **Payload:** what a frame carries between its header and its end byte ([section 5](#5-frame)).
- **Command:** the first byte of a payload from the host ([section 7](#7-commands)).
- **Reply:** the device's frame in answer to one frame from the host ([section 6](#6-reply)).
- **Session:** the frames from connect to switching the track off ([section 10.1](#101-session)).
- **Main track** and **programming track:** the two track modes, operating mode and DCC service mode ([section 7.3](#73-10-track-mode)).

## 3. The layers at a glance

A frame from the host that asks a decoder whether CV 8 holds 78, and its reply:

```text
7F 7F   01    2C    34    3A 64 12 02   05 05   74 07 4E 3D   81
start   dir   seq   cmd   settings      head    DCC packet    end
                    └──────────────── payload ────────────┘

7F 7F   02    2C    07       00       06                      81
start   dir   seq   status   result   data                    end
                    └──────── payload ───┘
```

The serial link carries frames ([section 4](#4-the-serial-link) and [section 5](#5-frame)). A frame carries a payload: a command from the host ([section 7](#7-commands)), a reply from the device ([section 6](#6-reply)). Command `34` carries a DCC packet for the track ([section 9](#9-dcc-packets)).

## 4. The serial link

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

> ESU's own software switches `DTR` on at open and off again right after ([section 11](#11-timing-and-limits)). However, this had no observable effect: the device answers without the pulse, and pulsing `DTR` or holding it on with the track on changed neither its replies nor the track.

## 5. Frame

| Field | Bytes | Meaning |
| --- | --- | --- |
| start | `7F 7F` | |
| direction | `01` or `02` | `01` from the host, `02` from the device |
| sequence | one byte | `00` to `7E`; the reply carries the same one |
| payload | any length | a command, or a reply |
| end | `81` | |

Inside the payload, a `7F`, `80` or `81` is sent with `80` in front of it: `7F` as `80 7F`, `80` as `80 80`, `81` as `80 81`. Escaping is applied to the finished payload, after its checksums are computed ([unknowns](unknowns.md#61-checksums-and-escaping)). The device does not always escape a `7F` in its replies: `07 00 7F` came without the `80`.

The sequence number counts up by one per frame and goes from `7E` back to `00`, so it never needs escaping. It carries on from one session to the next while the port stays open.

Nothing tells the host when to stop sending. The device buffers a few frames and handles them in order; each reply means a frame has been handled. Frames sent beyond the buffer are lost, so the host keeps only a few waiting for their reply ([section 11](#11-timing-and-limits)).

## 6. Reply

| Field | Bytes | Meaning |
| --- | --- | --- |
| status | one byte | the track's state |
| result | one byte | whether the command was carried out |
| data | any length, often none | the command's answer |

| Status | Meaning |
| --- | --- |
| `05` | no DCC signal on the track |
| `07` | DCC signal on the track |
| `01`, `03` | the same, with bit `04` clear ([unknowns](unknowns.md#21-status-bit-04)) |

Bit `02` is the DCC signal. It sets with the first DCC packet after `10`, not with `10` itself.

> After `10` alone, bit `02` stayed clear, polled for 2,5 s.

| Result | Meaning |
| --- | --- |
| `00` | carried out |
| `03` | no such query: `02 09` to `02 0F` |
| `04` | refused: a DCC packet with the track off, a change of mode in `10` while the track is on, or a block request without `16 00` before it |

## 7. Commands

Every command byte is listed here. `30` and `34` put packets on the track, and `2A` and `2B` carry the block read; their own sections describe them. `12`, `16` and `19` are not understood.

| Command | Payload | Reply data | Section |
| --- | --- | --- | --- |
| `00` | `00` | none | [7.1](#71-00-and-01-connect) |
| `01` | `01` | none | [7.1](#71-00-and-01-connect) |
| `02` | `02`, index | four bytes | [7.2](#72-02-query) |
| `10` | `10`, mode, `00`, current, `19` | none | [7.3](#73-10-track-mode) |
| `12` | `12` | one byte | [unknowns](unknowns.md#12-12-countdown) |
| `14` | `14 01 0C 05` | none | [7.4](#74-14-acknowledgement-detection) |
| `16` | `16`, one byte | none | [unknowns](unknowns.md#14-16) |
| `18` | `18`, delay | none | [7.5](#75-18-wait) |
| `19` | `19`, one byte | none | [unknowns](unknowns.md#15-19) |
| `2A` | `2A 14 79`, request | none | [10.4](#104-esu-block-read) |
| `2B` | `2B 14 79`, one byte | block data | [10.4](#104-esu-block-read) |
| `30` | `30`, then partly known | unknown | [8](#8-motorola-packets) |
| `34` | `34`, settings, head, packet | acknowledgement | [9](#9-dcc-packets) |

### 7.1 `00` and `01`: connect

A session starts with `01`, `00`, `01` right after the port opens, and with `00`, `01` while it stays open ([unknowns](unknowns.md#11-00-session-start)). The first `01` after opening may go unanswered; resend it ([section 11](#11-timing-and-limits)).

### 7.2 `02`: query

`02` and an index from `00` to `08` answer four bytes, a number with its low byte first. Dates count seconds from 2000-01-01. Indexes `09` to `0F` give result `03`.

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

### 7.3 `10`: track mode

`10` switches the track. Its first byte is the mode, its third the maximum track current ([unknowns](unknowns.md#31-10-track-current-and-the-constant-bytes)).

| Frame | Mode |
| --- | --- |
| `10 00 00 00 00` | off |
| `10 01 00 2D 19` | main track, 500 mA |
| `10 01 00 64 19` | main track, 1000 mA |
| `10 02 00 28 19` | programming track, DCC service mode |
| `10 02 00 20 19` | programming track, ESU block read |

To change mode, switch the track off first: `10` with the other mode while the track is on is refused with result `04`.

> ESU's software follows a main-track `10` with `16 01`.

### 7.4 `14`: acknowledgement detection

`14 01 0C 05` is needed for reads: without it, no acknowledgement is found ([unknowns](unknowns.md#13-14-01-0c-05-acknowledgement-detection)).

### 7.5 `18`: wait

`18` delays the fetch's reply by about its value in milliseconds. ESU's software sends it between a block request and its fetch ([section 10.4](#104-esu-block-read)).

## 8. Motorola packets

Motorola packets go out with command `30` in place of `34`. A frame captured from ESU's software is `30 1A B6 14 0A 02 12 30 04 40`; its layout is only partly understood ([unknowns](unknowns.md#4-motorola-frame)).

## 9. DCC packets

### 9.1 Command `34`

| Field | Bytes | Meaning |
| --- | --- | --- |
| command | `34` | |
| settings | four bytes | half-bit lengths of a 1 and a 0, unknown, mode |
| head | two bytes | repeat count, listening window |
| packet | any length | the DCC packet, checksum included; it ends where the frame ends |

| Use | Settings | Head |
| --- | --- | --- |
| Service mode, reset packets | `3A 64 12 02` | `01 00` |
| Service mode, other packets | `3A 64 12 02` | `05 05` |
| Main track | `3A 74 14 01` | `01 00` |

The settings bytes, in order:

1. Half-bit length of a 1 in µs: `3A`, 58 µs.
2. Half-bit length of a 0 in µs: `74`, 116 µs on the main track; `64`, 100 µs in service mode.
3. `14` on the main track, `12` in service mode ([unknowns](unknowns.md#32-34-third-settings-byte)).
4. The mode, as in `10`.

### 9.2 The head

The first head byte is the repeat count: how often the packet goes on the track. **[RCN-216](https://normen.railcommunity.de/RCN-216.pdf)** asks for at least five identical service-mode packets. ESU's setup sends one reset with head `00 00` and one with `14 00`, 20 resets.

The second is how long the device listens for the decoder's acknowledgement, in steps per packet sent ([section 11](#11-timing-and-limits)). With `00`, no acknowledgement is found.

> Reads also worked with a repeat count of two, and took longer with ten. They worked with a listening window from `01` up.

### 9.3 Service-mode packets

| Packet | Bytes |
| --- | --- |
| Reset | `00 00 00` |
| Verify bit | `78`, CV − 1, `111K DBBB`, checksum |
| Verify byte | `74`, CV − 1, value, checksum |
| Write byte | `7C`, CV − 1, value, checksum |

These are _RCN-216_'s direct-mode packets: CV 1 is sent as `00`, CVs above 256 put their two high bits into the first byte, and the checksum is the XOR of the three bytes before it. In "verify bit", K = 0, D is the bit value asked about and BBB the bit number.

Each service-mode packet is followed by at least three reset packets, _RCN-216_'s minimum before the next command, queued so the track carries packets back to back.

> ESU's software sends five; three are faster ([section 11](#11-timing-and-limits)).

### 9.4 Main-track packets

On the main track the packets are ordinary operating-mode packets with the decoder's address, for example `C3 F9 60 5A`: address 1017, speed 0 forward.

The device makes no _RailCom_ cutout: the track signal runs straight from a packet's end bit into the next preamble. RCN-217 has a decoder send only in the cutout, so the device receives no _RailCom_.

> Speed (`3F`, 128 steps) and function packets, resent every 0,2 s, drove a **LokSound 5 Nano** with its lights and sounds at 500 mA.
>
> The cutout was missing for each settings and `10` value ESU's software uses, changed one at a time. A POM read of CV 8 and ESU's decoder test on the main track got only `07 00` in reply.

### 9.5 The acknowledgement

The reply to a service-mode packet is `07 00` and one more byte: not `00` when the decoder acknowledged, `00` when it did not. Its value differs between decoders ([unknowns](unknowns.md#33-acknowledgement-value)).

The first reset after the track switches on can report one even with listening window `00`, probably the decoder's current draw as it powers up.

> That reset once answered `07 00 06`.

## 10. Procedures

### 10.1 Session

A session can hold any number of reads and writes.

1. **Connect:** `01`, `00`, `01` ([section 7.1](#71-00-and-01-connect)).
2. **Queries** `02 00` to `02 08` ([section 7.2](#72-02-query)).
3. **Setup:** `10 02 00 28 19` and `14 01 0C 05`.
4. **Reset packets:** 15, in bursts of five.
5. **Reads and writes**, one after the other.
6. **End:** `10 00 00 00 00`.

> ESU's software opens one session per CV. Its setup also holds a reset with head `00 00`, `16 02`, a reset with head `14 00` and `12`, in that order after `10`. With these four left out, reads gave the same values at the same speed. On a _LokSound 5_, the reset with head `00 00` and `16 02` together made "verify byte" fail at random: 4 of 9 acknowledged, against 9 of 9 with either one left out. Bit reads were not affected.

### 10.2 Reading a CV

Eight "verify bit" packets ask "is bit n zero?" for n = 0 to 7; an acknowledgement means it is. One "verify byte" packet then checks the value built from the eight answers. With no decoder on the track every bit reads as 1, and the check of 255 fails.

> ESU's software then tries the whole read again, three times in all.

### 10.3 Writing a CV

One "write byte" packet, followed by reset packets. The decoder acknowledges a write like a verify.

> ESU's software follows it with five reset packets and, without an acknowledgement, resends it, five times in all.

### 10.4 ESU block read

ESU decoders are read in blocks instead of bit by bit.

1. **Session** as in [section 10.1](#101-session), up to `10 02 00 20 19` in place of `10 02 00 28 19`.
2. **Setup:** `34 0C 0C 64 64 00 00`, `34 14 14 14 0A 00 00`, `34 64 64 04 02 00 00`, three `34` frames without a packet ([unknowns](unknowns.md#51-the-34-frames-without-a-packet)).
3. **Start:** `16 02`, `19 10`, `16 00`, `18 05`, and an information request for index `00` with tag `00`, fetched with `2B 14 79 05`. `16 00` is required before a request; `16 02` and `19` follow ESU's software ([unknowns](unknowns.md#14-16), [unknowns](unknowns.md#15-19)).
4. **Requests**, each in three frames, as below.

| Frame | Bytes |
| --- | --- |
| Request | `2A 14 79`, tag, command, arguments, checksum |
| Wait | `18`, one byte: `01` after an information request, `4B` after a memory read |
| Fetch | `2B 14 79 C8`; the reply is `07 00`, tag, `00`, data, checksum |

The tag counts up from `01` with each request. Each checksum is the XOR of the bytes from the tag on ([unknowns](unknowns.md#52-14-79) for the `14 79`). The wait is not needed for the data: with `18 01` a whole block still comes back. The fetch's last byte does not matter either: `05` and `C8` both return the whole block.

| Request | Arguments | Answer |
| --- | --- | --- |
| `02`, information | one byte, index `00` to `09` | four bytes |
| `04`, memory | offset (two bytes, low first), length | that many bytes |

Information index `00` answers `97 00 00 00`: 151, ESU's NMRA manufacturer ID ([unknowns](unknowns.md#53-information-indexes-01-to-09) for the others).

> A full read of the **ESU 50719** asked for ten blocks of 248 bytes, offsets `0000` to `08B8`; in it, the text "ESU Carlite 2.0".

## 11. Timing and limits

| Quantity | Value |
| --- | --- |
| DTR pulse at open (ESU's software) | about 3 ms |
| Frames the device buffers | about 13; a burst of 48 lost the 14th and all after it |
| Frames safely in flight | 8 |
| Resend of the first `01` | about 200 ms (ESU's software) |
| Track voltage, nothing on the track | ±14,2 V |
| Acknowledgement window | about 2,4 ms per step, per packet sent |
| `18` delay against `01` | `20`: +29 ms; `4B`: +60 ms |
| CV read, 5 resets after each packet | about 1 s |
| CV read, 3 resets after each packet | about 0,66 s |
| Block read | about 2 KB/s; with `18 01`, a block of 248 bytes about 115 ms after its request |
