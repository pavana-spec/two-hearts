import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/profile_card.dart';
import 'profile_detail_screen.dart';
import 'profile_form_screen.dart';
import 'wallet_screen.dart';

/// Home page: search by occupation, quick occupation chips, and more filters.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _filters = SearchFilters();
  final _occupationCtrl = TextEditingController();
  final _scroll = ScrollController();
  List<Profile> _results = [];
  List<String> _occupations = [];
  int _total = 0;
  int _page = 1;
  bool _loading = false;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search();
    _loadOccupations();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300 &&
          !_loading &&
          _results.length < _total) {
        _search(more: true);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadOccupations() async {
    try {
      final list = await context
          .read<Session>()
          .api
          .occupations(gender: _filters.gender);
      if (mounted) setState(() => _occupations = list);
    } catch (_) {}
  }

  Future<void> _search({bool more = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = more ? _page + 1 : 1;
      final r = await context
          .read<Session>()
          .api
          .searchProfiles(_filters, page: page);
      if (!mounted) return;
      setState(() {
        _page = page;
        _total = r.total;
        _results = more ? [..._results, ...r.results] : r.results;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onOccupationTyped(String v) {
    _filters.occupation = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _search);
  }

  void _chooseOccupation(String o) {
    final same = _filters.occupation.toLowerCase() == o.toLowerCase();
    _occupationCtrl.text = same ? '' : o;
    _filters.occupation = same ? '' : o;
    _search();
  }

  Future<void> _openFilters() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(filters: _filters),
    );
    if (changed == true) {
      _search();
      _loadOccupations();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppConfig.appName), actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ActionChip(
            avatar: const Icon(Icons.monetization_on, color: kCoin, size: 20),
            label: Text('${context.watch<Session>().me?.coinBalance ?? 0}'),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const WalletScreen())),
          ),
        ),
      ]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _occupationCtrl,
                      onChanged: _onOccupationTyped,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search by occupation, e.g. Doctor',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Badge(
                    isLabelVisible: _filters.activeCount > 0,
                    label: Text('${_filters.activeCount}'),
                    child: IconButton.filledTonal(
                      icon: const Icon(Icons.tune),
                      tooltip: 'More filters',
                      onPressed: _openFilters,
                    ),
                  ),
                ]),
              ),
              if (_occupations.isNotEmpty)
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final o in _occupations)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(o),
                            selected: _filters.occupation.toLowerCase() ==
                                o.toLowerCase(),
                            onSelected: (_) => _chooseOccupation(o),
                          ),
                        ),
                    ],
                  ),
                ),
              if ((context.watch<Session>().me?.profile?.interests.length ??
                      0) <
                  3)
                _addVibeBanner(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(children: [
                  Text(
                      _loading && _results.isEmpty
                          ? 'Searching…'
                          : '$_total profiles found',
                      style: const TextStyle(color: Colors.black54)),
                ]),
              ),
              Expanded(child: _buildList()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList() {
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center),
          TextButton(onPressed: _search, child: const Text('Try again')),
        ]),
      );
    }
    if (!_loading && _results.isEmpty) {
      return const Center(
          child: Text(
              'No profiles match. Try another occupation or fewer filters.'));
    }
    return RefreshIndicator(
      onRefresh: _search,
      child: ListView.separated(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: _results.length + (_loading ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          if (i >= _results.length) {
            return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()));
          }
          final p = _results[i];
          return ProfileCard(
            profile: p,
            trailing: p.match?.available == true
                ? MatchBadge(match: p.match!)
                : const Icon(Icons.chevron_right, color: kRose),
            onTap: () => _open(p),
          );
        },
      ),
    );
  }
}

extension on _SearchScreenState {
  /// Opens a profile; afterwards refreshes that card (e.g. a newly unlocked match %).
  Future<void> _open(Profile p) async {
    final api = context.read<Session>().api;
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ProfileDetailScreen(userId: p.userId, preview: p)));
    try {
      final fresh = await api.getProfile(p.userId);
      if (!mounted) return;
      // ignore: invalid_use_of_protected_member
      setState(() => _results = [
            for (final r in _results) r.userId == p.userId ? fresh : r
          ]);
    } catch (_) {}
  }

  Widget _addVibeBanner() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Material(
          color: kRose.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          child: ListTile(
            leading: const Icon(Icons.auto_awesome, color: kRose),
            title: const Text('Find your vibe match',
                style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text(
                'Add your interests and vibe to see match % with others'),
            trailing: const Icon(Icons.chevron_right, color: kRose),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(
                    builder: (_) => const ProfileFormScreen(isSignUp: false)))
                .then((_) => _search()),
          ),
        ),
      );
}

class _FilterSheet extends StatefulWidget {
  final SearchFilters filters;
  const _FilterSheet({required this.filters});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final _caste = TextEditingController(text: widget.filters.caste);
  late final _city = TextEditingController(text: widget.filters.city);
  late String _gender = widget.filters.gender;
  late RangeValues _ages = RangeValues(
    (widget.filters.minAge ?? 18).toDouble(),
    (widget.filters.maxAge ?? 60).toDouble(),
  );

  void _apply() {
    final f = widget.filters
      ..caste = _caste.text
      ..city = _city.text
      ..gender = _gender
      ..minAge = _ages.start.round() == 18 ? null : _ages.start.round()
      ..maxAge = _ages.end.round() == 60 ? null : _ages.end.round();
    Navigator.of(context).pop(f.activeCount >= 0);
  }

  void _clear() {
    widget.filters
      ..caste = ''
      ..city = ''
      ..gender = ''
      ..minAge = null
      ..maxAge = null;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Filters',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          TextField(
              controller: _caste,
              decoration: const InputDecoration(labelText: 'Caste')),
          const SizedBox(height: 12),
          TextField(
              controller: _city,
              decoration: const InputDecoration(labelText: 'City')),
          const SizedBox(height: 16),
          const Text('Show'),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '', label: Text('Matches')),
              ButtonSegment(value: 'FEMALE', label: Text('Brides')),
              ButtonSegment(value: 'MALE', label: Text('Grooms')),
            ],
            selected: {_gender},
            onSelectionChanged: (s) => setState(() => _gender = s.first),
          ),
          const SizedBox(height: 16),
          Text(
              'Age: ${_ages.start.round()} – ${_ages.end.round()}${_ages.end.round() == 60 ? '+' : ''}'),
          RangeSlider(
            values: _ages,
            min: 18,
            max: 60,
            divisions: 42,
            labels:
                RangeLabels('${_ages.start.round()}', '${_ages.end.round()}'),
            onChanged: (v) => setState(() => _ages = v),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: OutlinedButton(
                    onPressed: _clear, child: const Text('Clear all'))),
            const SizedBox(width: 12),
            Expanded(
                child: FilledButton(
                    onPressed: _apply, child: const Text('Apply'))),
          ]),
        ],
      ),
    );
  }
}
