"""Convert best_model.keras to TFLite and generate labels.txt"""
import os, json
os.environ["TF_ENABLE_ONEDNN_OPTS"] = "0"
import tensorflow as tf

# Load model
model = tf.keras.models.load_model("best_model.keras")

# Convert to TFLite
converter = tf.lite.TFLiteConverter.from_keras_model(model)
converter.optimizations = [tf.lite.Optimize.DEFAULT]
tflite_model = converter.convert()

# Save TFLite model
output_path = "assets/models/cebuano_speech_model.tflite"
with open(output_path, "wb") as f:
    f.write(tflite_model)
size_mb = len(tflite_model) / 1024 / 1024
print(f"TFLite model saved: {output_path} ({size_mb:.2f} MB)")

# Generate labels.txt from label_map.json
with open(r"C:\Users\deric\stt-training\project\outputs\label_map.json", "r", encoding="utf-8") as f:
    label_map = json.load(f)

sorted_labels = sorted(label_map.items(), key=lambda x: int(x[0]))
labels = [word for idx, word in sorted_labels]
print(f"Total labels: {len(labels)}")

with open("assets/models/labels.txt", "w", encoding="utf-8") as f:
    f.write("\n".join(labels))
print("Labels saved to assets/models/labels.txt")

# Verify TFLite model
interpreter = tf.lite.Interpreter(model_path=output_path)
interpreter.allocate_tensors()
inp = interpreter.get_input_details()
out = interpreter.get_output_details()
print(f"TFLite input shape: {inp[0]['shape']}, dtype: {inp[0]['dtype']}")
print(f"TFLite output shape: {out[0]['shape']}, dtype: {out[0]['dtype']}")
