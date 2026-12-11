import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'services/api.dart';

/// Holds the logged-in user and shares the API client with every screen.
class Session extends ChangeNotifier {
  final Api api = Api();
  Me? me;
  bool loading = true;

  static const _tokenKey = 'auth_token';

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    api.token = prefs.getString(_tokenKey);
    if (api.token != null) {
      try {
        me = await api.getMe();
      } on ApiException {
        api.token = null;
        await prefs.remove(_tokenKey);
      } catch (_) {
        // Offline: keep the token and try again later.
      }
    }
    loading = false;
    notifyListeners();
  }

  /// Checks the emailed code and logs in.
  Future<void> verifyEmailCode(String phone, String code) async {
    final r = await api.verifyEmailLogin(phone, code);
    api.token = r.token;
    me = r.me;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, r.token);
    notifyListeners();
  }

  Future<void> refresh() async {
    me = await api.getMe();
    notifyListeners();
  }

  void setMe(Me value) {
    me = value;
    notifyListeners();
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    api.token = null;
    me = null;
    notifyListeners();
  }
}
