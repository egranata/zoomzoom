# M6.3 independent audio review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 35s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m63.gd" -- --menu
```

I set invalid initial levels, isolated each of the three slider groups at 100 with the others at zero and launched each car. I tested negative speed on gravel, skid, an abrupt stop, acceleration through a gear change, near and distant traffic and removing all traffic. I expected independent modulation, no pavement bleed while on gravel, and quiet traffic after removal. The three engines had distinct waveform buffers. I forced playback on Godot's Dummy driver to verify three pause/resume cycles per drive. The production path skips playback on this driver. My first pause check failed because it tested inactive streams. The fixture now starts those streams and lets the backend drain before exiting.

I reported a missed impact at a sudden stop from 30 m/s to zero. The first fix produced the sound on a simulated recovery too. The fixture now requires the stop to trigger impact audio and recovery to remain quiet.

The final rerun passed with no exit warning. I checked stream state and mixer values. Physical playback quality, balance, and audible transitions need human listening.
