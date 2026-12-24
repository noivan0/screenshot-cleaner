# Sievly — ML Kit 번들 모델은 자체 consumer rules를 제공한다.
-keep class com.google.mlkit.** { *; }
# 원스토어 IAP SDK — AIDL/리플렉션 경계 보호
-keep class com.gaa.sdk.base.** { *; }
-keep class com.gaa.sdk.auth.** { *; }
-keep class com.gaa.sdk.iap.** { *; }
-keep class com.onestore.extern.licensing.** { *; }
