# Step 7: ML Kit text recognition. Only the Latin model is included; the
# plugin also references the Chinese/Devanagari/Japanese/Korean models,
# which a release (R8) build would otherwise report as missing classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
