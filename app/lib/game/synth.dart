// Makes every sound in the game from numbers (there are no sound files): the recipes are the ones in public/audio.js.
import 'dart:math' as math;
import 'dart:typed_data';

const int _rate = 44100, _loopRate = 22050;

/// A filter like the browser's BiquadFilter.
class _Biquad {
  _Biquad(this.type, this.q, this.rate);
  final String type;
  final double q;
  final int rate;
  double _b0 = 0, _b1 = 0, _b2 = 0, _a1 = 0, _a2 = 0, _x1 = 0, _x2 = 0, _y1 = 0, _y2 = 0;

  void tune(double f) {
    final w = 2 * math.pi * math.min(f, rate * .45) / rate, c = math.cos(w), s = math.sin(w);
    final al = type == 'bandpass' ? s / (2 * q) : s / 2 * math.pow(10, -q / 20); // low and high pass take Q in decibels
    final a0 = 1 + al;
    switch (type) {
      case 'lowpass':
        _b0 = _b2 = (1 - c) / 2 / a0;
        _b1 = (1 - c) / a0;
      case 'highpass':
        _b0 = _b2 = (1 + c) / 2 / a0;
        _b1 = -(1 + c) / a0;
      default:
        _b0 = al / a0;
        _b1 = 0;
        _b2 = -al / a0;
    }
    _a1 = -2 * c / a0;
    _a2 = (1 - al) / a0;
  }

  double step(double x) {
    final y = _b0 * x + _b1 * _x1 + _b2 * _x2 - _a1 * _y1 - _a2 * _y2;
    _x2 = _x1;
    _x1 = x;
    _y2 = _y1;
    _y1 = y;
    return y;
  }
}

double _wave(String type, double ph) {
  final u = ph - ph.floorToDouble();
  return switch (type) {
    'triangle' => 1 - 4 * (((u + .25) % 1) - .5).abs(),
    'square' => u < .5 ? 1 : -1,
    'sawtooth' => 2 * u - 1,
    _ => math.sin(2 * math.pi * u),
  };
}

/// One sound being put together out of tones and bursts of noise.
class _Mix {
  _Mix(int seed) : _r = math.Random(seed);
  final math.Random _r;
  Float64List _d = Float64List(0);

  void _room(int n) {
    if (_d.length >= n) return;
    _d = Float64List(n)..setAll(0, _d);
  }

  double rnd(double a, double b) => a + _r.nextDouble() * (b - a);

  static double _env(double t, double attack, double dur, double peak) {
    const lo = .0001;
    peak = math.max(.0002, peak);
    return t < attack ? lo * math.pow(peak / lo, t / attack) : peak * math.pow(lo / peak, math.min(1, (t - attack) / math.max(.001, dur - attack)));
  }

  void noise({double f = 1000, double? f2, double q = 1, double dur = .1, double gain = .3, double attack = .005, double when = 0, String type = 'bandpass'}) {
    final n = (dur * _rate).round(), at = (when * _rate).round(), flt = _Biquad(type, q, _rate);
    _room(at + n);
    for (var i = 0; i < n; i++) {
      final t = i / _rate;
      if (i & 31 == 0) flt.tune(f2 == null ? f : f * math.pow(f2 / f, t / dur));
      _d[at + i] += flt.step(_r.nextDouble() * 2 - 1) * _env(t, attack, dur, gain);
    }
  }

  void tone({required double f, double? f2, double dur = .2, String type = 'sine', double gain = .2, double attack = .01, double when = 0, double? lp}) {
    final n = (dur * _rate).round(), at = (when * _rate).round(), flt = lp == null ? null : (_Biquad('lowpass', 1, _rate)..tune(lp));
    _room(at + n);
    var ph = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / _rate;
      ph += (f2 == null ? f : f * math.pow(f2 / f, t / dur)) / _rate;
      final v = _wave(type, ph);
      _d[at + i] += (flt == null ? v : flt.step(v)) * _env(t, attack, dur, gain);
    }
  }
}

/// A 16-bit mono WAV file. Loud peaks are rounded off instead of clipped.
Uint8List _wav(Float64List d, int rate) {
  final b = ByteData(44 + d.length * 2);
  void s(int at, String x) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, x.codeUnitAt(i));
    }
  }

  s(0, 'RIFF');
  b.setUint32(4, 36 + d.length * 2, Endian.little);
  s(8, 'WAVE');
  s(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  s(36, 'data');
  b.setUint32(40, d.length * 2, Endian.little);
  for (var i = 0; i < d.length; i++) {
    var v = d[i];
    if (v.abs() > .7) v = v.sign * (.7 + .3 * (1 - math.exp(-(v.abs() - .7) / .3)));
    b.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
  }
  return b.buffer.asUint8List();
}

final Map<String, void Function(_Mix)> _recipes = {
  'chop': (m) => m..noise(f: 900, q: .8, dur: .09, gain: .5)..tone(f: 170, f2: 90, dur: .12, type: 'triangle', gain: .45),
  'mine': (m) => m..noise(type: 'highpass', f: 2500, dur: .06, gain: .35)..tone(f: 1100, f2: 900, dur: .16, gain: .22)..tone(f: 1650, dur: .1, gain: .12, when: .02),
  'pick': (m) => m..noise(f: 2800, f2: 1800, q: 1.2, dur: .2, gain: .22, attack: .03)..tone(f: 500, f2: 700, dur: .08, gain: .1),
  'feed': (m) => m..noise(f: 300, f2: 1800, q: .7, dur: .55, gain: .35, attack: .08)..noise(type: 'highpass', f: 2500, dur: .3, gain: .12, when: .1)..tone(f: 110, f2: 70, dur: .4, gain: .25, type: 'triangle'),
  'levelup': (m) {
    for (final (i, f) in const [440.0, 554.0, 659.0, 880.0].indexed) {
      m.tone(f: f, dur: .35, type: 'triangle', gain: .22, when: i * .09);
    }
    m.noise(f: 3000, q: .6, dur: .5, gain: .08, when: .25);
  },
  'hit': (m) => m..noise(f: 700, q: .7, dur: .1, gain: .4)..tone(f: 220, f2: 70, dur: .14, type: 'square', gain: .2, lp: 900),
  'alienDie': (m) => m..tone(f: 380, f2: 55, dur: .4, type: 'sawtooth', gain: .3, lp: 1200)..noise(f: 1200, f2: 200, q: .8, dur: .35, gain: .25),
  'growl': (m) => m..tone(f: 78, f2: 56, dur: .7, type: 'sawtooth', gain: .28, lp: 380, attack: .12)..tone(f: 180, f2: 90, dur: .42, type: 'square', gain: .05, lp: 600),
  'hurt': (m) => m..tone(f: 260, f2: 90, dur: .28, type: 'sawtooth', gain: .32, lp: 1000)..noise(type: 'lowpass', f: 700, dur: .2, gain: .35),
  'down': (m) {
    for (final (i, f) in const [330.0, 247.0, 185.0, 123.0].indexed) {
      m.tone(f: f, dur: .35, type: 'triangle', gain: .25, when: i * .16);
    }
  },
  'horn': (m) {
    for (final w in const [0.0, .02]) {
      m
        ..tone(f: 196, f2: 185, dur: 2.2, type: 'sawtooth', gain: .16, lp: 700, attack: .35, when: w)
        ..tone(f: 294, f2: 277, dur: 2.2, type: 'sawtooth', gain: .1, lp: 800, attack: .4, when: w);
    }
  },
  'night': (m) => m..tone(f: 48, f2: 38, dur: 3.2, gain: .4, attack: .9)..noise(type: 'lowpass', f: 220, dur: 3, gain: .3, attack: 1)..tone(f: 233, dur: 2.5, type: 'triangle', gain: .06, attack: 1, when: .4),
  'dawn': (m) {
    for (var i = 0; i < 5; i++) {
      final b = m.rnd(2200, 3400);
      m.tone(f: b, f2: b * 1.3, dur: .09, gain: .09, when: i * .13 + m.rnd(0, .05));
    }
    for (final (i, f) in const [523.0, 659.0, 784.0].indexed) {
      m.tone(f: f, dur: 1.4, gain: .12, attack: .3, when: .2 + i * .05);
    }
  },
  'fireOut': (m) => m..noise(f: 2500, f2: 300, q: .6, dur: 1.2, gain: .35, attack: .02)..tone(f: 90, f2: 40, dur: 1, gain: .25, type: 'triangle'),
  'step': (m) => m.noise(type: 'lowpass', f: 470, dur: .07, gain: .16),
  'coin': (m) => m..tone(f: 1318, dur: .08, type: 'square', gain: .09)..tone(f: 1976, dur: .28, type: 'square', gain: .09, when: .07),
  'treefall': (m) => m..noise(type: 'lowpass', f: 500, f2: 120, q: .7, dur: .75, gain: .55, attack: .02)..tone(f: 70, f2: 38, dur: .6, gain: .6)..noise(f: 2600, q: .6, dur: .35, gain: .22, when: .02),
  'rockbreak': (m) => m..noise(type: 'highpass', f: 1800, dur: .22, gain: .45)..noise(f: 700, f2: 200, q: .8, dur: .4, gain: .4)..tone(f: 120, f2: 50, dur: .3, type: 'triangle', gain: .4),
  'pickup': (m) => m..tone(f: 700, f2: 1100, dur: .09, type: 'triangle', gain: .12)..tone(f: 1400, dur: .1, gain: .08, when: .05),
  'roar': (m) => m
    ..tone(f: 70, f2: 38, dur: 1.4, type: 'sawtooth', gain: .5, lp: 500, attack: .15)
    ..tone(f: 150, f2: 80, dur: 1.1, type: 'square', gain: .16, lp: 700, attack: .1)
    ..noise(type: 'lowpass', f: 900, f2: 200, q: .7, dur: 1.3, gain: .4, attack: .1),
  'slam': (m) => m..tone(f: 95, f2: 35, dur: .45, gain: .7)..noise(type: 'lowpass', f: 700, dur: .4, gain: .5)..noise(f: 2500, q: .6, dur: .15, gain: .25),
  'whoosh': (m) => m.noise(f: 500, f2: 2400, q: .8, dur: .17, gain: .14, attack: .04),
  'build': (m) {
    for (final w in const [0.0, .13, .27]) {
      m
        ..noise(f: 1500, dur: .07, gain: .45, when: w)
        ..tone(f: 210, f2: 120, dur: .09, type: 'triangle', gain: .4, when: w);
    }
  },
  'chest': (m) => m..tone(f: 180, f2: 300, dur: .18, type: 'triangle', gain: .22)..noise(f: 900, dur: .12, gain: .2, when: .05),
  'cook': (m) {
    for (var i = 0; i < 4; i++) {
      m.noise(f: 500 + i * 220, f2: 900 + i * 260, q: 1.4, dur: .14, gain: .22, when: i * .08);
    }
    m
      ..tone(f: 523, dur: .25, type: 'triangle', gain: .12, when: .3)
      ..tone(f: 784, dur: .3, type: 'triangle', gain: .12, when: .38);
  },
  'smelterStart': (m) => m..tone(f: 90, f2: 60, dur: .25, type: 'triangle', gain: .5)..noise(f: 300, f2: 1400, q: .8, dur: .5, gain: .3, attack: .1)..noise(type: 'highpass', f: 3000, dur: .2, gain: .12, when: .15),
  'smeltDone': (m) => m..tone(f: 880, dur: .35, type: 'square', gain: .12)..tone(f: 1318, dur: .45, type: 'triangle', gain: .14, when: .02)..noise(type: 'highpass', f: 4000, dur: .25, gain: .25)..tone(f: 160, f2: 90, dur: .2, type: 'triangle', gain: .3),
  'shot': (m) => m..noise(type: 'highpass', f: 1600, dur: .09, gain: .5, attack: .001)..noise(f: 500, f2: 150, q: .7, dur: .18, gain: .5, attack: .001)..tone(f: 190, f2: 55, dur: .14, type: 'triangle', gain: .4),
  'rifle': (m) => m..noise(type: 'highpass', f: 1100, dur: .14, gain: .55, attack: .001)..noise(type: 'lowpass', f: 900, f2: 120, q: .7, dur: .5, gain: .6, attack: .001)..tone(f: 130, f2: 38, dur: .3, gain: .6),
  'flame': (m) => m..noise(f: 500, f2: 1500, q: .5, dur: .6, gain: .3, attack: .06)..noise(type: 'lowpass', f: 400, dur: .6, gain: .25, attack: .05),
  'reloadStart': (m) => m..noise(f: 2400, q: 2, dur: .05, gain: .22)..tone(f: 320, f2: 170, dur: .07, type: 'square', gain: .07),
  'reloadEnd': (m) => m..tone(f: 520, f2: 260, dur: .06, type: 'square', gain: .09)..noise(f: 1800, q: 1.5, dur: .06, gain: .26, when: .08)..tone(f: 900, f2: 560, dur: .05, type: 'square', gain: .07, when: .08),
  'boom': (m) => m..noise(type: 'lowpass', f: 1200, f2: 90, q: .6, dur: 1.1, gain: .7, attack: .005)..tone(f: 80, f2: 28, dur: .8, gain: .7)..noise(type: 'highpass', f: 2000, dur: .2, gain: .2),
  'splash': (m) {
    m
      ..noise(type: 'lowpass', f: 2800, f2: 450, q: .6, dur: .6, gain: .5, attack: .01)
      ..noise(type: 'highpass', f: 3200, dur: .22, gain: .18, when: .02)
      ..tone(f: 150, f2: 55, dur: .32, gain: .4);
    for (var i = 0; i < 4; i++) {
      m.tone(f: m.rnd(480, 850), f2: m.rnd(900, 1500), dur: .06, gain: .06, when: .28 + i * .08 + m.rnd(0, .03));
    }
  },
  'clang': (m) => m..noise(type: 'highpass', f: 2600, dur: .12, gain: .3)..tone(f: 1250, f2: 800, dur: .16, type: 'square', gain: .09)..tone(f: 1900, f2: 1500, dur: .1, type: 'triangle', gain: .08),
  'rustle': (m) => m..noise(f: 1300, f2: 2100, q: .45, dur: .28, gain: .14, attack: .07)..noise(type: 'lowpass', f: 2400, q: .3, dur: .16, gain: .07, attack: .05, when: .08),
  'pop': (m) => m.noise(type: 'highpass', f: 3000, q: .6, dur: .04, gain: .2),
};

/// Filtered noise that repeats without a click; [swing] moves the filter once per loop.
Float64List _noiseLoop(String type, double f, double q, double swing, double sec, int seed) {
  final n = (sec * _loopRate).round(), x = _loopRate ~/ 2, r = math.Random(seed), flt = _Biquad(type, q, _loopRate), d = Float64List(n + x);
  for (var i = 0; i < n + x; i++) {
    if (i & 63 == 0) flt.tune(f + swing * math.sin(2 * math.pi * i / n));
    d[i] = flt.step(r.nextDouble() * 2 - 1);
  }
  for (var i = 0; i < x; i++) {
    final u = i / x; // the end fades into the start
    d[i] = d[i] * math.sqrt(u) + d[n + i] * math.sqrt(1 - u);
  }
  return Float64List.sublistView(d, 0, n);
}

Float64List _crickets() {
  final n = 5 * _loopRate, d = Float64List(n);
  for (var i = 0; i < n; i++) {
    final t = 2 * math.pi * i / _loopRate;
    d[i] = math.sin(t * 4300) * (.5 * math.sin(t * 13) + .5 * math.sin(t * .6));
  }
  return d;
}

/// A slow chord. Every pitch is rounded so that a whole number of waves fits in the loop.
Float64List _pad(List<double> notes, double lp) {
  const sec = 20;
  final n = sec * _loopRate, d = Float64List(n), flt = _Biquad('lowpass', 1, _loopRate)..tune(lp);
  double fit(double f) => (f * sec).round() / sec;
  final lo = [for (final f in notes) fit(f * math.pow(2, -4 / 1200))], hi = [for (final f in notes) fit(f * math.pow(2, 4 / 1200))];
  for (var i = -4000; i < n; i++) {
    final t = i / _loopRate;
    var v = 0.0;
    for (var k = 0; k < notes.length; k++) {
      v += (_wave('triangle', t * lo[k]) + _wave('triangle', t * hi[k])) * (.35 + .12 * math.sin(2 * math.pi * t * fit(.05 + k * .02)));
    }
    v = flt.step(v / 4);
    if (i >= 0) d[i] = v;
  }
  return d;
}

/// Runs away from the screen's thread (takes a moment): every sound's name and WAV data. Names starting with "loop_" repeat.
Map<String, Uint8List> renderSounds([Object? _]) {
  final out = <String, Uint8List>{};
  for (final (i, e) in _recipes.entries.indexed) {
    final m = _Mix(i + 1);
    e.value(m);
    out[e.key] = _wav(m._d, _rate);
  }
  out['loop_waves'] = _wav(_noiseLoop('lowpass', 520, .5, 220, 9, 1), _loopRate);
  out['loop_wind'] = _wav(_noiseLoop('bandpass', 420, 1.2, 160, 14, 2), _loopRate);
  out['loop_crickets'] = _wav(_crickets(), _loopRate);
  out['loop_day'] = _wav(_pad(const [130.8, 164.8, 196, 261.6], 900), _loopRate);
  out['loop_night'] = _wav(_pad(const [110, 130.8, 164.8, 82.4], 500), _loopRate);
  return out;
}
