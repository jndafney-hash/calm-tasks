import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Scrolling anywhere in the app nudges fluid-ish widgets (the water glass,
/// the routine orb, and any later ones): they read [ScrollSlosh.of] and
/// drive a [Slosh] spring with it. Nothing ticks unless something moves.
class ScrollSlosh extends StatefulWidget {
  const ScrollSlosh({super.key, required this.child});
  final Widget child;

  /// Total vertical scroll so far (only the change matters), or null
  /// outside a [ScrollSlosh].
  static ValueListenable<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SloshScope>()?.scrolled;

  @override
  State<ScrollSlosh> createState() => _ScrollSloshState();
}

class _ScrollSloshState extends State<ScrollSlosh> {
  final _scrolled = ValueNotifier<double>(0);

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          final d = n.scrollDelta;
          if (d != null && n.metrics.axis == Axis.vertical && d != 0) {
            _scrolled.value += d;
          }
          return false;
        },
        child: _SloshScope(scrolled: _scrolled, child: widget.child),
      );
}

class _SloshScope extends InheritedWidget {
  const _SloshScope({required this.scrolled, required super.child});
  final ValueListenable<double> scrolled;

  @override
  bool updateShouldNotify(_SloshScope old) => old.scrolled != scrolled;
}

/// A damped spring for one widget: [tilt] (-1..1) leans the surface,
/// [phase] keeps the wave moving while it sloshes. Feed it with [listen];
/// it calls [onTick] each frame while moving, then stops its ticker.
class Slosh {
  Slosh(TickerProvider vsync, this.onTick) {
    _ticker = vsync.createTicker(_tick);
  }

  final VoidCallback onTick;
  late final Ticker _ticker;
  ValueListenable<double>? _source;
  double _last = 0;
  Duration _prev = Duration.zero;

  double tilt = 0;
  double _vel = 0;
  double phase = 0;

  /// How lively: 0 calm, ~1 a good shake.
  double get energy => (tilt.abs() + _vel.abs() * 0.08).clamp(0.0, 1.0);

  void listen(ValueListenable<double>? source) {
    if (source == _source) return;
    _source?.removeListener(_moved);
    _source = source?..addListener(_moved);
    _last = source?.value ?? 0;
  }

  void _moved() {
    final v = _source!.value;
    kick(v - _last);
    _last = v;
  }

  /// A push from scrolling [pixels] (down is positive).
  void kick(double pixels) {
    // The water lags behind the glass: scrolling down tips it back.
    _vel = (_vel - pixels.clamp(-60.0, 60.0) * 0.09).clamp(-9.0, 9.0);
    if (!_ticker.isActive) {
      _prev = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _prev).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _prev = elapsed;
    // Spring back to level, losing a little each swing.
    const k = 55.0, damping = 4.5;
    _vel += (-k * tilt - damping * _vel) * dt;
    tilt = (tilt + _vel * dt).clamp(-1.0, 1.0);
    phase += dt * (3 + 9 * energy);
    if (tilt.abs() < 0.003 && _vel.abs() < 0.02) {
      tilt = 0;
      _vel = 0;
      _ticker.stop();
    }
    onTick();
  }

  void dispose() {
    _source?.removeListener(_moved);
    _ticker.dispose();
  }
}

/// Wave height helper for painters: a lean across [width] plus extra ripple.
double sloshOffset(double x, double width, double tilt, double lean) =>
    tilt * lean * ((x / width) * 2 - 1) +
    math.sin(x / width * math.pi * 3) * tilt.abs() * lean * 0.25;
