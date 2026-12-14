import '../../network/api_client.dart';
import '../models/auth_user.dart';
import '../models/json.dart';
import '../models/user_location.dart';
import '../models/user_preferences.dart';
import 'upload_form.dart';

/// Sign-up, sign-in, and the session probe.
///
/// The client owns token storage and refreshing; this service only performs
/// the calls and hands the token over after a successful exchange.
class AuthApi {
  const AuthApi(this._client);

  final PlunoApiClient _client;

  /// Creates an account. Returns the new user but **no token** — follow with
  /// [login].
  ///
  /// [username] is 3–30 characters of letters, digits, `.` or `_`.
  /// [password] is 8–72 characters (bcrypt truncates past 72 bytes).
  /// Throws with `isConflict` when the username is taken.
  Future<AuthUser> register({
    required String username,
    required String password,
  }) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/auth/register',
      body: <String, dynamic>{'username': username, 'password': password},
    );
    return AuthUser.fromJson(Json.asMap(body));
  }

  /// Signs in with a username and password. Rate limited to 5 per minute.
  ///
  /// On success the access token is persisted and the refresh cookie is in the
  /// jar, so every later call is authenticated automatically.
  Future<AuthResult> login({
    required String username,
    required String password,
  }) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/auth/login',
      body: <String, dynamic>{'username': username, 'password': password},
    );
    return _adopt(AuthResult.fromJson(Json.asMap(body)));
  }

  /// Opens a throwaway Guest session. No body, no Authorization header.
  ///
  /// **Mints a brand-new account on every call**, so never call it to restore
  /// a session at launch — a surviving refresh cookie goes through
  /// `/auth/refresh` like any other. Rate limited to five a minute, same
  /// bucket as [login].
  Future<AuthResult> guest() async {
    final body = await _client.post<Map<String, dynamic>>('/auth/guest');
    return _adopt(AuthResult.fromJson(Json.asMap(body)));
  }

  /// Signs in with a Firebase ID token — the Google path. Creates the account
  /// on first use, taking name, email and avatar from the Google profile.
  ///
  /// The Firebase token goes in the `Authorization` header, not the body, and
  /// replaces our own token for this one call.
  ///
  /// Called while a Guest refresh cookie is still in the jar, this **upgrades
  /// that Guest account in place** — same id, drafts intact, `isGuest` false —
  /// unless the Google/Apple account already exists, in which case it signs
  /// into that one and the Guest work is left behind. So never log out first.
  Future<AuthResult> loginWithFirebase(String firebaseIdToken) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/auth/firebase',
      headers: <String, String>{
        'Authorization': 'Bearer $firebaseIdToken',
      },
    );
    return _adopt(AuthResult.fromJson(Json.asMap(body)));
  }

  /// The signed-in user. Use it at startup to check a restored session.
  Future<AuthUser> me() async {
    final body = await _client.get<Map<String, dynamic>>('/auth/me');
    return AuthUser.fromJson(Json.asMap(body));
  }

  /// Clears the refresh cookie server-side, then drops everything locally.
  ///
  /// Refresh tokens are stateless, so a copy taken beforehand cannot be
  /// revoked — this ends the session on this device.
  Future<void> logout() async {
    try {
      await _client.postNoContent('/auth/logout');
    } finally {
      await _client.clearSession();
    }
  }

  Future<AuthResult> _adopt(AuthResult result) async {
    await _client.tokenStore.save(
      accessToken: result.accessToken,
      expiresIn: result.expiresIn,
    );
    return result;
  }
}

/// The profile mutations, plus the account's copy of where the traveller is.
/// Username and email are deliberately immutable.
class UsersApi {
  const UsersApi(this._client);

  final PlunoApiClient _client;

  /// Sets the display name. Required, non-empty, up to 255 characters.
  Future<AuthUser> updateName(String name) async {
    final body = await _client.patch<Map<String, dynamic>>(
      '/users/me',
      body: <String, dynamic>{'name': name},
    );
    return AuthUser.fromJson(Json.asMap(body));
  }

  /// Uploads a profile picture, up to 5 MB.
  Future<AuthUser> uploadAvatar({
    String? filePath,
    List<int>? bytes,
    String? filename,
  }) async {
    final form = await buildUploadForm(
      filePath: filePath,
      bytes: bytes,
      filename: filename,
    );
    final body = await _client.upload<Map<String, dynamic>>(
      '/users/me/avatar',
      form: form,
    );
    return AuthUser.fromJson(Json.asMap(body));
  }

  /// Deletes the account for good — trips, media, likes, follows, chats and
  /// every session, all at once. There is no waiting period and no undo.
  ///
  /// [password] is required for an account that has one and must be left off
  /// for a Google-only account, but nothing in the user model says which this
  /// is, so the server decides: a `400` means "this account has a password,
  /// send it" and a `403` means the one sent is wrong. **`403`, not `401`** —
  /// deliberately, so the client does not read a bad password as an expired
  /// token and try to refresh.
  ///
  /// The local session is cleared only once the server has actually deleted
  /// the account; a refused call leaves the traveller signed in. No
  /// `/auth/logout` afterwards — the sessions are already gone.
  Future<void> deleteAccount({String? password}) async {
    await _client.delete<void>(
      '/users/me',
      body: password == null || password.isEmpty
          ? null
          : <String, dynamic>{'password': password},
    );
    await _client.clearSession();
  }

  /// Where the traveller was last seen, or null when nothing is stored.
  ///
  /// Never a 404: "has not given permission yet" is an ordinary answer, so the
  /// endpoint returns 200 with `{"location": null}`.
  Future<UserLocation?> location() async {
    final body = await _client.get<Map<String, dynamic>>('/users/me/location');
    return UserLocation.fromEnvelope(body);
  }

  /// Stores one of our places as where the traveller is, replacing whatever
  /// was there.
  ///
  /// [placeId] is a `places.id` from a search or suggest result — not a
  /// Google place id. Anything but a UUID, or any extra field (the old
  /// `lat`/`lng` body), is a 400; a UUID with no such place is a 404.
  Future<UserLocation?> saveLocation(String placeId) async {
    final body = await _client.put<Map<String, dynamic>>(
      '/users/me/location',
      body: <String, dynamic>{'placeId': placeId},
    );
    return UserLocation.fromEnvelope(body);
  }

  /// Which onboarding pages this account has answered.
  ///
  /// Always a 200: a brand new account comes back with both halves null,
  /// which is the answer rather than an error.
  Future<UserPreferences> preferences() async {
    final body =
        await _client.get<Map<String, dynamic>>('/users/me/preferences');
    return UserPreferences.fromJson(Json.asMap(body));
  }

  /// Records what the traveller tapped on the Location Access page.
  ///
  /// Anything but [LocationAccessAnswer.granted] also erases the stored
  /// place, so there is no need to call `deleteLocation` as well. And
  /// `granted` does not store one — that still takes [saveLocation].
  Future<UserPreferences> saveLocationAccess(
    LocationAccessAnswer status,
  ) async {
    final body = await _client.put<Map<String, dynamic>>(
      '/users/me/preferences/location-access',
      body: <String, dynamic>{'status': status.wire},
    );
    return UserPreferences.fromJson(Json.asMap(body));
  }

  /// Records สไตล์เที่ยวของฉัน. Replaces the whole set — a list left out
  /// comes back empty, so send the lot every time.
  ///
  /// An empty [preference] is how "answered, chose nothing" is written, which
  /// is what stops the page being asked again.
  Future<UserPreferences> saveTravelStyle(
    TravelStylePreference preference,
  ) async {
    final body = await _client.put<Map<String, dynamic>>(
      '/users/me/preferences/travel-style',
      body: preference.toJson(),
    );
    return UserPreferences.fromJson(Json.asMap(body));
  }

  /// Erases the stored position. Idempotent — a 204 either way, so there is no
  /// need to find out whether anything was there.
  Future<void> deleteLocation() => _client.delete<void>('/users/me/location');
}
