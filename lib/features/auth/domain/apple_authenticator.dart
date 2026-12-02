/// Obtains a **Firebase ID token** from Sign in with Apple.
///
/// Deliberately the same shape as [GoogleAuthenticator] rather than a shared
/// base class: both hand `POST /auth/firebase` a Firebase ID token, but their
/// failure modes and their user-facing copy have nothing in common, so the
/// login screen handles them separately.
///
/// The token this returns is spent once, in exchange for the backend's own
/// access token. It must never be sent anywhere else.
abstract class AppleAuthenticator {
  /// Runs the Apple authorization sheet and returns a fresh Firebase ID token.
  ///
  /// Returns `null` when the traveller dismisses the sheet — a cancel is not a
  /// failure and should leave the screen exactly as it was.
  ///
  /// Throws [AppleSignInUnavailable] when the flow cannot run at all.
  Future<String?> signIn();

  /// Drops the Firebase session Apple created. Safe to call when nobody is
  /// signed in.
  Future<void> signOut();
}

/// Sign in with Apple cannot run on this build — the SDKs are absent, the
/// device is too old, or the Firebase project has no Apple provider.
class AppleSignInUnavailable implements Exception {
  const AppleSignInUnavailable(this.message);

  /// Shown to the traveller as-is, so keep it plain.
  final String message;

  @override
  String toString() => 'AppleSignInUnavailable: $message';
}

/// Stands in when Firebase could not start, so the button explains itself
/// instead of failing in a way that looks like a bug.
class UnconfiguredAppleAuthenticator implements AppleAuthenticator {
  const UnconfiguredAppleAuthenticator();

  @override
  Future<String?> signIn() async {
    throw const AppleSignInUnavailable(
      'ยังเชื่อมต่อ Apple ไม่ได้ รอตั้งค่า Firebase ให้เสร็จก่อน',
    );
  }

  @override
  Future<void> signOut() async {}
}
