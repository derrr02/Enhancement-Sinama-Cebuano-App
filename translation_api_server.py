"""
Translation + STT API Server for Cebuano <-> Sama app integration.

Run this server on your computer, then configure the Flutter app host.

Requirements:
    pip install flask flask-cors requests

Usage (PowerShell):
    $env:HF_TOKEN="hf_xxx"
    python translation_api_server.py

Server URLs:
    Local: http://localhost:5000
    Emulator: http://10.0.2.2:5000
    Real device: http://YOUR_COMPUTER_IP:5000
"""

from flask import Flask, request, jsonify
from flask_cors import CORS
import os
import re
import logging
import requests

app = Flask(__name__)
CORS(app)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

HF_MODEL_URL = os.getenv(
    'HF_MODEL_URL',
    'https://api-inference.huggingface.co/models/der02/sinama-translator'
)
HF_TOKEN = os.getenv('HF_TOKEN') or os.getenv('HUGGINGFACE_TOKEN')
HF_TIMEOUT_SECONDS = int(os.getenv('HF_TIMEOUT_SECONDS', '60'))

# Sample translation dictionary (can be replaced with model/database later)
CEBUANO_TO_SAMA = {
    'kamusta': ['kumusta', 'hello'],
    'maayo': ['mabiya', 'good'],
    'salamat': ['sukul', 'thanks'],
    'oo': ["ho'o", 'yes'],
    'dili': ['bukun', 'no'],
    'pila': ['pila', 'how much'],
    'asa': ['ngin', 'where'],
    'ako': ['aku', 'I/me'],
}

SAMA_TO_CEBUANO = {v_item: k for k, v in CEBUANO_TO_SAMA.items() for v_item in v}


def _normalize_recognized_word(value: str) -> str:
    """Normalize model output into dictionary-friendly tokens."""
    normalized = value.strip().lower()
    normalized = re.sub(r"\s+", " ", normalized)
    normalized = re.sub(r"[^a-z\-\'\s]", "", normalized)
    return normalized.strip()


def _extract_prediction(payload):
    """
    Supports common Hugging Face response formats:
    - [{"label": "ako", "score": 0.95}, ...]
    - {"text": "ako"}
    - [{"text": "ako"}]
    """
    if isinstance(payload, dict):
        text_value = payload.get('text') or payload.get('generated_text')
        if isinstance(text_value, str) and text_value.strip():
            word = _normalize_recognized_word(text_value)
            return word, 100.0, [{'word': word, 'score': 1.0}]
        return '', 0.0, []

    if isinstance(payload, list) and payload:
        if all(isinstance(item, dict) and 'label' in item for item in payload):
            ranked = sorted(
                payload,
                key=lambda item: float(item.get('score') or 0.0),
                reverse=True,
            )
            alternatives = []
            for item in ranked[:5]:
                raw_label = str(item.get('label', ''))
                clean_label = _normalize_recognized_word(raw_label)
                score = float(item.get('score') or 0.0)
                if clean_label:
                    alternatives.append({'word': clean_label, 'score': score})

            if alternatives:
                best = alternatives[0]
                return best['word'], best['score'] * 100.0, alternatives
            return '', 0.0, []

        first = payload[0]
        if isinstance(first, dict):
            text_value = first.get('text') or first.get('generated_text')
            if isinstance(text_value, str) and text_value.strip():
                word = _normalize_recognized_word(text_value)
                return word, 100.0, [{'word': word, 'score': 1.0}]

    return '', 0.0, []


def _query_hugging_face(audio_bytes: bytes):
    if not HF_TOKEN:
        raise ValueError(
            'Missing Hugging Face token. Set HF_TOKEN or HUGGINGFACE_TOKEN.'
        )

    headers = {
        'Authorization': f'Bearer {HF_TOKEN}',
        'Content-Type': 'audio/wav',
    }

    response = requests.post(
        HF_MODEL_URL,
        headers=headers,
        data=audio_bytes,
        timeout=HF_TIMEOUT_SECONDS,
    )

    if response.status_code == 503:
        raise RuntimeError('Hugging Face model is loading. Please retry shortly.')

    response.raise_for_status()
    return response.json()


@app.route('/', methods=['GET'])
def home():
    return jsonify({
        'name': 'Translation API Server',
        'version': '1.1',
        'endpoints': {
            'info': '/ (GET)',
            'translate_health': '/api/health (GET)',
            'translate': '/api/translate (POST)',
            'stt_health': '/health (GET)',
            'recognize': '/recognize (POST)',
        },
        'supported_languages': ['cebuano', 'sama'],
        'speech_to_text': {
            'provider': 'huggingface',
            'model_url': HF_MODEL_URL,
            'token_configured': bool(HF_TOKEN),
        },
    })


@app.route('/api/health', methods=['GET'])
def health():
    return jsonify({
        'status': 'online',
        'message': 'Translation API is running',
    })


@app.route('/health', methods=['GET'])
def stt_health():
    """Compatibility health endpoint used by CebuanoCNNService."""
    return jsonify({
        'status': 'online',
        'message': 'STT endpoint is running',
        'provider': 'huggingface',
        'model_url': HF_MODEL_URL,
        'token_configured': bool(HF_TOKEN),
    })


@app.route('/recognize', methods=['POST'])
def recognize_audio():
    """Recognize Cebuano speech from uploaded WAV audio."""
    try:
        if 'audio' not in request.files:
            return jsonify({
                'success': False,
                'error': 'No audio file uploaded. Use form-data field name "audio".',
            }), 400

        audio_file = request.files['audio']
        audio_bytes = audio_file.read()
        if not audio_bytes:
            return jsonify({'success': False, 'error': 'Audio file is empty'}), 400

        logger.info('STT request received from client')

        hf_payload = _query_hugging_face(audio_bytes)
        word, confidence, alternatives = _extract_prediction(hf_payload)

        if not word:
            logger.warning('No usable prediction from Hugging Face: %s', hf_payload)
            return jsonify({
                'success': False,
                'error': 'No recognizable Cebuano word from model output',
                'raw_output': hf_payload,
            }), 422

        logger.info('STT recognized: %s (%.1f%%)', word, confidence)
        return jsonify({
            'success': True,
            'cebuano': word,
            'confidence': confidence,
            'alternatives': alternatives,
            'provider': 'huggingface',
            'model_url': HF_MODEL_URL,
        })

    except ValueError as e:
        logger.error('STT configuration error: %s', str(e))
        return jsonify({'success': False, 'error': str(e)}), 500
    except RuntimeError as e:
        logger.error('STT runtime error: %s', str(e))
        return jsonify({'success': False, 'error': str(e)}), 503
    except requests.HTTPError as e:
        details = e.response.text if e.response is not None else ''
        logger.error('Hugging Face HTTP error: %s %s', str(e), details)
        return jsonify({
            'success': False,
            'error': f'Hugging Face request failed: {str(e)}',
            'details': details,
        }), 502
    except requests.RequestException as e:
        logger.error('Hugging Face network error: %s', str(e))
        return jsonify({
            'success': False,
            'error': f'Network error while calling Hugging Face: {str(e)}',
        }), 502
    except Exception as e:
        logger.error('STT recognition error: %s', str(e))
        return jsonify({'success': False, 'error': str(e)}), 500


@app.route('/api/translate', methods=['POST'])
def translate():
    """Translate text between Cebuano and Sama."""
    try:
        data = request.json

        if not data:
            return jsonify({
                'success': False,
                'error': 'No JSON data provided',
            }), 400

        text = data.get('text', '').strip().lower()
        from_lang = data.get('from', '').lower()
        to_lang = data.get('to', '').lower()

        logger.info("Translation request: '%s' (%s -> %s)", text, from_lang, to_lang)

        if not text:
            return jsonify({'success': False, 'error': 'Text cannot be empty'}), 400

        if from_lang not in ['cebuano', 'sama']:
            return jsonify({
                'success': False,
                'error': f'Unsupported source language: {from_lang}',
            }), 400

        if to_lang not in ['cebuano', 'sama']:
            return jsonify({
                'success': False,
                'error': f'Unsupported target language: {to_lang}',
            }), 400

        translations = []

        if from_lang == 'cebuano' and to_lang == 'sama':
            if text in CEBUANO_TO_SAMA:
                translations = CEBUANO_TO_SAMA[text]
            else:
                logger.warning('Translation not found for: %s', text)
                return jsonify({
                    'success': False,
                    'error': f'Translation not found for: {text}',
                    'suggestion': 'Add this word to the translation dictionary',
                }), 404

        elif from_lang == 'sama' and to_lang == 'cebuano':
            if text in SAMA_TO_CEBUANO:
                translations = [SAMA_TO_CEBUANO[text]]
            else:
                logger.warning('Translation not found for: %s', text)
                return jsonify({
                    'success': False,
                    'error': f'Translation not found for: {text}',
                    'suggestion': 'Add this word to the translation dictionary',
                }), 404

        else:
            return jsonify({'success': False, 'error': 'Invalid language pair'}), 400

        logger.info('Translation found: %s', translations)
        return jsonify({
            'success': True,
            'translation': translations[0] if translations else '',
            'translations': translations,
            'source_text': text,
            'source_lang': from_lang,
            'target_lang': to_lang,
        })

    except Exception as e:
        logger.error('Translation error: %s', str(e))
        return jsonify({'success': False, 'error': str(e)}), 500


@app.route('/api/add_translation', methods=['POST'])
def add_translation():
    """Add a new translation pair (development/testing)."""
    try:
        data = request.json
        cebuano = data.get('cebuano', '').strip().lower()
        sama = data.get('sama', [])

        if not cebuano or not sama:
            return jsonify({
                'success': False,
                'error': 'Both cebuano and sama fields are required',
            }), 400

        if not isinstance(sama, list):
            sama = [sama]

        CEBUANO_TO_SAMA[cebuano] = sama
        for s in sama:
            SAMA_TO_CEBUANO[s.lower()] = cebuano

        logger.info('Added translation: %s -> %s', cebuano, sama)

        return jsonify({
            'success': True,
            'message': f'Translation added: {cebuano} -> {sama}',
        })

    except Exception as e:
        logger.error('Error adding translation: %s', str(e))
        return jsonify({'success': False, 'error': str(e)}), 500


@app.route('/api/translations', methods=['GET'])
def list_translations():
    return jsonify({
        'success': True,
        'count': len(CEBUANO_TO_SAMA),
        'translations': CEBUANO_TO_SAMA,
    })


if __name__ == '__main__':
    print('=' * 60)
    print('Translation + STT API Server Starting...')
    print('=' * 60)
    print('\nServer will run on:')
    print('  - Local:   http://localhost:5000')
    print('  - Network: http://0.0.0.0:5000')
    print('\nFor Flutter App Configuration:')
    print('  - Android Emulator: http://10.0.2.2:5000')
    print('  - Real Device:      http://YOUR_COMPUTER_IP:5000')
    print('\nAPI Endpoints:')
    print('  - GET  /              - API info')
    print('  - GET  /health        - STT health (used by app)')
    print('  - POST /recognize     - Cebuano STT (Hugging Face)')
    print('  - GET  /api/health    - Translation health')
    print('  - POST /api/translate - Translate text')
    print('\nEnvironment Variables:')
    print('  - HF_TOKEN (required for /recognize)')
    print(f'  - HF_MODEL_URL (optional, default: {HF_MODEL_URL})')
    print('\nPress Ctrl+C to stop the server')
    print('=' * 60)

    app.run(host='0.0.0.0', port=5000, debug=True)
