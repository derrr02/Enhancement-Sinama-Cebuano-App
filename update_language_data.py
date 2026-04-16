#!/usr/bin/env python3
"""
Script to update language data files from Excel source.
Generates Dart files for Sinama, Cebuano, Tagalog, and English.
"""
import pandas as pd
import os

EXCEL_PATH = r'c:\Users\deric\Downloads\Checked-_TEXT-DATAS-SINAMA-CEBUANO-FILIPINO-ENGLISH.xlsx'
OUTPUT_DIR = r'lib\data'

def sanitize_dart_string(s):
    """Escape special characters for Dart string literals."""
    if pd.isna(s):
        return ""
    s = str(s).strip()
    # Escape backslashes first
    s = s.replace('\\', '\\\\')
    # Escape quotes
    s = s.replace('"', '\\"')
    # Escape dollar signs (for string interpolation)
    s = s.replace('$', '\\$')
    return s

def generate_sinama_data(df):
    """Generate sinama_data.dart file."""
    lines = [
        "class SinamaSeedEntry {",
        "  final int falsiID;",
        "  final String word;",
        "  final String vLocation;",
        "  final List<int> translation;",
        "",
        "  const SinamaSeedEntry({",
        "    required this.falsiID,",
        "    required this.word,",
        "    required this.vLocation,",
        "    required this.translation,",
        "  });",
        "}",
        "",
        "typedef Sinama = SinamaSeedEntry;",
        "",
        "const List<Sinama> sinamaSeedEntries = [",
    ]
    
    for idx, row in df.iterrows():
        sinama_word = sanitize_dart_string(row['SINAMA'])
        if not sinama_word:
            continue
            
        falsi_id = idx + 1
        audio_path = f"assets/samaRecords/{sinama_word}.wav"
        
        lines.append(f"  Sinama(")
        lines.append(f"    falsiID: {falsi_id},")
        lines.append(f'    word: "{sinama_word}",')
        lines.append(f'    vLocation: "{audio_path}",')
        lines.append(f"    translation: <int>[{falsi_id}],")
        lines.append(f"  ),")
    
    lines.append("];")
    
    return '\n'.join(lines)

def generate_language_map(df, column_name, var_name):
    """Generate cebuano/tagalog/english data map."""
    lines = [
        f"const Map<int, String> {var_name} = {{",
    ]
    
    for idx, row in df.iterrows():
        word = sanitize_dart_string(row[column_name])
        if not word:
            continue
        
        word_id = idx + 1
        lines.append(f'  {word_id}: "{word}",')
    
    lines.append("};")
    
    return '\n'.join(lines)

def generate_translation_mappings(df):
    """Generate translation_mappings.dart for Tagalog and English mappings."""
    lines = [
        "// Translation mappings from Excel file",
        "// Format: sinama_id -> { tagalog_ids: [...], english_ids: [...] }",
        "// Direct ID mapping: Tagalog and English IDs match Sinama IDs (1-913)",
        "",
        "const Map<int, Map<String, List<int>>> sinamaTranslationMappings = {",
    ]
    
    for idx, row in df.iterrows():
        sinama_word = sanitize_dart_string(row['SINAMA'])
        if not sinama_word:
            continue
        
        word_id = idx + 1
        lines.append(f"  {word_id}: {{")
        lines.append(f"    'tagalog': [{word_id}],")
        lines.append(f"    'english': [{word_id}],")
        lines.append(f"  }},")
    
    lines.append("};")
    
    return '\n'.join(lines)

def main():
    print("Reading Excel file...")
    df = pd.read_excel(EXCEL_PATH, usecols=['SINAMA', 'CEBUANO', 'TAGALOG', 'ENGLISH'])
    df = df.dropna(subset=['SINAMA'])
    
    print(f"Found {len(df)} rows of data")
    
    # Generate Sinama data
    print("Generating sinama_data.dart...")
    sinama_content = generate_sinama_data(df)
    sinama_path = os.path.join(OUTPUT_DIR, 'sinama_data.dart')
    with open(sinama_path, 'w', encoding='utf-8') as f:
        f.write(sinama_content)
    print(f"  ✓ Written {len(sinama_content)} bytes")
    
    # Generate Cebuano data
    print("Generating cebuano_data.dart...")
    cebuano_content = generate_language_map(df, 'CEBUANO', 'cebuanoSeedMap')
    cebuano_path = os.path.join(OUTPUT_DIR, 'cebuano_data.dart')
    with open(cebuano_path, 'w', encoding='utf-8') as f:
        f.write(cebuano_content)
    print(f"  ✓ Written {len(cebuano_content)} bytes")
    
    # Generate Tagalog data
    print("Generating tagalog_data.dart...")
    tagalog_content = generate_language_map(df, 'TAGALOG', 'tagalogSeedMap')
    tagalog_path = os.path.join(OUTPUT_DIR, 'tagalog_data.dart')
    with open(tagalog_path, 'w', encoding='utf-8') as f:
        f.write(tagalog_content)
    print(f"  ✓ Written {len(tagalog_content)} bytes")
    
    # Generate English data
    print("Generating english_data.dart...")
    english_content = generate_language_map(df, 'ENGLISH', 'englishSeedMap')
    english_path = os.path.join(OUTPUT_DIR, 'english_data.dart')
    with open(english_path, 'w', encoding='utf-8') as f:
        f.write(english_content)
    print(f"  ✓ Written {len(english_content)} bytes")
    
    # Generate translation mappings
    print("Generating translation_mappings.dart...")
    mappings_content = generate_translation_mappings(df)
    mappings_path = os.path.join(OUTPUT_DIR, 'translation_mappings.dart')
    with open(mappings_path, 'w', encoding='utf-8') as f:
        f.write(mappings_content)
    print(f"  ✓ Written {len(mappings_content)} bytes")
    
    print("\n✅ All language data files updated successfully!")
    print(f"   Total entries: {len(df)}")
    print(f"   Files updated: 5")
    
    # Show sample
    print("\nSample data (first 3 rows):")
    print(df.head(3).to_string())

if __name__ == '__main__':
    main()
