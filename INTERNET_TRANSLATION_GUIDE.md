# Paggamit sa Trained Speech Model ug Internet Translation

## Overview
Ang imong translation app karon naa nay suporta para sa:
1. **Offline STT**: Cebuano speech recognition gamit ang imong trained model (`cebuano_speech_model.tflite`)
2. **Online Translation**: Internet-based Cebuano ↔ Sama translation

## 1. Speech-to-Text (STT) Setup

### Imong Trained Model
Ang imong na-train na model naa na sa:
```
assets/models/cebuano_speech_model.tflite
assets/models/labels.txt
```

### Paggamit sa Model:
Ang model automatically na-load sa `CebuanoSpeechRecognizer` service:
- Offline recognition para sa Cebuano words
- Nag-gamit ug 16kHz audio sampling
- Nag-return ug confidence score

## 2. Internet Translation Setup

### Backend API Requirements
Kinahanglan nimo ug translation API server nga nag-support sa:

**Endpoint:** `POST /api/translate`
**Request Format:**
```json
{
  "text": "kamusta",
  "from": "cebuano",
  "to": "sama"
}
```

**Response Format:**
```json
{
  "success": true,
  "translations": ["Hello", "Kumusta"],
  "translation": "Hello"
}
```

### API URL Configuration

**Sa Code:**
```dart
import 'package:translation_app_ui/services/translation_api_service.dart';

// Android Emulator
TranslationApiService.setApiUrl('http://10.0.2.2:5000/api');

// Real Device (same WiFi)
TranslationApiService.setApiUrl('http://192.168.1.10:5000/api');

// Cloud Server
TranslationApiService.setApiUrl('https://your-server.com/api');
```

## 3. Sample Python API Server

Maghimo ka ug simple Python Flask server:

```python
from flask import Flask, request, jsonify
import your_translation_model  # Your trained translation model

app = Flask(__name__)

@app.route('/api/health', methods=['GET'])
def health():
    return jsonify({'status': 'online', 'version': '1.0'})

@app.route('/api/translate', methods=['POST'])
def translate():
    try:
        data = request.json
        text = data['text']
        from_lang = data['from']
        to_lang = data['to']
        
        # Call your translation model
        if from_lang == 'cebuano' and to_lang == 'sama':
            result = your_translation_model.translate_cebuano_to_sama(text)
        elif from_lang == 'sama' and to_lang == 'cebuano':
            result = your_translation_model.translate_sama_to_cebuano(text)
        else:
            return jsonify({'success': False, 'error': 'Unsupported language pair'})
        
        return jsonify({
            'success': True,
            'translation': result,
            'translations': [result]  # Can return multiple results
        })
    except Exception as e:
        return jsonify({'success': False, 'error': str(e)})

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)
```

### Pag-run sa Server:
```bash
pip install flask
python api_server.py
```

## 4. Sample Node.js API Server

O pwede ka mogamit ug Node.js:

```javascript
const express = require('express');
const app = express();

app.use(express.json());

app.get('/api/health', (req, res) => {
  res.json({ status: 'online', version: '1.0' });
});

app.post('/api/translate', async (req, res) => {
  try {
    const { text, from, to } = req.body;
    
    // Call your translation model/API
    let translation;
    if (from === 'cebuano' && to === 'sama') {
      translation = await yourTranslationFunction(text, from, to);
    } else if (from === 'sama' && to === 'cebuano') {
      translation = await yourTranslationFunction(text, from, to);
    } else {
      return res.json({ success: false, error: 'Unsupported language pair' });
    }
    
    res.json({
      success: true,
      translation: translation,
      translations: [translation]
    });
  } catch (error) {
    res.json({ success: false, error: error.message });
  }
});

app.listen(5000, '0.0.0.0', () => {
  console.log('Translation API server running on port 5000');
});
```

## 5. How It Works

### Translation Flow:
1. **User types/speaks Cebuano word**
2. **System checks internet connection**
3. **If online**: Calls translation API
4. **If offline or API fails**: Uses local database
5. **Returns translation**

### Code Example:
Ang imong `word_repository.dart` karon automatic na:

```dart
// Cebuano → Sama
Future<List<String>> getCebuanoToSinama(String cebuanoWord) async {
  // Try API first (internet)
  try {
    final apiResults = await TranslationApiService.translateCebuanoToSama(cebuanoWord);
    if (apiResults.isNotEmpty) return apiResults;
  } catch (e) {
    print('API failed, using offline database');
  }
  
  // Fallback to local database
  return await _getFromDatabase(cebuanoWord);
}
```

## 6. Testing

### Check API Connection:
```dart
final isOnline = await TranslationApiService.isOnline();
if (isOnline) {
  print('✅ Translation API is ready');
} else {
  print('❌ Translation API offline');
}
```

### Check Internet:
```dart
final hasInternet = await ConnectivityService().hasInternetConnection();
if (hasInternet) {
  print('✅ Internet available');
}
```

## 7. Configuration sa Real Device

Para ma-access ang API server gikan sa imong phone:

1. **Find your computer's IP address:**
   - Windows: `ipconfig` (look for IPv4 Address)
   - Mac/Linux: `ifconfig` or `ip addr`

2. **Example:** 192.168.1.10

3. **Update sa app:**
   ```dart
   TranslationApiService.setApiUrl('http://192.168.1.10:5000/api');
   ```

4. **Ensure same WiFi network**

## 8. Cloud Deployment (Optional)

Para permanent solution, i-deploy ang API sa cloud:

- **Heroku**: Free tier available
- **Railway**: Easy deployment
- **AWS/Google Cloud**: Scalable
- **DigitalOcean**: VPS hosting

Example with Heroku:
```bash
# Create Procfile
echo "web: python api_server.py" > Procfile

# Deploy
heroku create your-app-name
git push heroku main
```

Then update sa app:
```dart
TranslationApiService.setApiUrl('https://your-app-name.herokuapp.com/api');
```

## Summary

✅ **Offline STT**: Working na imong trained Cebuano model
✅ **Online Translation**: API-based Cebuano ↔ Sama translation
✅ **Automatic Fallback**: Mogamit ug offline database if API fails
✅ **Flexible Configuration**: Easy update sa API URL

Para sa questions, consult ang code sa:
- `lib/services/translation_api_service.dart` - API client
- `lib/services/connectivity_service.dart` - Internet checker
- `lib/data/word_repository.dart` - Translation logic
