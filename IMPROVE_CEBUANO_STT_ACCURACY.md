# 🎯 Pag-improve sa Cebuano STT Accuracy

## 🔍 Current Problems:

1. **Low confidence threshold** (0.3 or 30%) - dali ra mo-accept even weak predictions
2. **Simple audio preprocessing** - wala'y noise reduction
3. **Recording quality** - dapat sakto ang format ug sample rate
4. **Model might need retraining** with better data

---

## ✅ SOLUTION 1: Adjust Confidence Threshold

Ang imong current threshold kay **30%** ra. Taasan nato:

### File: `lib/services/cebuano_speech_recognizer.dart`

Change line 118 from:
```dart
'success': maxConfidence > 0.3, // Threshold for acceptance
```

To:
```dart
'success': maxConfidence > 0.6, // Higher threshold = more accurate
```

**Effect**: Only accepts predictions with 60%+ confidence = less false positives

---

## ✅ SOLUTION 2: Improve Audio Recording Quality

### File: `lib/services/speech_service.dart`

Make sure recording matches training parameters EXACTLY:

```dart
await _recorder.start(
  const RecordConfig(
    encoder: AudioEncoder.wav,
    numChannels: 1,        // MONO (single channel)
    sampleRate: 16000,     // 16kHz - MUST match training
    bitRate: 128000,
  ),
  path: audioPath,
);
```

---

## ✅ SOLUTION 3: Add Audio Enhancement

Add noise reduction before recognition:

```dart
// In extractMelSpectrogram(), after loading samples:

// Remove silence at start/end
samples = _trimSilence(samples, threshold: 0.01);

// Normalize volume
double maxAmplitude = samples.map((s) => s.abs()).reduce(max);
if (maxAmplitude > 0) {
  samples = samples.map((s) => s / maxAmplitude).toList();
}

// Apply pre-emphasis filter (boosts high frequencies)
samples = _preEmphasis(samples, coefficient: 0.97);
```

---

## ✅ SOLUTION 4: Show Top 3 Predictions (for debugging)

Let user see if correct word is in top 3:

```dart
// After recognition, in speech_service.dart:

final result = await _cebuanoRecognizer.recognizeFromFile(audioPath);
print('🎤 Recognized: ${result['word']} (${(result['confidence'] * 100).toStringAsFixed(1)}%)');
print('📊 Top 3:');
for (var pred in result['topPredictions']) {
  print('   ${pred['word']}: ${(pred['confidence'] * 100).toStringAsFixed(1)}%');
}
```

---

## ✅ SOLUTION 5: Retrain Model with Better Data

If accuracy is still low, the model itself might need improvement:

### Improve Training Data:
1. **Record in SAME environment** as testing (same mic, same noise level)
2. **Multiple recordings per word** (5-10 samples each)
3. **Different speakers** if possible
4. **Consistent volume** across all recordings
5. **Clear pronunciation** without background noise

### Better Model Architecture:
```python
# Use deeper CNN with more filters
model = Sequential([
    Conv2D(32, (3, 3), activation='relu', input_shape=(128, 128, 1)),
    MaxPooling2D((2, 2)),
    Conv2D(64, (3, 3), activation='relu'),
    MaxPooling2D((2, 2)),
    Conv2D(128, (3, 3), activation='relu'),  # Add this layer
    MaxPooling2D((2, 2)),
    Flatten(),
    Dropout(0.5),
    Dense(256, activation='relu'),  # Increase size
    Dropout(0.3),
    Dense(num_words, activation='softmax')
])
```

---

## ✅ SOLUTION 6: Test Environment

Make sure testing matches training:

| Parameter | Training | Testing | Status |
|-----------|----------|---------|--------|
| Sample Rate | 16000 Hz | 16000 Hz | ✅ Must match |
| Channels | Mono (1) | Mono (1) | ✅ Must match |
| Format | WAV | WAV | ✅ Must match |
| Duration | 1-3 sec | 1-3 sec | ✅ Must match |
| Noise Level | Low | Low | ⚠️ Check this |
| Microphone | ? | Phone mic | ⚠️ Use same mic |

---

## 🧪 Quick Test:

1. Record the EXACT SAME word that's in your training
2. Check if confidence is high (>60%)
3. If confidence is low even for training words = **model problem**
4. If confidence is high for training but low for new recordings = **recording quality problem**

---

## 📊 What to Check First:

Run this and tell me the results:

```dart
// Test with a word you know is in the training
final result = await recognizeFromFile('path_to_test_audio.wav');
print('Word: ${result['word']}');
print('Confidence: ${(result['confidence'] * 100).toStringAsFixed(1)}%');
print('Top 3:');
for (var p in result['topPredictions']) {
  print('  ${p['word']}: ${(p['confidence'] * 100).toStringAsFixed(1)}%');
}
```

**Tell me**:
- What word did you speak?
- What word did it recognize?
- What was the confidence percentage?
- Were any of the top 3 correct?

This will help me diagnose the exact problem!
