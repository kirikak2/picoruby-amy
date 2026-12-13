# AMY as a picoruby-midibase sound generator: a sink that MIDIBASE::Router
# sends events to (handle / handle_midi), like PSG::MIDIController.
#
# Not in mrblib/: a build without picoruby-midibase (MIDoRI, which uses
# picoruby-midi) has no MIDIBASE. A build that has it adds this file in its
# build config (mruby only, as picoruby-midibase is):
#
#   conf.gem core: 'picoruby-amy' do |spec|
#     spec.add_dependency 'picoruby-midibase'
#     spec.rbfiles << "#{spec.dir}/mrblib_midibase/amy_midibase.rb"
#   end
#
# The engine plays what reaches a part's channel: add the parts first.
#
#   amy = AMY::Transport.instance
#   amy.add_fm(channel: 0, voices: 6, patch: 128)
#   router = MIDIBASE::Router.new
#   router.connect(:uart, amy, only: MIDIBASE::CHANNEL_EVENTS)
#   Task.new { loop { router.emit(:uart, midi.getevent) } }
module AMY
  class Transport
    def handle(event, **_context)
      handle_midi(event, nil, 0, nil)
    end

    # One event, as MIDIBASE::Parser returns them ([:note_on, ch, note, vel]).
    # @return [Boolean] whether the engine took it (false for a command
    #   MIDIBASE does not encode, such as another generator's own)
    def handle_midi(event, _source, _priority, _timestamp_us)
      command = event[0]
      raise ArgumentError, "MIDI event must start with a command Symbol" unless command.is_a?(Symbol)
      return false unless ::MIDIBASE::WIRE_EVENTS.include?(command)
      values = event[1..-1] || []
      putevent(command, *values) != false
    end

    # The same as MIDIBASE transports' putevent: one message to the engine.
    # @return [Integer, false] bytes sent, or false (the engine is not running)
    def putevent(command, *values)
      encoded = ::MIDIBASE.encode(command, *values)
      size = encoded.size
      bytes = "\0" * size
      i = 0
      while i < size
        bytes.setbyte(i, encoded[i])
        i += 1
      end
      AMY._write_message(bytes) < 0 ? false : size
    end
  end
end
