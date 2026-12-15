# picoruby-amy

The [AMY](https://github.com/shorepine/amy) synthesizer engine for PicoRuby,
playing through the board's I2S audio output and presented as a
[picoruby-midi](https://github.com/kirikak2/picoruby-midi) transport, so it is
driven like any other MIDI device. Without picoruby-midi it is a
[picoruby-midibase](#with-picoruby-midibase) sound generator.

AMY (MIT, Brian Whitman and Dan Ellis) covers DX7-style FM, Juno-6 style
analog, PCM, partials and a piano; it ships 128 DX7 and 128 Juno presets. This
gem wraps two of them as *parts* with named parameters: `AMY::FM` (the DX7
presets) and `AMY::Synth` (a subtractive synth laid out like the Juno presets).

## Usage

```ruby
require 'midi'
require 'amy'

amy = AMY::Transport.instance          # MIDIDevices.amy on Midori
fm  = amy.add_fm(channel: 0, voices: 6, patch: 128)   # DX7 presets: 128..255
dev = MIDI::Device.new(amy)            # a MIDI transport like any other
dev.trigger(60, 100, duration: 300)

fm.algorithm = 5                 # 1..32
fm.feedback  = 0.4
fm.op(2).ratio  = 3.5            # DX7 operator numbering, 1..6
fm.op(2).level  = 0.8
fm.op(1).envelope(attack: 10, decay: 300, sustain: 0.5, release: 400)
fm.filter_freq = 2000            # turns a lowpass on
fm.reverb = 0.3
```

### Parts and channels

The engine holds up to 16 parts, added with `add_fm` / `add_synth` (on the
transport, or as `AMY.add_fm` / `AMY.add_synth`). Each listens on the MIDI
channel given (0-based, as in `MIDI::Device`); any number of parts may share
a channel, and a message on it reaches all of them -- a layer. A channel with
no part is silent.

```ruby
bass = amy.add_synth(channel: 0, voices: 2, patch: 3)
pad  = amy.add_fm(channel: 1, voices: 6, patch: 130)
bell = amy.add_fm(channel: 1, voices: 4, patch: 140)   # layered with pad

dev.note_on(48, 100)               # bass
dev.note_on(60, 100, channel: 1)   # pad and bell

bell.channel = 2                   # move it (nil = listen on no channel)
bell.voices  = 2                   # reloads its patch
amy.parts(channel: 1)              # => [pad]
bell.remove                        # frees its voices; AMY.remove_all for all
```

Each part is its own AMY synth (`part.synth_number`, taken from the free ones,
unrelated to the channel), so presets, parameters, CC mappings and volume are
per part. Program Change and CCs on a channel reach every part on it. The bus
effects (`reverb`, `chorus`, `echo`) are shared by all parts. `AMY.reset`
removes every part.

`AMY::FM.new(...)` / `AMY::Synth.new(...)` are the same as `add_fm` /
`add_synth`. For a synth built by hand with `AMY.command`, `AMY.bind(synth,
channel)` makes a channel play it (keep its number clear of the parts', e.g.
16 and down).

### Two ways to control a parameter

* **CC mapping inside AMY** — `fm.map_cc(74, :filter_freq)`. AMY applies the
  CC itself, so any MIDI source (an on-screen knob sending CC, a keyboard)
  works and no Ruby runs per change. Mappable: `:filter_freq`, `:resonance`,
  `:feedback`, `:pan`, `:portamento`, `:volume`, `:reverb`, `:chorus`, and per
  operator `:level` / `:ratio` (with `op:`).
* **Direct set** — for what AMY cannot map to a CC (envelopes, algorithm,
  patch): `fm.set(:attack, 30, op: 2)`, `fm.op(2).attack = 30`,
  `fm.algorithm = 7`. Call these from a `UI.knob` block or a
  `MIDI::Input#on(:control_change)` handler. `AMY.scale(v, min, max, log:)`
  maps 0..127 to a range.

Envelopes are breakpoint lists that AMY takes whole, so each operator keeps
its ADSR in Ruby and resends it on every change.

`fm.patch = n` (and `fm.refresh`) reads the preset back from AMY, so
`fm.algorithm`, `fm.feedback` and `fm.op(n).level / ratio / attack / decay /
sustain / release` report the preset's values -- e.g. to move knobs there
with `UI.knob_set(i, AMY.unscale(fm.op(1).attack, 1, 2000, log: true),
notify: false)`. A DX7 envelope has more stages than an ADSR and is
summarised (attack = first stage, decay = the middle stages, sustain = the
level held, release = last stage); changing one stage then replaces the
operator's DX7 envelope with an ADSR built from those values.

### Subtractive synth: `AMY::Synth`

Up to four oscillators summed into one filter and amplifier, one LFO, and
two ADSR envelopes (amp, filter). The voice is laid out like AMY's Juno-60
presets, so any of them (0..127) loads and reads back onto the same
parameters:

```ruby
syn = amy.add_synth(channel: 1, voices: 6)    # plain initial voice
syn.patch = 1                     # or start from a Juno preset ("A12 Brass Swell")

syn.osc(1).wave   = :saw          # :sine :triangle :saw :saw_down :pulse :noise
syn.osc(2).wave   = :pulse
syn.osc(2).level  = 0.6
syn.osc(2).octave = -1
syn.osc(2).detune = 7             # cents
syn.osc(2).duty   = 0.3

syn.filter = :lowpass24           # :none :lowpass :bandpass :highpass :notch :phaser
syn.cutoff = 1200                 # Hz
syn.resonance  = 2.0
syn.filter_env = 2.5              # octaves the filter envelope sweeps
syn.key_track  = 0.5
syn.filter_envelope(attack: 5, decay: 400, sustain: 0.3, release: 300)
syn.amp_envelope(attack: 10, decay: 200, sustain: 0.7, release: 500)

syn.lfo.rate    = 5.0             # Hz
syn.lfo.vibrato = 0.02            # octaves
syn.lfo.filter  = 1.0             # octaves
syn.lfo.pwm     = 0.2

syn.glide = 100                   # ms
syn.echo(level: 0.3, delay: 375, feedback: 0.4)

syn.map_cc(74, :cutoff)           # also :resonance :pan :glide :level :duty
                                  # :lfo_rate :volume :reverb :chorus :echo
dev = MIDI::Device.new(syn.transport)
```

A Juno has one envelope for both the amplifier and the filter; on
`syn.patch =` it is copied to the filter envelope (same sound), and the two
can then be changed apart. `syn.init_voice` goes back to the initial voice.
`syn.refresh` reads every parameter back from AMY.

### Anything else

```ruby
AMY.command(synth: 1, osc: 0, filter_type: 1, filter_freq: 1500)  # by name
AMY.wire("i1K130iv6Z")                                            # raw wire message
AMY.reset                                                         # power-on state
AMY.patch_name(130)                                               # => "BRASS 3"
AMY.patch_name(1)                                                 # => "A12 Brass Swell"
AMY.render_load                                                   # smoothed, 1.0 = no headroom
puts AMY.perf(reset: true)                                        # render timing report
```

`AMY.perf` reports how long the audio task took to render each block since the
last reset (average / min / max against the block period, blocks over budget,
audible oscs, a load histogram), timed with the CPU cycle counter. Built with
`AMY_DEBUG` on the AMY sources, AMY's per-stage profile follows.

See AMY's [API reference](https://github.com/shorepine/amy/blob/main/docs/api.md)
for the parameters.

## With picoruby-midibase

Without picoruby-midi, the engine takes the events of picoruby-midibase
(mruby only): `AMY::Transport` gets `handle` / `handle_midi`, so a
`MIDIBASE::Router` can send to it like to `PSG::MIDIController`, and
`putevent(command, *values)`. The file is `mrblib_midibase/amy_midibase.rb`,
added by a build that has picoruby-midibase:

```ruby
conf.gem github: 'kirikak2/picoruby-amy' do |spec|
  spec.add_dependency 'picoruby-midibase'
  spec.rbfiles << "#{spec.dir}/mrblib_midibase/amy_midibase.rb"
end
```

```ruby
amy = AMY::Transport.instance
amy.add_fm(channel: 0, voices: 6, patch: 128)   # the engine plays its parts' channels
router = MIDIBASE::Router.new
router.connect(:uart, amy, only: MIDIBASE::CHANNEL_EVENTS)
Task.new { loop { router.emit(:uart, midi.getevent) } }
```

`handle_midi` returns false for a command MIDIBASE does not encode (another
generator's own, say), and `putevent` false for a message AMY does not take
or while the engine is not running.

SysEx with AMY's manufacturer ID carries an AMY wire message, as AMY's own
MIDI input takes it: `F0 00 03 45` + the message's text + `F7`
(`[0xF0, 0, 3, 0x45] + "v0n60l1Z".bytes + [0xF7]`). Other SysEx is ignored.

## Building

The engine lives in `lib/amy` (git submodule, pinned). On ESP-IDF build its
sources as a component (AMY ships none; Midori's is `components/amy`) and
compile `ports/esp32/amy_port.c` with the board's configuration:

| Define | Meaning | Default |
|--------|---------|---------|
| `AMY_GEM_ENABLED` | 0 builds stubs | 0 |
| `AMY_GEM_I2S_BCLK` / `_WS` / `_DOUT` / `_MCLK` | I2S pins (-1 = unused) | -1 |
| `AMY_GEM_I2S_PORT` | I2S controller, -1 = any | -1 |
| `AMY_GEM_I2S_PHILIPS` | 1 standard I2S, 0 MSB / left-justified | 1 |
| `AMY_GEM_MCLK_MULTIPLE` | MCLK / fs; must match the codec | 256 |
| `AMY_GEM_DMA_BLOCKS` | I2S DMA depth in 256-frame blocks | 4 |
| `AMY_GEM_TASK_CORE` / `_PRIORITY` / `_STACK` | the audio task | 0 / 3 / 16 KB |
| `AMY_GEM_OVERLOAD_THRESHOLD` | render load at which AMY resets itself | 0.7 |

The audio task renders and writes every block itself (AMY's own render
tasks are not used), so its core and priority are the only scheduling knobs.
It must run before anything that can hog its core for longer than the DMA
ring (about 23 ms at the defaults).

A codec or amplifier that needs powering up is the application's job:

```c
#include "amy_gem.h"
static void power(bool on, void *arg) { /* codec over I2C, amp enable pin */ }
AMY_GEM_set_power_callback(power, NULL);   // before AMY starts
```

The callback runs on the audio task once the I2S clocks run.

A board whose amplifier has no volume control of its own can scale the output
instead (0.0 .. 1.0, applied to every block on its way to I2S, settable from
any task and before AMY starts):

```c
AMY_GEM_set_output_gain(0.5f);
```

A board with a codec should set the volume on the codec instead.

`trigger` and the note scheduler reach AMY through the transport registry of
[picoruby-midi_transport](https://github.com/kirikak2/picoruby-midi_transport)
(`MIDI_transport_register`), which this gem joins when it starts; the gem
depends on it, not on picoruby-midi. An ESP-IDF component compiling the port
adds that gem's `include/` to its include path.

## License

MIT. AMY itself is MIT (see `lib/amy/LICENSE`).
