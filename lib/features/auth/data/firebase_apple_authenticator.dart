import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../domain/apple_authenticator.dart';

/// The real Apple path: Apple issues an identity token, Firebase turns it into
/// a Firebase user, and *that* user's ID token is what `POST /auth/firebase`
/// wants. Apple's own token is never sent to our backend.
class FirebaseAppleAuthenticator implements AppleAuthenticator {
  FirebaseAppleAuthenticator({
    FirebaseAuth? auth,
    String? servicesId,
    Uri? redirectUri,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _servicesId = servicesId ?? _defaultServicesId,
        _redirectUri = redirectUri ?? Uri.parse(_defaultRedirectUri);

  final FirebaseAuth _auth;
  final String _servicesId;
  final Uri _redirectUri;

  /// iOS talks to Apple natively, but Android and web have to bounce through
  /// Apple's web flow, which is keyed on the **Services ID** rather than the
  /// bundle id and must come back to Firebase's auth handler. Omitting these
  /// makes `getAppleIDCredential` throw on Android before it ever shows a
  /// sheet. Override at build time if the Firebase project changes.
  static const _defaultServicesId = String.fromEnvironment(
    'APPLE_SERVICES_ID',
    defaultValue: 'com.fullteam.punguide.signin',
  );
  static const _defaultRedirectUri = String.fromEnvironment(
    'APPLE_REDIRECT_URI',
    defaultValue: 'https://punguide-d2923.firebaseapp.com/__/auth/handler',
  );

  @override
  Future<String?> signIn() async {
    // Firebase checks that the token's `nonce` claim is the SHA-256 of the
    // raw nonce it is handed. Send the digest to Apple, the raw value to
    // Firebase — swapping them is the single most common way this flow fails.
    final rawNonce = _randomNonce();

    final AuthorizationCredentialAppleID appleCredential;
    try {
      appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: _sha256(rawNonce),
        webAuthenticationOptions: WebAuthenticationOptions(
          clientId: _servicesId,
          redirectUri: _redirectUri,
        ),
      );
    } on SignInWithAppleAuthorizationException catch (failure) {
      // Dismissing the sheet is a cancel, not an error.
      if (failure.code == AuthorizationErrorCode.canceled) return null;
      throw AppleSignInUnavailable(_describe(failure));
    } on SignInWithAppleNotSupportedException catch (failure) {
      throw AppleSignInUnavailable(
        'อุปกรณ์นี้ไม่รองรับ Sign in with Apple (${failure.message})',
      );
    }

    final identityToken = appleCredential.identityToken;
    if (identityToken == null || identityToken.isEmpty) {
      throw const AppleSignInUnavailable(
          'Apple ไม่ได้ส่ง identity token กลับมา');
    }

    final UserCredential credential;
    try {
      credential = await _auth.signInWithCredential(
        OAuthProvider('apple.com').credential(
          idToken: identityToken,
          rawNonce: rawNonce,
        ),
      );
    } on FirebaseAuthException catch (failure) {
      throw AppleSignInUnavailable(
        failure.message ?? 'Firebase ปฏิเสธบัญชี Apple นี้',
      );
    }

    final user = credential.user;
    if (user == null) {
      throw const AppleSignInUnavailable('Firebase ไม่ได้สร้างผู้ใช้');
    }

    await _adoptAppleName(user, appleCredential);

    final firebaseIdToken = await user.getIdToken();
    if (firebaseIdToken == null || firebaseIdToken.isEmpty) {
      throw const AppleSignInUnavailable('Firebase ไม่ได้ออก ID token');
    }
    return firebaseIdToken;
  }

  /// Apple returns the traveller's name **only on the very first
  /// authorization** — every later sign-in has `givenName` and `familyName`
  /// null, and there is no way to ask again short of the traveller removing
  /// the app from their Apple ID settings. So the one time it arrives, write
  /// it onto the Firebase user, because the backend builds the profile from
  /// the `name` claim in the ID token and would otherwise store nobody.
  Future<void> _adoptAppleName(
    User user,
    AuthorizationCredentialAppleID appleCredential,
  ) async {
    if (user.displayName?.isNotEmpty == true) return;

    final name = [appleCredential.givenName, appleCredential.familyName]
        .whereType<String>()
        .where((part) => part.isNotEmpty)
        .join(' ');
    if (name.isEmpty) return;

    try {
      await user.updateDisplayName(name);
      // The token minted a moment ago still has no `name` claim; force a
      // refresh so the backend sees the name on the very first exchange.
      await user.reload();
    } on FirebaseAuthException {
      // A nameless profile is worth far less than a failed sign-in.
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on Object {
      // The app's own session is already gone by this point.
    }
  }

  static String _randomNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => charset[random.nextInt(charset.length)],
    ).join();
  }

  static String _sha256(String input) =>
      sha256.convert(utf8.encode(input)).toString();

  static String _describe(SignInWithAppleAuthorizationException failure) {
    switch (failure.code) {
      case AuthorizationErrorCode.notHandled:
      case AuthorizationErrorCode.notInteractive:
        return 'เปิดหน้าต่าง Apple ไม่ได้ กรุณาลองใหม่';
      case AuthorizationErrorCode.invalidResponse:
        return 'Apple ส่งข้อมูลกลับมาไม่ครบ กรุณาลองใหม่';
      case AuthorizationErrorCode.failed:
        return 'เข้าสู่ระบบด้วย Apple ไม่สำเร็จ '
            '(ตรวจการตั้งค่า Sign in with Apple ของแอป)';
      default:
        return failure.message.isEmpty
            ? 'เข้าสู่ระบบด้วย Apple ไม่สำเร็จ'
            : failure.message;
    }
  }
}
