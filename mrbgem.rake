MRuby::Gem::Specification.new('picoruby-amy') do |spec|
  spec.license = 'MIT'
  spec.author  = 'Toshio Maki'
  spec.summary = 'AMY synthesizer (FM / analog / PCM) as a MIDI transport for PicoRuby'
  spec.require_name = 'amy'
  spec.add_dependency 'picoruby-machine'
  # The transport registry the port registers the engine in (midi_transport.h)
  # and the packet helper of the MIDIBASE adapter (midi_packet.h). Not
  # picoruby-midi: the engine is a transport with or without it.
  spec.add_dependency 'picoruby-midi_transport', github: 'kirikak2/picoruby-midi_transport'
end
