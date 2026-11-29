// The studio's logo, before the title screen. A tap anywhere skips it.
import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

const introBack = Color(0xff08123a); // the colour the video fades into at its edges

class Intro extends StatefulWidget {
  const Intro({super.key, required this.muted, required this.onDone});
  final bool muted;
  final VoidCallback onDone;

  @override
  State<Intro> createState() => _IntroState();
}

class _IntroState extends State<Intro> {
  final VideoPlayerController _v = VideoPlayerController.asset('assets/video/intro.mp4', videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
  Timer? _late;
  bool _leaving = false, _shown = false;

  @override
  void initState() {
    super.initState();
    _late = Timer(const Duration(seconds: 8), _end); // never stuck here
    _start();
  }

  Future<void> _start() async {
    try {
      await _v.initialize();
      if (!mounted) return;
      if (widget.muted) await _v.setVolume(0);
      _v.addListener(_watch);
      setState(() => _shown = true);
      await _v.play();
    } catch (e) {
      debugPrint('Intro: $e');
      _end();
    }
  }

  void _watch() {
    final v = _v.value;
    if (v.hasError || v.isCompleted) _end();
  }

  void _end() {
    if (_leaving || !mounted) return;
    setState(() => _leaving = true); // fades out
    if (_shown) _v.setVolume(0).ignore();
    Timer(const Duration(milliseconds: 350), () {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _late?.cancel();
    _v.removeListener(_watch);
    _v.dispose().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _end,
        child: ColoredBox(
          color: const Color(0xff000000),
          child: AnimatedOpacity(
            opacity: _leaving ? 0 : 1,
            duration: const Duration(milliseconds: 350),
            child: ColoredBox(
              color: introBack,
              child: Center(child: _shown ? AspectRatio(aspectRatio: 640 / 720, child: VideoPlayer(_v)) : const SizedBox.expand()),
            ),
          ),
        ),
      );
}
