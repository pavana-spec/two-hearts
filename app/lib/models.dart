class Profile {
  final String userId;
  final String fullName;
  final String gender; // MALE | FEMALE
  final int age;
  final String dateOfBirth; // YYYY-MM-DD
  final String caste;
  final String? subCaste;
  final String occupation;
  final String? education;
  final String city;
  final String? state;
  final int? heightCm;
  final String familyDescription;
  final String? about;
  final String? photoUrl;
  final List<String> photos; // gallery photos, in order
  final String? workVerified; // company domain of a confirmed work email, e.g. infosys.com
  final bool superLikedMe; // this person super-liked me (shown first in Discover)
  final bool photosBlurred; // their photos are private until we match
  final bool photosPrivate; // (own profile) I blur my photos until a match
  final bool verified; // selfie-verified (blue badge)
  final String? phone; // only after the viewer unlocks it
  final List<String> interests;
  final Map<String, String>? vibe; // only on your own profile
  final Map<String, String> lifestyle; // body type, style, food, drinking, smoking, partying
  final Map<String, List<String>> partnerPrefs; // (own profile) my ideal partner
  final bool fitsMyType; // fits the viewer's ideal-partner choices
  final MatchInfo? match; // vibe match with the viewer
  final InterestInfo? interest; // only on the detail endpoint
  final ContactInfo? contact; // only on the detail endpoint
  final String? status; // only for admins

  Profile({
    required this.userId,
    required this.fullName,
    required this.gender,
    required this.age,
    required this.dateOfBirth,
    required this.caste,
    this.subCaste,
    required this.occupation,
    this.education,
    required this.city,
    this.state,
    this.heightCm,
    required this.familyDescription,
    this.about,
    this.photoUrl,
    this.photos = const [],
    this.workVerified,
    this.superLikedMe = false,
    this.photosBlurred = false,
    this.photosPrivate = false,
    this.verified = false,
    this.phone,
    this.interests = const [],
    this.vibe,
    this.lifestyle = const {},
    this.partnerPrefs = const {},
    this.fitsMyType = false,
    this.match,
    this.interest,
    this.contact,
    this.status,
  });

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        userId: j['userId'],
        fullName: j['fullName'],
        gender: j['gender'],
        age: j['age'],
        dateOfBirth: j['dateOfBirth'],
        caste: j['caste'],
        subCaste: j['subCaste'],
        occupation: j['occupation'],
        education: j['education'],
        city: j['city'],
        state: j['state'],
        heightCm: j['heightCm'],
        familyDescription: j['familyDescription'],
        about: j['about'],
        photoUrl: j['photoUrl'],
        photos: List<String>.from(j['photos'] ?? const []),
        workVerified: j['workVerified'],
        superLikedMe: j['superLikedMe'] == true,
        photosBlurred: j['photosBlurred'] == true,
        photosPrivate: j['photosPrivate'] == true,
        verified: j['verified'] == true,
        phone: j['phone'],
        interests: List<String>.from(j['interests'] ?? const []),
        vibe: j['vibe'] == null ? null : Map<String, String>.from(j['vibe']),
        lifestyle: Map<String, String>.from(j['lifestyle'] ?? const {}),
        partnerPrefs: {
          for (final e in ((j['partnerPrefs'] ?? const {}) as Map).entries)
            e.key as String: List<String>.from(e.value ?? const [])
        },
        fitsMyType: j['fitsMyType'] == true,
        match: j['match'] == null ? null : MatchInfo.fromJson(j['match']),
        interest:
            j['interest'] == null ? null : InterestInfo.fromJson(j['interest']),
        contact:
            j['contact'] == null ? null : ContactInfo.fromJson(j['contact']),
        status: j['status'],
      );

  /// Profile picture first, then the other gallery photos.
  List<String> get allPhotos => [if (photoUrl != null) photoUrl!, ...photos.where((u) => u != photoUrl)];

  String get location =>
      [city, if (state != null && state!.isNotEmpty) state].join(', ');
  String get genderLabel => gender == 'MALE' ? 'Male' : 'Female';
}

class InterestRef {
  final String id;
  final String status;
  InterestRef(this.id, this.status);
  static InterestRef? fromJson(dynamic j) =>
      j == null ? null : InterestRef(j['id'], j['status']);
}

/// Whether the viewer can see this member's phone number, and what it costs.
class ContactInfo {
  final bool unlocked;
  final bool canUnlock; // an interest between them was accepted
  final num price; // rupees, 0 = free
  ContactInfo(
      {required this.unlocked, required this.canUnlock, required this.price});
  factory ContactInfo.fromJson(Map<String, dynamic> j) => ContactInfo(
      unlocked: j['unlocked'] == true,
      canUnlock: j['canUnlock'] == true,
      price: j['price'] ?? 0);
}

class InterestInfo {
  final InterestRef? sent;
  final InterestRef? received;
  final bool connected;
  InterestInfo({this.sent, this.received, required this.connected});
  factory InterestInfo.fromJson(Map<String, dynamic> j) => InterestInfo(
        sent: InterestRef.fromJson(j['sent']),
        received: InterestRef.fromJson(j['received']),
        connected: j['connected'] == true,
      );
}

class Me {
  final String id;
  final String phone;
  final String role; // USER | ADMIN
  final String status; // PENDING | APPROVED | BLOCKED
  final bool profileComplete;
  final int coinBalance;
  final String? workEmail; // confirmed company email
  final DateTime? premiumUntil; // set while Premium is active
  final bool verified;
  final int rewardPoints; // women: points earned from gifts
  final Profile? profile;

  Me({
    required this.id,
    required this.phone,
    required this.role,
    required this.status,
    required this.profileComplete,
    this.coinBalance = 0,
    this.workEmail,
    this.premiumUntil,
    this.verified = false,
    this.rewardPoints = 0,
    this.profile,
  });

  bool get isPremium => premiumUntil != null && premiumUntil!.isAfter(DateTime.now());

  bool get isAdmin => role == 'ADMIN';
  bool get isApproved => status == 'APPROVED';

  factory Me.fromJson(Map<String, dynamic> j) => Me(
        id: j['id'],
        phone: j['phone'],
        role: j['role'],
        status: j['status'],
        profileComplete: j['profileComplete'] == true,
        coinBalance: j['coinBalance'] ?? 0,
        workEmail: j['workEmail'],
        verified: j['verified'] == true,
        rewardPoints: j['rewardPoints'] ?? 0,
        premiumUntil: j['premiumUntil'] == null ? null : DateTime.parse(j['premiumUntil']).toLocal(),
        profile: j['profile'] == null ? null : Profile.fromJson(j['profile']),
      );
}

class InterestItem {
  final String id;
  final String status; // PENDING | ACCEPTED | DECLINED
  final String? message;
  final DateTime createdAt;
  final Profile profile;

  InterestItem(
      {required this.id,
      required this.status,
      this.message,
      required this.createdAt,
      required this.profile});

  factory InterestItem.fromJson(Map<String, dynamic> j) => InterestItem(
        id: j['id'],
        status: j['status'],
        message: j['message'],
        createdAt: DateTime.parse(j['createdAt']),
        profile: Profile.fromJson(j['profile']),
      );
}

class SearchFilters {
  String occupation;
  String caste;
  String city;
  String gender; // '' = default (opposite), MALE, FEMALE, ANY
  int? minAge;
  int? maxAge;

  SearchFilters(
      {this.occupation = '',
      this.caste = '',
      this.city = '',
      this.gender = '',
      this.minAge,
      this.maxAge});

  Map<String, String> toQuery() => {
        if (occupation.trim().isNotEmpty) 'occupation': occupation.trim(),
        if (caste.trim().isNotEmpty) 'caste': caste.trim(),
        if (city.trim().isNotEmpty) 'city': city.trim(),
        if (gender.isNotEmpty) 'gender': gender,
        if (minAge != null) 'minAge': '$minAge',
        if (maxAge != null) 'maxAge': '$maxAge',
      };

  int get activeCount =>
      [caste, city].where((s) => s.trim().isNotEmpty).length +
      (gender.isNotEmpty ? 1 : 0) +
      (minAge != null || maxAge != null ? 1 : 0);
}

class CoinPack {
  final String id;
  final int coins;
  final num priceInr;
  CoinPack(this.id, this.coins, this.priceInr);
}

class Wallet {
  final int balance;
  final List<CoinPack> packs;
  final int voiceRate; // flat coins per call, unlimited time (0 = free)
  final int videoRate;
  Wallet(
      {required this.balance,
      required this.packs,
      required this.voiceRate,
      required this.videoRate});
  factory Wallet.fromJson(Map<String, dynamic> j) => Wallet(
        balance: j['balance'],
        packs: (j['packs'] as List)
            .map((p) => CoinPack(p['id'], p['coins'], p['priceInr']))
            .toList(),
        voiceRate: j['rates']['VOICE'],
        videoRate: j['rates']['VIDEO'],
      );
}

class AgoraJoin {
  final String? appId;
  final String channel;
  final int uid;
  final String? token;
  AgoraJoin({this.appId, required this.channel, required this.uid, this.token});
}

class CallInfo {
  final String id;
  final String type; // VOICE | VIDEO
  final String
      status; // RINGING | ACTIVE | ENDED | DECLINED | MISSED | CANCELLED
  final String role; // caller | callee
  final int ratePerMin;
  final int price; // flat coins for the whole call
  final int maxSeconds;
  final DateTime? startedAt;
  final int? durationSeconds;
  final int? coinsCharged;
  final bool devMode;
  final AgoraJoin? agora;
  final Profile? other;
  final int? balance;

  CallInfo({
    required this.id,
    required this.type,
    required this.status,
    required this.role,
    required this.ratePerMin,
    this.price = 0,
    required this.maxSeconds,
    this.startedAt,
    this.durationSeconds,
    this.coinsCharged,
    required this.devMode,
    this.agora,
    this.other,
    this.balance,
  });

  bool get isVideo => type == 'VIDEO';
  bool get isCaller => role == 'caller';
  bool get isOver =>
      const ['ENDED', 'DECLINED', 'MISSED', 'CANCELLED'].contains(status);

  factory CallInfo.fromJson(Map<String, dynamic> j) => CallInfo(
        id: j['id'],
        type: j['type'],
        status: j['status'],
        role: j['role'],
        ratePerMin: j['ratePerMin'] ?? 0,
        price: j['price'] ?? 0,
        maxSeconds: j['maxSeconds'],
        startedAt:
            j['startedAt'] == null ? null : DateTime.parse(j['startedAt']),
        durationSeconds: j['durationSeconds'],
        coinsCharged: j['coinsCharged'],
        devMode: j['devMode'] == true,
        agora: j['agora'] == null
            ? null
            : AgoraJoin(
                appId: j['agora']['appId'],
                channel: j['agora']['channel'],
                uid: j['agora']['uid'],
                token: j['agora']['token'],
              ),
        other: j['other'] == null ? null : Profile.fromJson(j['other']),
        balance: j['balance'],
      );
}

/// Vibe match between the viewer and another member.
class MatchInfo {
  final bool available; // both have filled in interests and vibe
  final String? reason; // ADD_YOURS | THEIRS_MISSING when not available
  final bool unlocked;
  final int price; // coins to unlock (0 = free)
  final int? percent;
  final String? label;
  final List<String> sharedInterests;
  final List<String> highlights;
  final List<String> differences;
  final String? summary;

  MatchInfo({
    required this.available,
    this.reason,
    required this.unlocked,
    required this.price,
    this.percent,
    this.label,
    this.sharedInterests = const [],
    this.highlights = const [],
    this.differences = const [],
    this.summary,
  });

  factory MatchInfo.fromJson(Map<String, dynamic> j) => MatchInfo(
        available: j['available'] == true,
        reason: j['reason'],
        unlocked: j['unlocked'] == true,
        price: j['price'] ?? 0,
        percent: j['percent'],
        label: j['label'],
        sharedInterests: List<String>.from(j['sharedInterests'] ?? const []),
        highlights: List<String>.from(j['highlights'] ?? const []),
        differences: List<String>.from(j['differences'] ?? const []),
        summary: j['summary'],
      );
}

class VibeQuestion {
  final String id;
  final String question;
  final List<String> options;
  final String group; // vibe | lifestyle | partner
  VibeQuestion(this.id, this.question, this.options, [this.group = 'vibe']);
  factory VibeQuestion.fromJson(Map<String, dynamic> j, [String? group]) =>
      VibeQuestion(j['id'], j['question'], List<String>.from(j['options']),
          group ?? j['group'] ?? 'vibe');
}

/// Short labels and icons for lifestyle answers on a profile.
const kLifestyleLabels = {
  'bodyType': 'Body type',
  'style': 'Style',
  'food': 'Food',
  'drinks': 'Drinks',
  'smoking': 'Smokes',
  'partying': 'Parties',
};

class MatchOptions {
  final List<String> interests;
  final List<VibeQuestion> vibeQuestions;
  final List<VibeQuestion> partnerQuestions;
  MatchOptions(this.interests, this.vibeQuestions, [this.partnerQuestions = const []]);
  factory MatchOptions.fromJson(Map<String, dynamic> j) => MatchOptions(
        List<String>.from(j['interests']),
        (j['vibeQuestions'] as List)
            .map((q) => VibeQuestion.fromJson(q))
            .toList(),
        ((j['partnerQuestions'] ?? const []) as List)
            .map((q) => VibeQuestion.fromJson(q, 'partner'))
            .toList(),
      );
}

class ChatMessage {
  final String id;
  final String text;
  final String? gift; // gift id (rose, chocolate, teddy, ring) when this is a gift
  final int points; // reward points I earned from this gift
  final bool fromMe;
  final DateTime createdAt;
  final bool read;
  ChatMessage({required this.id, required this.text, this.gift, this.points = 0, required this.fromMe, required this.createdAt, this.read = false});
  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'],
        text: j['text'],
        gift: j['gift'],
        points: j['points'] ?? 0,
        fromMe: j['fromMe'] == true,
        createdAt: DateTime.parse(j['createdAt']).toLocal(),
        read: j['read'] == true,
      );
}

/// One row in the Chats list.
class ChatSummary {
  final Profile profile;
  final bool unlocked;
  final int price; // coins to unlock (0 = free)
  final int unread;
  final String? lastText; // null when locked or no messages yet
  final bool lastFromMe;
  final DateTime? lastAt;
  ChatSummary({required this.profile, required this.unlocked, required this.price, required this.unread, this.lastText, this.lastFromMe = false, this.lastAt});
  factory ChatSummary.fromJson(Map<String, dynamic> j) {
    final last = j['lastMessage'];
    return ChatSummary(
      profile: Profile.fromJson(j['profile']),
      unlocked: j['unlocked'] == true,
      price: j['price'] ?? 0,
      unread: j['unread'] ?? 0,
      lastText: last?['text'],
      lastFromMe: last?['fromMe'] == true,
      lastAt: last == null ? null : DateTime.parse(last['createdAt']).toLocal(),
    );
  }
}

/// A conversation: locked (pay to chat) or open with its messages.
class ChatThread {
  final Profile profile;
  final bool unlocked;
  final int price;
  final int waiting; // unread messages waiting while locked
  final List<ChatMessage> messages;
  ChatThread({required this.profile, required this.unlocked, required this.price, this.waiting = 0, this.messages = const []});
  factory ChatThread.fromJson(Map<String, dynamic> j) => ChatThread(
        profile: Profile.fromJson(j['profile']),
        unlocked: j['unlocked'] == true,
        price: j['price'] ?? 0,
        waiting: j['waiting'] ?? 0,
        messages: (j['messages'] as List? ?? const []).map((m) => ChatMessage.fromJson(m)).toList(),
      );
}

class Gift {
  final String id, name, emoji;
  final int coins;
  Gift(this.id, this.name, this.emoji, this.coins);
  factory Gift.fromJson(Map<String, dynamic> j) => Gift(j['id'], j['name'], j['emoji'], j['coins']);
}

class PremiumPlan {
  final String id;
  final int days, coins;
  PremiumPlan(this.id, this.days, this.coins);
  factory PremiumPlan.fromJson(Map<String, dynamic> j) => PremiumPlan(j['id'], j['days'], j['coins']);
}

/// Prices, limits and offers for the signed-in member.
class Perks {
  final int balance;
  final bool premium;
  final DateTime? premiumUntil;
  final int? likesLeft; // null = unlimited
  final int? freeLikesPerDay;
  final bool freeSuperLike;
  final int revealPrice, superLikePrice, rewindPrice, topPicksPrice;
  final List<PremiumPlan> plans;
  final List<Gift> gifts;
  final int likedYou;
  final bool dailyBonusAvailable;
  final int dailyBonusCoins;
  final int firstBuyBonusPercent;

  Perks({
    required this.balance,
    required this.premium,
    this.premiumUntil,
    this.likesLeft,
    this.freeLikesPerDay,
    required this.freeSuperLike,
    required this.revealPrice,
    required this.superLikePrice,
    required this.rewindPrice,
    required this.topPicksPrice,
    required this.plans,
    required this.gifts,
    required this.likedYou,
    required this.dailyBonusAvailable,
    required this.dailyBonusCoins,
    required this.firstBuyBonusPercent,
  });

  factory Perks.fromJson(Map<String, dynamic> j) => Perks(
        balance: j['balance'],
        premium: j['premium']['active'] == true,
        premiumUntil: j['premium']['until'] == null ? null : DateTime.parse(j['premium']['until']).toLocal(),
        likesLeft: j['likesLeft'],
        freeLikesPerDay: j['freeLikesPerDay'],
        freeSuperLike: j['freeSuperLike'] == true,
        revealPrice: j['prices']['reveal'],
        superLikePrice: j['prices']['superLike'],
        rewindPrice: j['prices']['rewind'],
        topPicksPrice: j['prices']['topPicks'],
        plans: (j['plans'] as List).map((p) => PremiumPlan.fromJson(p)).toList(),
        gifts: (j['gifts'] as List).map((g) => Gift.fromJson(g)).toList(),
        likedYou: j['likedYou'] ?? 0,
        dailyBonusAvailable: j['dailyBonus']['available'] == true,
        dailyBonusCoins: j['dailyBonus']['coins'] ?? 0,
        firstBuyBonusPercent: j['firstBuyBonusPercent'] ?? 0,
      );
}

/// Someone who liked me: hidden (teaser) until revealed.
class LikeItem {
  final String interestId;
  final bool superLike;
  final bool revealed;
  final String? message;
  final Profile? profile;
  final String initial;
  final int? age;
  final String? city;
  final String? occupation;
  LikeItem({required this.interestId, required this.superLike, required this.revealed, this.message, this.profile, this.initial = '?', this.age, this.city, this.occupation});
  factory LikeItem.fromJson(Map<String, dynamic> j) {
    final t = j['teaser'];
    final p = j['profile'] == null ? null : Profile.fromJson(j['profile']);
    return LikeItem(
      interestId: j['interestId'],
      superLike: j['superLike'] == true,
      revealed: j['revealed'] == true,
      message: j['message'],
      profile: p,
      initial: t?['initial'] ?? (p?.fullName.isNotEmpty == true ? p!.fullName[0] : '?'),
      age: t?['age'] ?? p?.age,
      city: t?['city'] ?? p?.city,
      occupation: t?['occupation'] ?? p?.occupation,
    );
  }
}

class TopPick {
  final int percent;
  final Profile? profile;
  final String initial;
  final int? age;
  final String? city;
  final String? occupation;
  TopPick({required this.percent, this.profile, this.initial = '?', this.age, this.city, this.occupation});
  factory TopPick.fromJson(Map<String, dynamic> j) {
    final t = j['teaser'];
    final p = j['profile'] == null ? null : Profile.fromJson(j['profile']);
    return TopPick(
      percent: j['percent'],
      profile: p,
      initial: t?['initial'] ?? (p?.fullName.isNotEmpty == true ? p!.fullName[0] : '?'),
      age: t?['age'] ?? p?.age,
      city: t?['city'] ?? p?.city,
      occupation: t?['occupation'] ?? p?.occupation,
    );
  }
}

class Rewards {
  final int points;
  final num rupeesPerPoint;
  final int minPoints;
  final int sharePercent;
  final List<Map<String, dynamic>> earned;
  final List<Map<String, dynamic>> payouts;
  Rewards({required this.points, required this.rupeesPerPoint, required this.minPoints, required this.sharePercent, required this.earned, required this.payouts});
  factory Rewards.fromJson(Map<String, dynamic> j) => Rewards(
        points: j['points'],
        rupeesPerPoint: j['rupeesPerPoint'],
        minPoints: j['minPoints'],
        sharePercent: j['sharePercent'],
        earned: List<Map<String, dynamic>>.from(j['earned']),
        payouts: List<Map<String, dynamic>>.from(j['payouts']),
      );
}
