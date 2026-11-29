// Plays the sounds made in synth.dart: quieter with distance, left or right of you, and never the same one too often.
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'synth.dart';

class Sound {
  final Map<String, AudioSource> _src = {};
  final Map<String, SoundHandle> _loops = {};
  final Map<String, int> _last = {}, _vol = {};
  final math.Random _r = math.Random();
  final Stopwatch _clock = Stopwatch()..start();
  SoundHandle? _fire;
  int _fireVol = -1;
  bool _ready = false, _awake = true, _campfire = false, muted = false;

  // shortest time between two of the same sound, in ms
  static const _gap = {'alienDie': 120, 'hit': 45, 'chop': 40, 'mine': 40, 'pick': 50, 'growl': 250, 'step': 90, 'whoosh': 40, 'rockbreak': 60};

  Future<void> load() async {
    try {
      final wav = await compute(renderSounds, null), s = SoLoud.instance;
      await s.init(bufferSize: 1024);
      s.setGlobalVolume(muted ? 0 : .8);
      for (final e in wav.entries) {
        _src[e.key] = await s.loadMem('${e.key}.wav', e.value);
      }
      for (final e in _src.entries) {
        if (!e.key.startsWith('loop_')) continue;
        final h = _loops[e.key] = s.play(e.value, volume: 0, looping: true);
        s.setProtectVoice(h, true);
      }
      _ready = true;
      try {
        final f = _fire = s.play(await s.loadAsset('assets/sound/fire.ogg'), volume: 0, looping: true, paused: true);
        s.setProtectVoice(f, true);
        campfire(_campfire);
      } catch (e) {
        debugPrint('Fire sound: $e');
      }
      if (!_awake) _pause(true);
    } catch (e) {
      debugPrint('No sound: $e'); // the game plays on without it
    }
  }

  void play(String name, [double dx = 0, double dy = 0]) {
    if (!_ready || !_awake || muted) return;
    final now = _clock.elapsedMilliseconds, src = _src[name];
    if (src == null || now - (_last[name] ?? -9999) < (_gap[name] ?? 25)) return;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d > 2600) return;
    _last[name] = now;
    try {
      final s = SoLoud.instance, h = s.play(src, volume: 1 / (1 + d / 220), pan: (dx / 450).clamp(-.8, .8));
      s.setRelativePlaySpeed(h, .94 + _r.nextDouble() * .12); // so the same chop does not repeat exactly
    } catch (e) {
      debugPrint('Sound $name: $e');
    }
  }

  /// Background: [night], [shore] (how much sea is on screen) and [fire] (how close it is), each 0..1.
  void ambience(double night, double shore, double fire) {
    if (!_ready || !_awake || _campfire) return;
    void set(String k, double v) {
      final q = (v * 2000).round();
      if (_vol[k] == q) return;
      _vol[k] = q;
      try {
        SoLoud.instance.fadeVolume(_loops[k]!, v, const Duration(milliseconds: 400));
      } catch (e) {
        debugPrint('Sound $k: $e');
      }
    }

    final q = (fire * fire * .7 * 200).round();
    if (_fire case final f? when q != _fireVol) {
      _fireVol = q;
      SoLoud.instance.fadeVolume(f, q / 200, const Duration(milliseconds: 500));
    }
    set('loop_waves', .003 + .15 * shore);
    set('loop_wind', .01 + .07 * night);
    set('loop_crickets', .012 * night * (1 - fire));
    set('loop_day', .16 * (1 - night)); // (the chords are stored at a quarter of their strength)
    set('loop_night', .2 * night);
  }

  /// The title screen: just its crackling fire. (In the game the same fire is heard near a burning one.)
  void campfire(bool on) {
    _campfire = on;
    final f = _fire;
    if (f == null) return;
    _fireVol = -1;
    try {
      final s = SoLoud.instance;
      s.setPause(f, !_awake);
      s.fadeVolume(f, on ? .8 : 0, Duration(milliseconds: on ? 900 : 500));
      if (!on) return;
      for (final h in _loops.values) {
        s.fadeVolume(h, 0, const Duration(milliseconds: 500)); // only the fire: no waves, wind or crickets left over from the game
      }
      _vol.clear();
    } catch (e) {
      debugPrint('Fire sound: $e');
    }
  }

  void setMuted(bool m) {
    muted = m;
    if (_ready) SoLoud.instance.setGlobalVolume(m ? 0 : .8);
  }

  /// The app went to the background or came back.
  void awake(bool on) {
    if (_awake == on) return;
    _awake = on;
    if (_ready) _pause(!on);
  }

  void _pause(bool p) {
    try {
      for (final h in _loops.values) {
        SoLoud.instance.setPause(h, p);
      }
      if (_fire case final f?) SoLoud.instance.setPause(f, p);
    } catch (e) {
      debugPrint('Sound: $e');
    }
  }
}
