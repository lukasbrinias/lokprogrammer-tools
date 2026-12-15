# LokProgrammer procedures

How a host reads and writes decoder CVs with the [ESU LokProgrammer](https://www.esu.eu/en/products/lokprogrammer/), built on the commands of [`protocol.md`](protocol.md). The notation follows [`protocol.md`](protocol.md#2-notation): a quoted paragraph holds what backs a statement, or what ESU's software does where a procedure leaves a choice.

## 1. Reads and writes

Reads and writes follow the sequence of _[RCN-216](https://normen.railcommunity.de/RCN-216.pdf)_ and use its direct-mode packets: reset, verify bit, verify byte and write byte. Each packet goes out in a `34` frame, and the frame's repeat count says how many times ([`protocol.md`, section 6.5.1](protocol.md#651-the-head)): one frame with head `19 00` puts 25 resets on the track. All frames of a sequence are queued, so the track carries packets back to back. Any number of reads and writes can follow one setup.

1. **Off:** `10 00 00 00 00`, then the track stays off for at least 1 s. The device keeps the track's state across a port close ([`protocol.md`, section 6.3.3](protocol.md#633-10-track-mode)), and _RCN-216_ asks for 1 s off on the way from the main track to the programming track.
2. **Setup:** `10 02 00 28 19` and `14 01 0C 05`.
3. **Power-on resets:** at least 25.
4. **Reads and writes**, one after the other, each a command sequence:
   1. At least 3 resets, before the first command after power-on only. A command that follows another needs none: the resets after the one before stand in ([_RCN-216_](https://normen.railcommunity.de/RCN-216.pdf), section 4, page 5).
   2. The command, at least 5 identical packets: one frame with head `05 05`.
   3. Resets until the command's acknowledgement window has passed. The window starts at the end of the command's first packet and lasts at least 50 ms for a read, 100 ms for a write, and 1 s for a write to CV 7 or CV 8.
5. **Run-out:** resets for at least 100 ms after the last window.
6. **Off:** `10 00 00 00 00`; until then the device keeps repeating the last reset ([`protocol.md`, section 6.5.3](protocol.md#653-between-packets)).

The window starts at the end of the first command packet, so the other 4 command packets, about 8 ms each, use up about 32 ms of it. At about 7,7 ms per reset on the track ([`protocol.md`, section 6.5.1](protocol.md#651-the-head)), the resets after the command number 3 for a read (50 ms), 9 for a write (100 ms) and 126 for a write to CV 7 or CV 8 (1 s). The run-out's 100 ms take 13.

The sequence also meets _NMRA S-9.2.3_ (2012), which asks for less: 20 packets at power-on, and 6 write or reset packets after a write.

> ESU's software runs the whole sequence once per CV, each time after `00`, `01` (`01`, `00`, `01` the first time) and the queries `02 00` to `02 08` ([`protocol.md`, section 6.3.1](protocol.md#631-00-and-01), [`protocol.md`, section 6.3.2](protocol.md#632-02-query)). Its setup also holds four frames after `10`: a reset with head `00 00`, `16 02`, a reset with head `14 00` and `12`. With these four frames left out, reads gave the same values at the same speed. On a _LokSound 5_, the reset with head `00 00` and `16 02` together made "verify byte" fail at random: 4 of 9 acknowledged, against 9 of 9 with either one left out. Bit reads were not affected.
>
> ESU's software sends five resets after each packet, each in a frame of its own with head `01 00`. A CV read took about 1 s with five such resets after each packet, and about 0,66 s with three.

## 2. Reading a CV

Eight "verify bit" packets ask "is bit n zero?" for n = 0 to 7; an acknowledgement means it is. One "verify byte" packet then checks the value built from the eight answers. With no decoder on the track every bit reads as 1, and the check of 255 fails.

> ESU's software then tries the whole read again, three times in all.

## 3. Writing a CV

One "write byte" command sequence ([section 1](#1-reads-and-writes)), with the write's acknowledgement window of 100 ms, or 1 s for CV 7 and CV 8. The decoder acknowledges a write like a verify.

> ESU's software follows it with five reset packets and, without an acknowledgement, resends it, five times in all.

## 4. ESU block read

ESU decoders are read in blocks instead of bit by bit.

1. **Off and on:** `10 00 00 00 00`, then `10 02 00 20 19`, with no `14 01 0C 05` and no resets.
2. **Setup:** `34 0C 0C 64 64 00 00`, `16 02`, `34 0C 0C 64 64 64 00`, `16 00`, `18 05`, `34 14 14 14 0A 00 00`, `16 02`, `34 14 14 14 0A 04 00`. The `34` frames carry no packet, and two of them a repeat count ([unknowns](unknowns.md#51-the-34-frames-without-a-packet)).
3. **Start:** `34 64 64 04 02 00 00`, `16 02`, `19 10`, `16 00`, `18 05`, then an information request for index `00` with tag `00`, `18 01`, and the fetch `2B 14 79 05`. `16 00` is required before a request. `19` is required once after the device powers up: the device keeps its value through off and across port closes until it loses power. `16 02` is not needed and follows ESU's software ([unknowns](unknowns.md#12-16), [unknowns](unknowns.md#13-19)).
4. **Requests**, each in three frames, as below.

> On a _LokSound 5 Nano_, section 1's setup (`10 02 00 20 19`, `14 01 0C 05`, 25 resets) followed by the three `34` frames with head `00 00` left every fetch answering `07 00 7F`; with ESU's frames above, every information request was answered. ESU's software runs the start three times, with `19 10`, `19 0E` and `19 12`, on the _ESU 50719_ and the _LokSound 5 Nano_ alike.
>
> On the _LokSound 5 Nano_, from our script, after the device had been powered off and on: the start without `16 02` and `19` got `07 00 7F` for all 13 requests (the start's, indexes `01` to `0A`, two memory blocks), and so did the start with `16 02` but no `19`. With `19 10` and no `16 02`, all 13 were answered; a start without both then answered all 13 too, as had the runs without `19` before the power cycle, each after a run that sent `19 10`. Without `16 00`, every request was refused with result `04`.

| Frame | Bytes |
| --- | --- |
| Request | `2A 14 79`, tag, command, arguments, checksum |
| Wait | `18`, one byte: `01` after an information request, `4B` after a memory read |
| Fetch | `2B 14 79 C8`; the reply is `07 00`, tag, result, data, checksum |

The result is `00` with the data, or `03` with none. When the decoder does not answer at all, the reply is `07 00 7F`, with no tag or checksum. The tag of information and memory requests counts up by one with each request of the kind, from `01` after the start's `00`. Each checksum is the XOR of the bytes from the tag on ([unknowns](unknowns.md#52-14-79) for the `14 79`). The wait is not needed for the data: with `18 01` a whole block still comes back. The fetch's last byte does not matter either: `05` and `C8` both return the whole block.

> With `18 01`, a block of 248 bytes came back about 115 ms after its request.

| Request | Arguments | Answer |
| --- | --- | --- |
| `02`, information | one byte, index `00` to `09` | four bytes |
| `04`, memory | offset (two bytes, low first), length: `F8` on the _ESU 50719_, `E0` on a _LokSound 5 Nano_, which answers `F8` with result `03` | that many bytes |
| `08`, flash ID | none | three bytes |
| `09`, sound memory page | page number (two bytes, low first) | 4096 bytes |

ESU's software sends `08` and `09` to a _LokSound 5 Nano_, each with tag `01`, but not to the _ESU 50719_. Neither is needed before the other requests, nor `08` before `09`.

`08` probably reads the JEDEC ID of the decoder's flash chip: manufacturer, memory type and capacity. `1C 70 18` is EON's EN25QH128, 16 MiB, in the Linux kernel's table (`drivers/mtd/spi-nor/eon.c`); a _LokSound 5_ may carry a Winbond W25Q128JV instead, which would answer `EF 40 18`.

`09` reads one 4096-byte page of that flash, `0000` to `0FFF`. Page `0000` points at the sound project's metadata: bytes 4 to 6 are its byte address, low first (`00 10 FE`, `0xFE1000`, page `0FE1`), bytes 7 and 8 its length (`FA 03`, 1018). The metadata is an XML file naming each sound slot, as a gzip stream, whose trailer carries a CRC32; ESU's software copies it into its `.esux` project file. The other pages hold the sound project itself, which these documents leave out. What page `0000`'s first four bytes and its last 32 mean is unknown ([unknowns](unknowns.md#53-page-0000)).

> On the D XI's _LokSound 5 Nano_, `08` answered `1C 70 18`. Page `0000` held `01 00 01 00 00 10 FE FA 03 00`, then zeros up to 32 bytes at its end; page `0FE1` a gzip stream of 1018 bytes, then zeros, which unpacked to 5474 bytes of XML in ESU's `LOKPROGRAMMER/Metadata` namespace ("BR 98.8 Bayr. GtL 4/4", "Pfeife", "Kohle schaufeln", ...). Sent from our script, with and without `08` before the `09`s, all three answers matched ESU's capture byte for byte. Every page asked for answered 4096 bytes: all of `0000` to `01FF` and `0FE1` to `0FFF`, and 23 others between. With one bit of the gzip stream flipped, unpacking failed its CRC check.

The information request's index selects one of ten fields, each four bytes, low byte first. Dates count seconds from 2000-01-01; a version is patch, `00`, minor, major (`B8 00 0E 05` is 5.14.184).

| Index | Field |
| --- | --- |
| `00` | manufacturer: `97 00 00 00`, 151, ESU's NMRA manufacturer ID |
| `01` | product ID |
| `02` | serial |
| `03` | production date |
| `04` | production info |
| `05` | bootcode version |
| `06` | bootcode date |
| `07` | firmware version |
| `08` | firmware date |
| `09` | firmware type |

> Read from a _LokSound 5 Nano_ and two _ESU 50718_ interior lights. On one light every field matched ESU's software for it: serial `FA097E0C`, product ID `010000E5`, production date 2085-06-14 (as the software shows it), firmware 5.1.8 of 2026-02-04, bootcode 5.0.1 of 2024-07-25, firmware type 53. On the _LokSound 5 Nano_ the firmware version matched (5.14.184); production info read `FFFFFFFF` on all three.
>
> A full read of the **ESU 50719** asked for ten blocks of 248 bytes, offsets `0000` to `08B8`; in it, the text "ESU Carlite 2.0". A full read of the D XI's **LokSound 5 Nano** asked for information indexes `00` to `09`, their tag counting from `01`, then sent a request with command `08` and no arguments, then asked for twelve blocks of 224 bytes, offsets `0000` to `09A0`, their tag again from `01`. From our script, the _LokSound 5 Nano_ returned all twelve 224-byte blocks with and without the `08` request, each with a matching checksum; 248-byte blocks answered result `03` with and without it.

## 5. Starting a session

Before its first command after the port opens, a host makes sure the device answers ([`protocol.md`, section 5](protocol.md#5-data-link)):

1. **Clear:** read and discard what arrives until nothing comes for 250 ms. Replies the device still owed when the port last closed arrive after it opens again.
2. **Query:** `02 00`, resent every 250 ms until answered, 10 times at most. The first frame after the port opens may go unanswered, and a query changes nothing on the device ([`protocol.md`, section 6.3.2](protocol.md#632-02-query)).
3. **Drain, if the answer was late:** an answer to a later try, or with another number, may be a reply owed from before. Its number can equal the host's, since a count restarted at `00` meets the numbers of the last session. Read and discard until nothing comes for 5 s (a frame of 255 repeats takes up to about 2,5 s), then send `02 00` once more and check its number: nothing else is in flight, so the number is the host's own.

> 2026-12-15, the main track on at 500 mA, 8 frames of 255 idle packets queued and the port closed at once. After reopening, the owed replies, numbered 3 to 10, came about 1,7 s apart, the last 13,8 s after the port opened, and the host's own tries 0 to 3 were answered after them. A start that took the first reply with its own number (5, from the owed ones) as its answer returned after 5,1 s with the other owed replies unread. With the drain, the start took 8,4 s for 2 owed frames and 18,8 s for 8, and a query straight after answered all nine; with nothing owed it took 0,3 s.

The device keeps its state across a port close, so the track is as the last host left it: a track left on is still on, repeating its last packet. A host that wants it off sends `10 00 00 00 00` next ([`protocol.md`, section 6.3.3](protocol.md#633-10-track-mode)).
