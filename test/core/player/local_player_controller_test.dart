import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/player/local_player_controller.dart';

class _FixedRandom implements Random {
  const _FixedRandom(this.value);
  final int value;

  @override
  int nextInt(int max) => value;

  @override
  double nextDouble() => value / 1000;

  @override
  bool nextBool() => value.isEven;
}

void main() {
  test('jitteredBackoff stays within ±20% of the base and keeps the floor', () {
    expect(jitteredBackoff(500, random: const _FixedRandom(0)), 400);
    expect(jitteredBackoff(500, random: const _FixedRandom(200)), 600);
    expect(jitteredBackoff(1000, random: const _FixedRandom(0)), 800);
    expect(jitteredBackoff(1000, random: const _FixedRandom(400)), 1200);
    expect(jitteredBackoff(30000, random: const _FixedRandom(0)), 24000);
    expect(jitteredBackoff(30000, random: const _FixedRandom(12000)), 36000);
  });
}
