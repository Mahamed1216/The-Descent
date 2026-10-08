# 0058: Voices in the dark

Date: 2026-10-07
Status: Accepted. Milestone 11g of the [Phase 11 plan](../PHASE_11_PLAN.md).
- **Built and tested** on this machine: the instance server's relay, scripted players speaking through the game's own encoder, and the game itself, windowed.
- **Not tested:** a real microphone, and a person listening. Nobody spoke into one during the build.

## Context

The owner asked on 7 October 2026 for proximity voice beside text chat. Their choices:
- voice goes through our own servers;
- TwoVoIP is the library.

The plan's acceptance for 11g: relayed by range, push-to-talk, muffled by doors, mute and block, nothing recorded.

As with chat ([decision 0057](0057-talking-in-the-dark.md)), the darkness rule bears on it: *darkness must conceal information*. A voice must not give away who is in the dark, or where.

## Decision

### The library

[TwoVoIP](https://github.com/goatchurchprime/two-voip-godot-4) (MIT), a GDExtension wrapping:
- Opus, the codec;
- RNNoise, which takes background noise out of the microphone;
- SpeexDSP, for resampling.

Godot has no Opus encoder of its own, so voice cannot be done without such a library.

**Vendored:** release **6.5**, in `game/addons/twovoip/`, with its licence and the three libraries' notices.
- Only the Windows and Linux libraries are kept, about 27 MB; the release's other platforms add about 90 MB more.
- The release archive's SHA-256 is checked, and recorded in the extension's manifest.

**Not 6.6.** 6.6 is the newest release, and fixes a race between decoding and playback. But its encoder's `current_chunk` getter divides by nought until the encoder is set up, and the editor reads every getter when it documents a class. With 6.6 in place, the editor crashes every time it opens the project; this was found when the headless import crashed on the second run. 6.5 has no such getter.

Every script reaches TwoVoIP only through `ClassDB`, never by a typed name. A build without the library therefore still compiles and plays; it simply carries no voice.

### Speaking

- **Push to talk.** Hold the voice key, **V**. It can be changed under CONTROLS, as *Speak aloud (hold)*.
- **The microphone** ([`VoiceMic`](../../game/src/scenes/net/voice_mic.gd)) opens when the key goes down and closes when it comes up, or when the window loses the keys. It is never listening otherwise.
- **While speaking**, a red mark and *Speaking* stand at the bottom left.
- **The encoding.** Each 20 ms frame is cleaned by RNNoise and encoded as 48 kHz mono Opus at 16 kbit/s, tuned for speech.
- **The send.** Each frame goes to the instance server unreliably, in order, on an ENet channel of its own ([`VoiceFeed`](../../game/src/scenes/net/voice_feed.gd)).
- **When the encoder is made.** The encoder is made when the floor opens, not at the first word. Made at the first word, its making held the first words back, and they then went out all at once.

### Passing it on

The instance server ([`InstanceVoice`](../../game/src/scenes/net/instance_voice.gd)) never decodes a frame and never keeps one. For each frame it checks:
- **The speaker:** they can speak, meaning connected, standing, alive and still in their run (`InstancePlayer.can_speak`).
- **The frame:** it is what the game's own encoder makes. [`VoiceRules.is_voice`](../../game/src/domain/net/voice_rules.gd) reads the Opus header: one mono frame of 20 ms, 400 bytes at most. Anything else is dropped, so nobody's decoder is handed what our encoder would not make.
- **The allowance:** sixty frames a second at most from one player ([`VoiceTraffic`](../../game/src/domain/net/voice_traffic.gd)).

It then sends the frame to every other player on the floor who:
- has not muted the speaker, and is not blocked either way;
- is within twelve tiles through open air, the same reach as a line of chat. Through a wall or a shut door a voice reaches only four tiles, and arrives **muffled**.

### Who and where

- **A listener who sees the speaker** is told whose voice it is, by the id of what they see. The voice comes from where the speaker stands: louder near, quieter far. A mark of three bars shows beside the speaker's name.
- **A listener who does not** hears it under a number below nought, new for each thing said. It comes from nowhere in particular, at one loudness, low-passed when muffled.

A voice in the dark gives away that somebody is near, as a footstep does, but not who or where. As with a line, the dark hides the speaker.

There is no voice to the party across the floor. The party has `/p ` in chat.

### Hearing

[`VoiceSpeakers`](../../game/src/scenes/net/voice_speakers.gd) plays each voice from a stream of its own:
- **Held back** an eighth of a second, so frames a little late still play in turn.
- **One lost frame** is covered by Opus's in-band error correction from the next.
- **The buses:** voices play on a new `Voice` bus. Muffled ones play on `VoiceMuffled`, a low-pass filter at 800 Hz that feeds `Voice`.
- **Settings:** the TALK page gains *Voices* (on or off), *Voice volume*, and *Microphone*, which picks among the machine's own.

**Mute and block** are chat's, and govern voices too. Whoever may not read a player may not hear them.

**Nothing is recorded**, on the server or on any machine. A report (decision 0057) carries lines of chat, never voice.

### ENet no longer drops packets under load

Found while testing: the first second anybody spoke in a session lost up to 85% of its frames. Every later second lost none. The cause was ENet's throttle on unreliable packets. It drops more of them the busier the line, and the line is busiest while a floor is first shown, a tile at a time.

The same throttle had been dropping Netfox's inputs and states then, too. The instance server and each player's machine now turn it off for their connection (`InstanceLink.keep_unreliable`). What goes unreliably is small, and worse lost than late.

## Tests

| Suite | What it covers |
|---|---|
| `voice_rules_test.gd` (4) | Clear as far as a line through open air; muffled through a wall only from close by; reaching exactly whom a line reaches; only one mono frame of 20 ms passing |
| `voice_traffic_test.gd` (3) | Sixty frames a second at most, each player apart; each thing said under a number of its own below nought, new after a pause or a fresh start; a player gone forgotten |
| `voice_round_trip_test.gd` (5) | The library is here; every frame the game's encoder makes is one the server passes on, numbered in order; what was said is decoded, held back and begun, and heard from a seen speaker; a muffled voice plays through the muffle; voices turned off play nothing |

**The instance smoke** adds a fourth instance, dark:
- Lit, Quill's voice reaches Rook as Quill's.
- In the dark, it reaches Rook under a number that says nothing of who, and from nowhere in particular.
- Of a hundred and fifty frames sent at once, sixty pass.
- What no encoder makes never passes.
- Once Rook mutes Quill, nothing more of Quill reaches Rook.
- Sage, far off, hears nothing, and Quill is never sent their own voice.

The scripted player speaks through the game's own encoder: a tone at the rate a microphone gives sound.

**The game, windowed,** was pictured with the speaking mark beside a speaker's name. It ran on the dummy audio driver, so nothing played aloud.

**Deliberate breaks:** five were made and each was caught:
- an unseen speaker sent under their id;
- no allowance;
- junk passed on;
- a mute ignored;
- walls not muffling.

## Consequences

- **Voice costs bandwidth, not storage.** A speaker sends about two kilobytes a second. The server sends each listener the same for each voice they hear, and keeps nothing.
- **A platform without the library has no voice.** Today that is every platform but Windows and Linux.
- **6.5 shares its playback buffer between threads without atomics.** On x86-64 the worst that should come of it is a few wrong samples. 6.6 fixes it, and is the upgrade once its getter is guarded upstream.

### For the owner to decide

1. Whether the party should have a voice across the floor, as it has in chat.
2. Push to talk only. Voice activation, which TwoVoIP supports, would keep the microphone open.
3. Voices on by default.
