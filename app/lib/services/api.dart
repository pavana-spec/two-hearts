import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config.dart';
import '../models.dart';

class ApiException implements Exception {
  final int status;
  final String message;
  final Map<String, String> fields;
  ApiException(this.status, this.message, [this.fields = const {}]);
  @override
  String toString() => message;
}

/// Talks to the Node.js backend.
class Api {
  String? token;
  final http.Client _client = http.Client();

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('${AppConfig.apiBaseUrl}$path').replace(queryParameters: query);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  dynamic _decode(http.Response res) {
    final body = res.body.isEmpty ? null : jsonDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    final fields = <String, String>{};
    if (body is Map && body['fields'] is Map) {
      (body['fields'] as Map).forEach((k, v) => fields['$k'] = '$v');
    }
    throw ApiException(
      res.statusCode,
      body is Map && body['error'] != null
          ? '${body['error']}'
          : 'Request failed (${res.statusCode})',
      fields,
    );
  }

  Future<dynamic> _get(String path, [Map<String, String>? q]) async =>
      _decode(await _client.get(_uri(path, q), headers: _headers));
  Future<dynamic> _send(String method, String path, Object body) async {
    final req = http.Request(method, _uri(path))
      ..headers.addAll(_headers)
      ..body = jsonEncode(body);
    return _decode(await http.Response.fromStream(await _client.send(req)));
  }

  // Auth
  Future<({String token, Me me})> loginWithFirebaseToken(String idToken) async {
    final j = await _send('POST', '/api/auth/firebase', {'idToken': idToken});
    return (token: j['token'] as String, me: Me.fromJson(j['user']));
  }

  /// Asks for a login code by email. Returns needEmail = true when this
  /// number has no email yet (new member), otherwise the masked address.
  Future<({bool needEmail, bool fixedCode, String? sentTo, String? devCode})>
      startEmailLogin(String phone, {String? email}) async {
    final j = await _send('POST', '/api/auth/email/start',
        {'phone': phone, if (email != null) 'email': email});
    return (
      needEmail: j['needEmail'] == true,
      fixedCode: j['fixedCode'] == true,
      sentTo: j['sentTo'] as String?,
      devCode: j['devCode'] as String?,
    );
  }

  Future<({String token, Me me})> verifyEmailLogin(
      String phone, String code) async {
    final j = await _send(
        'POST', '/api/auth/email/verify', {'phone': phone, 'code': code});
    return (token: j['token'] as String, me: Me.fromJson(j['user']));
  }

  // Me
  Future<Me> getMe() async => Me.fromJson(await _get('/api/me'));
  Future<Me> saveProfile(Map<String, dynamic> data) async =>
      Me.fromJson(await _send('PUT', '/api/me/profile', data));
  Future<Me> uploadPhoto(Uint8List bytes, String filename) async {
    final ext = filename.toLowerCase().split('.').last;
    final type = ext == 'png' ? 'png' : (ext == 'webp' ? 'webp' : 'jpeg');
    final req = http.MultipartRequest('POST', _uri('/api/me/photo'))
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(http.MultipartFile.fromBytes('photo', bytes,
          filename: filename, contentType: MediaType('image', type)));
    return Me.fromJson(
        _decode(await http.Response.fromStream(await req.send())));
  }

  /// Adds a photo to my gallery (up to 6). The first one also becomes the profile picture.
  Future<Me> addPhoto(Uint8List bytes, String filename) async {
    final ext = filename.toLowerCase().split('.').last;
    final type = ext == 'png' ? 'png' : (ext == 'webp' ? 'webp' : 'jpeg');
    final req = http.MultipartRequest('POST', _uri('/api/me/photos'))
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(http.MultipartFile.fromBytes('photo', bytes, filename: filename, contentType: MediaType('image', type)));
    return Me.fromJson(_decode(await http.Response.fromStream(await req.send())));
  }

  static String _path(String url) => Uri.parse(url).path;
  Future<Me> deletePhoto(String url) async => Me.fromJson(await _send('DELETE', '/api/me/photos?url=${Uri.encodeQueryComponent(_path(url))}', {}));
  Future<Me> setMainPhoto(String url) async => Me.fromJson(await _send('POST', '/api/me/photos/primary', {'url': _path(url)}));

  // Company email confirmation
  Future<({String sentTo, bool testMode, String? devCode})> startWorkEmail(String email) async {
    final j = await _send('POST', '/api/me/work-email', {'email': email});
    return (sentTo: j['sentTo'] as String, testMode: j['testMode'] == true, devCode: j['devCode'] as String?);
  }

  Future<Me> verifyWorkEmail(String code) async => Me.fromJson(await _send('POST', '/api/me/work-email/verify', {'code': code}));
  Future<Me> removeWorkEmail() async => Me.fromJson(await _send('DELETE', '/api/me/work-email', {}));

  // Chat
  Future<List<ChatSummary>> chats() async => ((await _get('/api/chats')) as List).map((e) => ChatSummary.fromJson(e)).toList();
  Future<ChatThread> chat(String userId, {DateTime? after}) async =>
      ChatThread.fromJson(await _get('/api/chats/$userId', after == null ? null : {'after': after.toUtc().toIso8601String()}));
  Future<int> unlockChat(String userId) async => (await _send('POST', '/api/chats/$userId/unlock', {}))['balance'] as int;
  Future<ChatMessage> sendMessage(String userId, String text) async =>
      ChatMessage.fromJson(await _send('POST', '/api/chats/$userId/messages', {'text': text}));

  // Paid perks
  Future<Perks> perks() async => Perks.fromJson(await _get('/api/perks'));
  Future<int> claimDailyBonus() async => (await _send('POST', '/api/perks/daily-bonus', {}))['balance'] as int;
  Future<int> buyPremium(String plan) async => (await _send('POST', '/api/perks/premium', {'plan': plan}))['balance'] as int;
  Future<int> rewind() async => (await _send('POST', '/api/perks/rewind', {}))['balance'] as int;
  Future<({int price, List<LikeItem> likes})> likes() async {
    final j = await _get('/api/likes');
    return (price: j['price'] as int, likes: (j['likes'] as List).map((e) => LikeItem.fromJson(e)).toList());
  }

  Future<Profile> revealLike(String interestId) async =>
      Profile.fromJson((await _send('POST', '/api/likes/$interestId/reveal', {}))['profile']);
  Future<({bool ready, bool unlocked, int price, List<TopPick> picks})> topPicks() async {
    final j = await _get('/api/top-picks');
    return (
      ready: j['ready'] == true,
      unlocked: j['unlocked'] == true,
      price: j['price'] as int,
      picks: (j['picks'] as List).map((e) => TopPick.fromJson(e)).toList(),
    );
  }

  Future<void> unlockTopPicks() async => _send('POST', '/api/top-picks/unlock', {});
  Future<({ChatMessage message, int balance})> sendGift(String userId, String giftId) async {
    final j = await _send('POST', '/api/chats/$userId/gift', {'giftId': giftId});
    return (message: ChatMessage.fromJson(j['message']), balance: j['balance'] as int);
  }

  // Safety & privacy
  Future<Me> setPhotoPrivacy(bool private) async => Me.fromJson(await _send('PUT', '/api/me/photo-privacy', {'private': private}));
  Future<void> block(String userId) async => _send('POST', '/api/blocks', {'userId': userId});
  Future<void> unblock(String userId) async => _send('DELETE', '/api/blocks/$userId', {});
  Future<List<Profile>> blocked() async => ((await _get('/api/blocks')) as List).map((e) => Profile.fromJson(e)).toList();
  Future<void> report(String userId, String reason, {String? details}) async =>
      _send('POST', '/api/reports', {'userId': userId, 'reason': reason, if (details != null && details.isNotEmpty) 'details': details});

  // Selfie verification
  Future<Map<String, dynamic>> verification() async => Map<String, dynamic>.from(await _get('/api/me/verification'));
  Future<void> submitVerification(Uint8List bytes, String filename, String pose) async {
    final req = http.MultipartRequest('POST', _uri('/api/me/verification'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['pose'] = pose
      ..files.add(http.MultipartFile.fromBytes('photo', bytes, filename: filename, contentType: MediaType('image', 'jpeg')));
    _decode(await http.Response.fromStream(await req.send()));
  }

  // Gift rewards (women)
  Future<Rewards> rewards() async => Rewards.fromJson(await _get('/api/rewards'));
  Future<void> cashOut(int points, String upiId) async => _send('POST', '/api/rewards/cashout', {'points': points, 'upiId': upiId});

  // Admin queues
  Future<List<Map<String, dynamic>>> adminReports() async => List<Map<String, dynamic>>.from(await _get('/api/admin/reports'));
  Future<void> resolveReport(String id) async => _send('PATCH', '/api/admin/reports/$id', {'status': 'RESOLVED'});
  Future<List<Map<String, dynamic>>> adminVerifications() async => List<Map<String, dynamic>>.from(await _get('/api/admin/verifications'));
  Future<void> reviewVerification(String id, String status, {String? note}) async =>
      _send('PATCH', '/api/admin/verifications/$id', {'status': status, if (note != null) 'note': note});
  Future<List<Map<String, dynamic>>> adminPayouts() async => List<Map<String, dynamic>>.from(await _get('/api/admin/payouts'));
  Future<void> settlePayout(String id, String status, {String? note}) async =>
      _send('PATCH', '/api/admin/payouts/$id', {'status': status, if (note != null) 'note': note});
  Future<void> deleteUser(String id) async => _send('DELETE', '/api/admin/users/$id', {});
  Future<void> deleteMyAccount() async => _send('DELETE', '/api/me', {'confirm': 'DELETE'});
  Future<List<Map<String, dynamic>>> adminDeletionRequests() async =>
      List<Map<String, dynamic>>.from(await _get('/api/admin/deletion-requests'));
  Future<void> handleDeletionRequest(String id, {required bool delete}) async =>
      _send('POST', '/api/admin/deletion-requests/$id', {'action': delete ? 'DELETE' : 'DISMISS'});
  Future<void> adminRemovePhoto(String userId, String url) async =>
      _send('DELETE', '/api/admin/users/$userId/photos?url=${Uri.encodeQueryComponent(Uri.parse(url).path)}', {});

  // Profiles
  Future<({int total, List<Profile> results})> searchProfiles(SearchFilters f,
      {int page = 1}) async {
    final j = await _get('/api/profiles', {...f.toQuery(), 'page': '$page'});
    return (
      total: j['total'] as int,
      results: (j['results'] as List).map((e) => Profile.fromJson(e)).toList(),
    );
  }

  Future<List<String>> occupations({String gender = ''}) async => ((await _get(
          '/api/profiles/occupations',
          {if (gender.isNotEmpty) 'gender': gender})) as List)
      .map((e) => e['occupation'] as String)
      .toList();
  Future<Profile> getProfile(String userId) async =>
      Profile.fromJson(await _get('/api/profiles/$userId'));

  Future<MatchOptions> matchOptions() async =>
      MatchOptions.fromJson(await _get('/api/me/match-options'));

  /// Pays coins (once) to see the vibe match with a member.
  Future<MatchInfo> unlockMatch(String userId) async {
    final r = await _send('POST', '/api/profiles/$userId/match', {});
    return MatchInfo.fromJson(r['match']);
  }

  // Interests
  /// Sends an interest (a like). If they already liked me it's a match: matched = true.
  Future<({bool matched, Profile? profile})> sendInterest(String toUserId,
      {String? message, bool superLike = false}) async {
    final j = await _send('POST', '/api/interests', {
      'toUserId': toUserId,
      if (message != null && message.isNotEmpty) 'message': message,
      if (superLike) 'superLike': true,
    });
    return (
      matched: j['matched'] == true,
      profile: j['profile'] == null ? null : Profile.fromJson(j['profile'])
    );
  }

  /// Profiles for the swipe deck: people I haven't liked yet.
  Future<({int total, List<Profile> results})> discover({int page = 1, bool verifiedOnly = false, bool myType = false}) async {
    final j = await _get('/api/profiles', {
      'fresh': '1',
      'page': '$page',
      'pageSize': '20',
      if (verifiedOnly) 'verified': '1',
      if (myType) 'myType': '1',
    });
    return (
      total: j['total'] as int,
      results: (j['results'] as List).map((e) => Profile.fromJson(e)).toList()
    );
  }

  Future<List<InterestItem>> interests(String type) async =>
      ((await _get('/api/interests', {'type': type})) as List)
          .map((e) => InterestItem.fromJson(e))
          .toList();
  Future<void> respondInterest(String id, String status) async =>
      _send('PATCH', '/api/interests/$id', {'status': status});

  // Paid phone-number unlock
  /// Returns {unlocked: true} if free/already unlocked, otherwise {paymentId, amount, payUrl?, devMode?}.
  Future<Map<String, dynamic>> startContactUnlock(String targetUserId) async =>
      Map<String, dynamic>.from(
          await _send('POST', '/api/payments/contact/$targetUserId', {}));
  Future<String> paymentStatus(String paymentId) async =>
      (await _get('/api/payments/$paymentId'))['status'] as String;
  Future<void> devCompletePayment(String paymentId) async =>
      _send('POST', '/api/payments/$paymentId/dev-complete', {});

  // Wallet (coins)
  Future<Wallet> wallet() async => Wallet.fromJson(await _get('/api/wallet'));
  Future<Map<String, dynamic>> buyCoins(String packId) async =>
      Map<String, dynamic>.from(
          await _send('POST', '/api/wallet/buy', {'packId': packId}));

  // Calls
  Future<CallInfo> startCall(String calleeId, String type) async =>
      CallInfo.fromJson(await _send(
          'POST', '/api/calls', {'calleeId': calleeId, 'type': type}));
  Future<CallInfo?> incomingCall() async {
    final j = await _get('/api/calls/incoming');
    return j == null ? null : CallInfo.fromJson(j);
  }

  Future<CallInfo> callStatus(String id) async =>
      CallInfo.fromJson(await _get('/api/calls/$id'));
  Future<CallInfo> acceptCall(String id) async =>
      CallInfo.fromJson(await _send('POST', '/api/calls/$id/accept', {}));
  Future<CallInfo> declineCall(String id) async =>
      CallInfo.fromJson(await _send('POST', '/api/calls/$id/decline', {}));
  Future<CallInfo> endCall(String id) async =>
      CallInfo.fromJson(await _send('POST', '/api/calls/$id/end', {}));

  // Admin
  Future<Map<String, dynamic>> adminStats() async =>
      Map<String, dynamic>.from(await _get('/api/admin/stats'));
  Future<List<Profile>> adminUsers({String? status, String? q}) async =>
      ((await _get('/api/admin/users', {
        if (status != null) 'status': status,
        if (q != null && q.isNotEmpty) 'q': q
      })) as List)
          .map((e) => Profile.fromJson(e))
          .toList();
  Future<void> setUserStatus(String userId, String status) async =>
      _send('PATCH', '/api/admin/users/$userId/status', {'status': status});
}
