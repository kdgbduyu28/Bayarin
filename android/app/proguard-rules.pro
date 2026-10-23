# The ML Kit plugin references every script's text recognizer, but Bayarin only bundles
# Latin (bills are in English/Filipino). Without these, R8 fails the release build on the
# missing Chinese, Devanagari, Japanese and Korean classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
