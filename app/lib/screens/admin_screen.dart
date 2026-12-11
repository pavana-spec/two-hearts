import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';
import '../widgets/profile_card.dart';
import 'profile_detail_screen.dart';

/// Admin panel: counts, and approve / block / un-block profiles.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  String _status = 'PENDING';
  final _q = TextEditingController();
  Map<String, dynamic>? _stats;
  List<Profile>? _users;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    try {
      final results = await Future.wait(
          [api.adminStats(), api.adminUsers(status: _status, q: _q.text)]);
      if (!mounted) return;
      setState(() {
        _stats = results[0] as Map<String, dynamic>;
        _users = results[1] as List<Profile>;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _setStatus(Profile p, String status) async {
    try {
      await context.read<Session>().api.setUserStatus(p.userId, status);
      if (mounted) showInfo(context, '${p.fullName}: ${status.toLowerCase()}');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin'),
          bottom: TabBar(
            isScrollable: true,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              const Tab(text: 'Members'),
              Tab(
                  text:
                      'Selfies${(s?['pendingVerifications'] ?? 0) > 0 ? ' (${s!['pendingVerifications']})' : ''}'),
              Tab(
                  text:
                      'Reports${(s?['openReports'] ?? 0) > 0 ? ' (${s!['openReports']})' : ''}'),
              Tab(
                  text:
                      'Cash-outs${(s?['pendingPayouts'] ?? 0) > 0 ? ' (${s!['pendingPayouts']})' : ''}'),
            ],
          ),
        ),
        body: TabBarView(children: [
          RefreshIndicator(
            onRefresh: _load,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (s != null)
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        _stat('Waiting', s['pending'], Colors.orange),
                        _stat('Approved', s['approved'], Colors.green),
                        _stat('Blocked', s['blocked'], Colors.red),
                        _stat('Interests', s['interests'], kRose),
                        _stat('Paid unlocks', s['paidUnlocks'], Colors.teal),
                        _stat('Total earnings', '₹${s['revenueInr']}',
                            Colors.teal),
                        _stat(
                            'Coin sales', '₹${s['coinSalesInr']}', Colors.teal),
                        _stat('Call minutes', s['callMinutes'], Colors.indigo),
                        _stat('Vibe matches seen', s['matchUnlocks'] ?? 0,
                            Colors.purple),
                        _stat('Coins on matches', s['coinsSpentOnMatches'] ?? 0,
                            Colors.purple),
                        _stat(
                            'Premium members', s['premiumMembers'] ?? 0, kGold),
                        for (final e
                            in ((s['coinsSpentOn'] as Map?) ?? {}).entries)
                          _stat('Coins on ${_kind(e.key)}', e.value, kGold),
                        _stat('Cash-outs to pay',
                            '₹${s['pendingPayoutInr'] ?? 0}', Colors.green),
                      ]),
                    const SizedBox(height: 16),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'PENDING', label: Text('Waiting')),
                        ButtonSegment(
                            value: 'APPROVED', label: Text('Approved')),
                        ButtonSegment(value: 'BLOCKED', label: Text('Blocked')),
                      ],
                      selected: {_status},
                      onSelectionChanged: (v) {
                        setState(() {
                          _status = v.first;
                          _users = null;
                        });
                        _load();
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _q,
                      decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search name, occupation or city'),
                      onSubmitted: (_) => _load(),
                    ),
                    const SizedBox(height: 12),
                    if (_users == null)
                      const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator()))
                    else if (_users!.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: Text('Nothing here')))
                    else
                      for (final p in _users!) ...[
                        ProfileCard(
                          profile: p,
                          onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => ProfileDetailScreen(
                                      userId: p.userId, preview: p))),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 6, 4, 14),
                          child: Row(children: [
                            Expanded(
                                child: Text(p.phone ?? '',
                                    style: const TextStyle(
                                        color: Colors.black54))),
                            if (_status != 'APPROVED')
                              FilledButton.tonal(
                                  onPressed: () => _setStatus(p, 'APPROVED'),
                                  child: const Text('Approve')),
                            IconButton(
                              tooltip: 'Delete account',
                              icon: const Icon(Icons.delete_forever_rounded,
                                  color: Colors.red),
                              onPressed: () => _delete(p),
                            ),
                            const SizedBox(width: 4),
                            if (_status != 'BLOCKED')
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red),
                                onPressed: () => _setStatus(p, 'BLOCKED'),
                                child: const Text('Block'),
                              ),
                          ]),
                        ),
                      ],
                  ],
                ),
              ),
            ),
          ),
          const _VerificationsTab(),
          const _ReportsTab(),
          const _PayoutsTab(),
        ]),
      ),
    );
  }

  String _kind(String k) =>
      const {
        'SUPER_LIKE': 'Super Likes',
        'REVEAL': 'seeing likes',
        'REWIND': 'rewinds',
        'TOP_PICKS': 'Top Picks',
        'GIFT': 'gifts',
        'PREMIUM': 'Premium',
        'CHAT': 'chat',
      }[k] ??
      k;

  Future<void> _delete(Profile p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${p.fullName}?'),
        content: const Text(
            'This permanently deletes the account, photos, chats, likes, calls and payments. It cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete forever')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<Session>().api.deleteUser(p.userId);
      if (mounted) showInfo(context, '${p.fullName} deleted');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Widget _stat(String label, dynamic value, Color color) => Container(
        width: 140,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$value',
              style: TextStyle(
                  fontSize: 26, fontWeight: FontWeight.bold, color: color)),
          Text(label, style: const TextStyle(color: Colors.black54)),
        ]),
      );
}

/// Selfies waiting for review: compare with the profile photo and approve or reject.
class _VerificationsTab extends StatefulWidget {
  const _VerificationsTab();
  @override
  State<_VerificationsTab> createState() => _VerificationsTabState();
}

class _VerificationsTabState extends State<_VerificationsTab> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<Session>().api.adminVerifications();
      if (mounted) setState(() => _rows = r);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _review(Map<String, dynamic> v, String status) async {
    String? note;
    if (status == 'REJECTED') {
      note = await showDialog<String>(
        context: context,
        builder: (ctx) {
          final c =
              TextEditingController(text: 'Face not clear or pose not copied');
          return AlertDialog(
            title: const Text('Reason for rejecting'),
            content: TextField(controller: c, maxLength: 200),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, c.text.trim()),
                  child: const Text('Reject')),
            ],
          );
        },
      );
      if (note == null) return;
    }
    try {
      await context
          .read<Session>()
          .api
          .reviewVerification(v['id'], status, note: note);
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    if (rows.isEmpty)
      return const Center(child: Text('No selfies to review 🎉'));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        for (final v in rows)
          Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                        '${v['member']?['fullName'] ?? 'Member'} · ${v['member']?['phone'] ?? ''}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text('Pose asked: ${v['pose']}',
                        style: const TextStyle(color: kRose)),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(child: _pic('Selfie', v['selfieUrl'])),
                      const SizedBox(width: 10),
                      Expanded(
                          child:
                              _pic('Profile photo', v['member']?['photoUrl'])),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red),
                          onPressed: () => _review(v, 'REJECTED'),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _review(v, 'APPROVED'),
                          icon: const Icon(Icons.verified_rounded),
                          label: const Text('Approve'),
                        ),
                      ),
                    ]),
                  ]),
            ),
          ),
      ]),
    );
  }

  Widget _pic(String label, String? url) => Column(children: [
        AspectRatio(
          aspectRatio: 0.8,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: url == null
                ? const ColoredBox(
                    color: kBlush, child: Center(child: Text('No photo')))
                : Image.network(url, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: const TextStyle(color: Colors.black54, fontSize: 12)),
      ]);
}

/// Reports from members. Block the reported member from the Members tab if needed.
class _ReportsTab extends StatefulWidget {
  const _ReportsTab();
  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  List<Map<String, dynamic>>? _rows;
  List<Map<String, dynamic>> _deletions = const []; // from the public delete-account web page

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = context.read<Session>().api;
      final r = await api.adminReports();
      final d = await api.adminDeletionRequests();
      if (mounted) setState(() {
        _rows = r;
        _deletions = d;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _act(Map<String, dynamic> r, {bool blockUser = false}) async {
    final api = context.read<Session>().api;
    try {
      if (blockUser)
        await api.setUserStatus(r['reported']['userId'], 'BLOCKED');
      await api.resolveReport(r['id']);
      if (mounted)
        showInfo(context,
            blockUser ? 'Member blocked and report closed' : 'Report closed');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    if (rows.isEmpty && _deletions.isEmpty) return const Center(child: Text('No open reports 🎉'));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        for (final d in _deletions)
          Card(
            color: Colors.red.shade50,
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.delete_forever_rounded, color: Colors.red),
                  SizedBox(width: 6),
                  Text('Account deletion request', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ]),
                const SizedBox(height: 6),
                Text('Number: ${d['phone']}'),
                if (d['email'] != null) Text('Email given: ${d['email']}'),
                Text(d['account'] == null
                    ? 'No account found for this number'
                    : 'Account: ${d['account']['name'] ?? 'no profile'}${d['account']['email'] != null ? ' · ${d['account']['email']}' : ''}'),
                if (d['reason'] != null) Text('“${d['reason']}”', style: const TextStyle(fontStyle: FontStyle.italic)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
                    onPressed: () async {
                      try {
                        await context.read<Session>().api.handleDeletionRequest(d['id'], delete: true);
                        if (mounted) showInfo(context, 'Account deleted');
                        _load();
                      } catch (e) {
                        if (mounted) showError(context, e);
                      }
                    },
                    child: const Text('Delete account'),
                  ),
                  TextButton(
                    onPressed: () async {
                      try {
                        await context.read<Session>().api.handleDeletionRequest(d['id'], delete: false);
                        _load();
                      } catch (e) {
                        if (mounted) showError(context, e);
                      }
                    },
                    child: const Text('Dismiss'),
                  ),
                ]),
              ]),
            ),
          ),
        for (final r in rows)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.flag_rounded, color: Colors.redAccent),
                      const SizedBox(width: 6),
                      Expanded(
                          child: Text(r['reason'],
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 16))),
                      if ((r['timesReported'] ?? 1) > 1)
                        Chip(
                            label: Text('Reported ${r['timesReported']}×'),
                            backgroundColor: Colors.red.shade50),
                    ]),
                    const SizedBox(height: 6),
                    Text(
                        'Reported: ${r['reported']?['fullName'] ?? '?'} (${r['reported']?['phone'] ?? ''})'),
                    Text(
                        'By: ${r['reporter']?['fullName'] ?? '?'} (${r['reporter']?['phone'] ?? ''})',
                        style: const TextStyle(color: Colors.black54)),
                    if (r['details'] != null) ...[
                      const SizedBox(height: 6),
                      Text('“${r['details']}”',
                          style: const TextStyle(fontStyle: FontStyle.italic)),
                    ],
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => ProfileDetailScreen(
                                    userId: r['reported']['userId']))),
                        child: const Text('View profile'),
                      ),
                      OutlinedButton(
                          onPressed: () => _act(r),
                          child: const Text('Dismiss')),
                      FilledButton(
                        style:
                            FilledButton.styleFrom(backgroundColor: Colors.red),
                        onPressed: () => _act(r, blockUser: true),
                        child: const Text('Block member'),
                      ),
                    ]),
                  ]),
            ),
          ),
      ]),
    );
  }
}

/// Women's reward cash-outs: pay by UPI outside the app, then mark as paid.
class _PayoutsTab extends StatefulWidget {
  const _PayoutsTab();
  @override
  State<_PayoutsTab> createState() => _PayoutsTabState();
}

class _PayoutsTabState extends State<_PayoutsTab> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<Session>().api.adminPayouts();
      if (mounted) setState(() => _rows = r);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _settle(Map<String, dynamic> p, String status) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(status == 'PAID'
            ? 'Mark ₹${p['amountInr']} as paid?'
            : 'Reject this cash-out?'),
        content: Text(status == 'PAID'
            ? 'Only do this after you have sent ₹${p['amountInr']} to ${p['upiId']} from your UPI app.'
            : 'The ${p['points']} points go back to her account.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(status == 'PAID' ? 'Yes, paid' : 'Reject')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<Session>().api.settlePayout(p['id'], status);
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    if (rows.isEmpty)
      return const Center(child: Text('No cash-outs to pay 🎉'));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        for (final p in rows)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              leading: const Icon(Icons.account_balance_wallet_rounded,
                  color: kGold, size: 34),
              title: Text('₹${p['amountInr']} → ${p['upiId']}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                  '${p['member']?['fullName'] ?? ''} · ${p['member']?['phone'] ?? ''} · ${p['points']} points'),
              trailing: Wrap(spacing: 4, children: [
                IconButton(
                    tooltip: 'Reject',
                    onPressed: () => _settle(p, 'REJECTED'),
                    icon: const Icon(Icons.close_rounded, color: Colors.red)),
                IconButton(
                    tooltip: 'Mark paid',
                    onPressed: () => _settle(p, 'PAID'),
                    icon: const Icon(Icons.check_circle_rounded,
                        color: Colors.green)),
              ]),
            ),
          ),
      ]),
    );
  }
}
