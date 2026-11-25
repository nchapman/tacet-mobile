/// Formatting helpers mirroring `web/src/api/format.ts`.
String formatDuration(num seconds) {
  if (seconds.isNaN || seconds.isInfinite || seconds < 0) return '0:00';
  final total = seconds.floor();
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final secs = total % 60;
  final paddedSecs = secs.toString().padLeft(2, '0');
  if (hours > 0) {
    final paddedMins = minutes.toString().padLeft(2, '0');
    return '$hours:$paddedMins:$paddedSecs';
  }
  return '$minutes:$paddedSecs';
}

String formatCount(int count) {
  final str = count.toString();
  final buf = StringBuffer();
  for (var i = 0; i < str.length; i++) {
    final remaining = str.length - i;
    if (i > 0 && remaining % 3 == 0) buf.write(',');
    buf.write(str[i]);
  }
  return buf.toString();
}

String? formatAudioQualityBadge({
  String? format,
  int? bitDepth,
  int? sampleRate,
}) {
  final parts = <String>[];
  if (format != null && format.isNotEmpty) {
    parts.add(format.toUpperCase());
  }
  if (bitDepth != null &&
      bitDepth > 0 &&
      sampleRate != null &&
      sampleRate > 0) {
    final khz = sampleRate / 1000.0;
    final khzStr = khz == khz.roundToDouble()
        ? khz.toInt().toString()
        : khz.toStringAsFixed(1);
    parts.add('$bitDepth-bit / $khzStr kHz');
  }
  if (parts.isEmpty) return null;
  return parts.join(' · ');
}
