import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Generates a mono 16-bit PCM WAV file.
Uint8List generateWav({
  required int sampleRate,
  required List<double> samples,
}) {
  final numSamples = samples.length;
  final byteRate = sampleRate * 2; // 16-bit mono = 2 bytes per sample
  final blockAlign = 2;
  final subChunk2Size = numSamples * 2;
  final chunkSize = 36 + subChunk2Size;

  final b = BytesBuilder();

  // RIFF header
  b.add('RIFF'.codeUnits);
  b.add(_int32(chunkSize));
  b.add('WAVE'.codeUnits);

  // 'fmt ' sub-chunk
  b.add('fmt '.codeUnits);
  b.add(_int32(16)); // SubChunk1Size for PCM
  b.add(_int16(1));  // AudioFormat 1 = PCM
  b.add(_int16(1));  // NumChannels 1 = Mono
  b.add(_int32(sampleRate));
  b.add(_int32(byteRate));
  b.add(_int16(blockAlign));
  b.add(_int16(16)); // BitsPerSample

  // 'data' sub-chunk
  b.add('data'.codeUnits);
  b.add(_int32(subChunk2Size));

  // Samples
  final sampleData = ByteData(subChunk2Size);
  for (int i = 0; i < numSamples; i++) {
    final s = samples[i].clamp(-1.0, 1.0);
    final intSample = (s * 32767.0).toInt().clamp(-32768, 32767);
    sampleData.setInt16(i * 2, intSample, Endian.little);
  }
  b.add(sampleData.buffer.asUint8List());

  return b.toBytes();
}

List<int> _int16(int val) {
  final bd = ByteData(2)..setInt16(0, val, Endian.little);
  return bd.buffer.asUint8List();
}

List<int> _int32(int val) {
  final bd = ByteData(4)..setInt32(0, val, Endian.little);
  return bd.buffer.asUint8List();
}

void main() {
  const sampleRate = 22050;

  // 1. Work & Study Chime: Elegant melodic double chime (D5: 587.3Hz, A5: 880Hz)
  // Total ~1.2s
  final workSamples = <double>[];
  final durationWork = 1.2;
  final totalWorkSamples = (sampleRate * durationWork).toInt();

  for (int i = 0; i < totalWorkSamples; i++) {
    final t = i / sampleRate;
    double sample = 0.0;

    // Chime 1: at t=0.0s, freq 587.3Hz (D5) decaying over 0.6s
    if (t < 0.8) {
      final env = exp(-t * 6.0);
      sample += 0.6 * sin(2 * pi * 587.33 * t) * env;
      sample += 0.2 * sin(2 * pi * 1174.66 * t) * env; // harmonic
    }

    // Chime 2: at t=0.25s, freq 880.0Hz (A5) decaying
    if (t >= 0.25) {
      final t2 = t - 0.25;
      final env2 = exp(-t2 * 5.0);
      sample += 0.7 * sin(2 * pi * 880.0 * t2) * env2;
      sample += 0.25 * sin(2 * pi * 1760.0 * t2) * env2; // harmonic
    }

    workSamples.add(sample * 0.8);
  }

  // 2. Medicine Alarm: Distinct recurring attention pulse (4 beeps, alternating 880Hz and 1046.5Hz / C6)
  // Total ~2.2s
  final medSamples = <double>[];
  final durationMed = 2.2;
  final totalMedSamples = (sampleRate * durationMed).toInt();

  for (int i = 0; i < totalMedSamples; i++) {
    final t = i / sampleRate;
    double sample = 0.0;

    // 4 pulses at 0.0, 0.45, 0.9, 1.35
    for (int p = 0; p < 4; p++) {
      final start = p * 0.45;
      if (t >= start && t < start + 0.32) {
        final tp = t - start;
        final freq = (p % 2 == 0) ? 880.0 : 1046.5;
        // smooth attack and release
        final attack = (tp / 0.02).clamp(0.0, 1.0);
        final decay = exp(-tp * 3.5);
        sample += 0.75 * attack * decay * (sin(2 * pi * freq * tp) + 0.3 * sin(2 * pi * freq * 2 * tp));
      }
    }

    medSamples.add(sample * 0.85);
  }

  final outDir = Directory('android/app/src/main/res/raw');
  if (!outDir.existsSync()) {
    outDir.createSync(recursive: true);
  }

  final workBytes = generateWav(sampleRate: sampleRate, samples: workSamples);
  File('android/app/src/main/res/raw/work_chime.wav').writeAsBytesSync(workBytes);
  print('Generated android/app/src/main/res/raw/work_chime.wav (${workBytes.length} bytes)');

  final medBytes = generateWav(sampleRate: sampleRate, samples: medSamples);
  File('android/app/src/main/res/raw/medicine_alarm.wav').writeAsBytesSync(medBytes);
  print('Generated android/app/src/main/res/raw/medicine_alarm.wav (${medBytes.length} bytes)');
}
