-keeppackagenames **
-keep class skip.** { *; }
-keep class tools.skip.** { *; }
-keep class kotlin.jvm.functions.** {*;}
# Skip >= 1.9.2x bridges async Swift methods as Kotlin `callback_*` functions returning
# kotlinx.coroutines.Job, and the native side looks them up over JNI by that exact name. Without
# this, R8 renames Job (to e.g. `f1`), the lookup fails, and the app traps at launch in
# UNUserNotificationCenter.requestAuthorization. Line taken from Skip 1.9.26's app template.
-keep interface kotlinx.coroutines.Job { void cancel(java.util.concurrent.CancellationException); }
-keep class com.sun.jna.** { *; }
-dontwarn java.awt.**
-keep class * implements com.sun.jna.** { *; }
-keep class * implements skip.bridge.** { *; }
-keep class **._ModuleBundleAccessor_* { *; }
-keep class ecash.wallet.mobile.** { *; }
# The Skip bridge resolves its transpiled Kotlin peer classes BY NAME via JNI (FindClass), so R8
# must not rename/remove them. `ecash.wallet.mobile.**` (the Fuse app module) was kept; the separate
# Lite `WalletService` package (`wallet.service.**`) was NOT — its omission crashed Create-wallet in
# release with `ClassNotFoundException: wallet.service.NetworkRegistry` (NetworkRegistry_Bridge.swift).
-keep class wallet.service.** { *; }
# BDK + secp256k1 are JNI/UniFFI native bindings loaded reflectively — keep them intact in release.
-keep class org.bitcoindevkit.** { *; }
-keep class fr.acinq.secp256k1.** { *; }
# ML Kit barcode scanner (SkipQRCode's Send-flow QR scanner — com.google.mlkit:barcode-scanning).
# BarcodeScanning.getClient() discovers its scanner component REFLECTIVELY via ML Kit's component
# framework (MlKitComponentDiscoveryService + Firebase ComponentRegistrar). Without keep rules R8
# strips/renames those registrars in release, so getClient() finds nothing → NullPointerException in
# MLKitScanActivity$BarcodeAnalyzer.<init> and the scanner never opens (works in debug, R8 is off).
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.android.gms.vision.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.firebase.components.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**
