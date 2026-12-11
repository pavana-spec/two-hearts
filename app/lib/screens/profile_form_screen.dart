import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/photo_source.dart';
import '../widgets/avatar.dart';

const kOccupations = [
  'Software Engineer',
  'Doctor',
  'Teacher',
  'Business Owner',
  'Government Employee',
  'Chartered Accountant',
  'Lawyer',
  'Nurse',
  'Bank Employee',
  'Engineer',
  'Farmer',
  'Professor',
  'Architect',
  'Pharmacist',
  'Police / Defence',
  'Self-employed',
  'Not working',
];

/// Sign-up details: name, gender, date of birth, caste, occupation, family description and photo.
class ProfileFormScreen extends StatefulWidget {
  final bool isSignUp;
  const ProfileFormScreen({super.key, required this.isSignUp});

  @override
  State<ProfileFormScreen> createState() => _ProfileFormScreenState();
}

class _ProfileFormScreenState extends State<ProfileFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _caste = TextEditingController();
  final _subCaste = TextEditingController();
  final _occupation = TextEditingController();
  final _education = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _height = TextEditingController();
  final _family = TextEditingController();
  final _about = TextEditingController();
  String? _gender;
  DateTime? _dob;
  bool _busy = false;
  Map<String, String> _serverErrors = {};
  MatchOptions? _options;
  final Set<String> _interests = {};
  final Map<String, String> _vibe = {};
  final Map<String, Set<String>> _prefs = {}; // ideal partner: nothing picked = any

  @override
  void initState() {
    super.initState();
    final p = context.read<Session>().me?.profile;
    if (p != null) {
      _name.text = p.fullName;
      _gender = p.gender;
      _dob = DateTime.parse(p.dateOfBirth);
      _caste.text = p.caste;
      _subCaste.text = p.subCaste ?? '';
      _occupation.text = p.occupation;
      _education.text = p.education ?? '';
      _city.text = p.city;
      _state.text = p.state ?? '';
      _height.text = p.heightCm?.toString() ?? '';
      _family.text = p.familyDescription;
      _about.text = p.about ?? '';
      _interests.addAll(p.interests);
      if (p.vibe != null) _vibe.addAll(p.vibe!);
      p.partnerPrefs.forEach((k, v) => _prefs[k] = v.toSet());
    }
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final o = await context.read<Session>().api.matchOptions();
      if (mounted) setState(() => _options = o);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(now.year - 80),
      lastDate: DateTime(now.year - 18, now.month, now.day),
      helpText: 'Date of birth',
    );
    if (picked != null) setState(() => _dob = picked);
  }

  Future<void> _save() async {
    setState(() => _serverErrors = {});
    if (!_form.currentState!.validate()) return;
    if (_gender == null || _dob == null) {
      showError(context, 'Please choose gender and date of birth');
      return;
    }
    if (_interests.length < 3) {
      showError(context, 'Pick at least 3 interests');
      return;
    }
    final unanswered = _options?.vibeQuestions
            .where((q) => !_vibe.containsKey(q.id))
            .toList() ??
        [];
    if (_options == null || unanswered.isNotEmpty) {
      showError(
          context,
          unanswered.isEmpty
              ? 'Loading questions, try again'
              : 'Please answer: ${unanswered.first.question}');
      return;
    }
    setState(() => _busy = true);
    final session = context.read<Session>();
    try {
      final me = await session.api.saveProfile({
        'fullName': _name.text,
        'gender': _gender,
        'dateOfBirth': DateFormat('yyyy-MM-dd').format(_dob!),
        'caste': _caste.text,
        'subCaste': _subCaste.text,
        'occupation': _occupation.text,
        'education': _education.text,
        'city': _city.text,
        'state': _state.text,
        'heightCm': _height.text.isEmpty ? null : int.tryParse(_height.text),
        'familyDescription': _family.text,
        'about': _about.text,
        'interests': _interests.toList(),
        'vibe': _vibe,
        'partnerPrefs': {for (final e in _prefs.entries) e.key: e.value.toList()},
      });
      session.setMe(me);
      if (!mounted) return;
      if (!widget.isSignUp) {
        showInfo(context, 'Profile saved');
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      setState(() => _serverErrors = e.fields);
      _form.currentState!.validate();
      if (mounted) showError(context, e.fields['dateOfBirth'] ?? e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhoto() async {
    final session = context.read<Session>();
    final file = await pickPhoto(context, title: 'Profile picture');
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final me =
          await session.api.uploadPhoto(await file.readAsBytes(), file.name);
      session.setMe(me);
      if (mounted) showInfo(context, 'Photo updated');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _dec(String label, String field, {String? hint}) =>
      InputDecoration(
          labelText: label, hintText: hint, errorText: _serverErrors[field]);

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    final hasProfile = me?.profileComplete == true;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSignUp ? 'Create your profile' : 'Edit profile'),
        actions: [
          if (widget.isSignUp)
            IconButton(
                icon: const Icon(Icons.logout),
                tooltip: 'Log out',
                onPressed: context.read<Session>().logout),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (hasProfile) ...[
                  Center(
                    child: Stack(
                      children: [
                        Avatar(
                            url: me!.profile!.photoUrl,
                            name: me.profile!.fullName,
                            radius: 52),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: IconButton.filled(
                            icon: const Icon(Icons.camera_alt, size: 18),
                            tooltip: 'Change photo',
                            onPressed: _busy ? null : _pickPhoto,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                _section('Basic details'),
                TextFormField(
                    controller: _name,
                    decoration: _dec('Full name', 'fullName'),
                    validator: _required),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                        value: 'MALE',
                        label: Text('Male'),
                        icon: Icon(Icons.male)),
                    ButtonSegment(
                        value: 'FEMALE',
                        label: Text('Female'),
                        icon: Icon(Icons.female)),
                  ],
                  selected: {if (_gender != null) _gender!},
                  emptySelectionAllowed: true,
                  onSelectionChanged: (s) =>
                      setState(() => _gender = s.isEmpty ? null : s.first),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _pickDob,
                  child: InputDecorator(
                    decoration: _dec('Date of birth', 'dateOfBirth')
                        .copyWith(suffixIcon: const Icon(Icons.calendar_month)),
                    child: Text(_dob == null
                        ? 'Choose date'
                        : DateFormat('d MMM yyyy').format(_dob!)),
                  ),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                      child: TextFormField(
                          controller: _caste,
                          decoration: _dec('Caste', 'caste'),
                          validator: _required)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: TextFormField(
                          controller: _subCaste,
                          decoration:
                              _dec('Sub-caste (optional)', 'subCaste'))),
                ]),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _height,
                  keyboardType: TextInputType.number,
                  decoration: _dec('Height in cm (optional)', 'heightCm'),
                ),
                _section('Work and education'),
                Autocomplete<String>(
                  initialValue: TextEditingValue(text: _occupation.text),
                  optionsBuilder: (v) => kOccupations.where(
                      (o) => o.toLowerCase().contains(v.text.toLowerCase())),
                  onSelected: (v) => _occupation.text = v,
                  fieldViewBuilder: (context, ctrl, focus, onSubmit) {
                    return TextFormField(
                      controller: ctrl,
                      focusNode: focus,
                      onChanged: (v) => _occupation.text = v,
                      decoration: _dec('Work / occupation', 'occupation',
                          hint: 'e.g. Software Engineer'),
                      validator: _required,
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _education,
                    decoration: _dec('Education (optional)', 'education')),
                _section('Location'),
                Row(children: [
                  Expanded(
                      child: TextFormField(
                          controller: _city,
                          decoration: _dec('City', 'city'),
                          validator: _required)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: TextFormField(
                          controller: _state,
                          decoration: _dec('State (optional)', 'state'))),
                ]),
                _section('Family'),
                TextFormField(
                  controller: _family,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
                  decoration: _dec('Family description', 'familyDescription',
                      hint:
                          "Parents' work, brothers and sisters, family type and values"),
                  validator: _required,
                ),
                TextFormField(
                  controller: _about,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 1000,
                  decoration: _dec('About me (optional)', 'about'),
                ),
                ..._vibeSection(),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: Text(_busy
                      ? 'Saving…'
                      : (widget.isSignUp ? 'Create profile' : 'Save changes')),
                ),
                if (widget.isSignUp)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                        'You can add a photo after creating your profile.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Interests (3–10) and the vibe questions, used for vibe matching.
  List<Widget> _vibeSection() {
    final o = _options;
    if (o == null) {
      return [
        _section('Your interests and vibe'),
        const Center(child: CircularProgressIndicator())
      ];
    }
    return [
      _section('Your interests'),
      Text('Pick 3 to 10 · ${_interests.length} selected',
          style: TextStyle(
              color: _interests.length < 3 ? kRose : Colors.black54,
              fontSize: 13)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final i in o.interests)
          FilterChip(
            label: Text(i),
            selected: _interests.contains(i),
            onSelected: (on) => setState(() {
              if (on && _interests.length >= 10) {
                showError(context, 'You can pick up to 10');
                return;
              }
              on ? _interests.add(i) : _interests.remove(i);
            }),
          ),
      ]),
      _section('Your vibe'),
      const Text(
          'Quick questions so we can show how well you match with others.',
          style: TextStyle(color: Colors.black54, fontSize: 13)),
      for (final q in o.vibeQuestions.where((q) => q.group != 'lifestyle')) ..._oneAnswer(q),
      _section('Your lifestyle'),
      const Text('Shown on your profile so people know what you are like.',
          style: TextStyle(color: Colors.black54, fontSize: 13)),
      for (final q in o.vibeQuestions.where((q) => q.group == 'lifestyle')) ..._oneAnswer(q),
      if (o.partnerQuestions.isNotEmpty) ...[
        _section(_gender == 'FEMALE'
            ? 'Your ideal man'
            : _gender == 'MALE'
                ? 'Your ideal woman'
                : 'Your ideal partner'),
        const Text(
            'Pick everything you like. Leave a row empty if anything is fine. '
            'This stays private: we use it to show "Your type" and sort Discover.',
            style: TextStyle(color: Colors.black54, fontSize: 13)),
        for (final q in o.partnerQuestions) ...[
          const SizedBox(height: 14),
          Row(children: [
            Text(q.question, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            if ((_prefs[q.id] ?? {}).isEmpty)
              const Text('Any', style: TextStyle(color: Colors.black45, fontSize: 12)),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in q.options)
              FilterChip(
                label: Text(a),
                selected: (_prefs[q.id] ?? {}).contains(a),
                onSelected: (on) => setState(() {
                  final set = _prefs.putIfAbsent(q.id, () => <String>{});
                  on ? set.add(a) : set.remove(a);
                }),
              ),
          ]),
        ],
      ],
    ];
  }

  List<Widget> _oneAnswer(VibeQuestion q) => [
        const SizedBox(height: 14),
        Text(q.question, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in q.options)
            ChoiceChip(
              label: Text(a),
              selected: _vibe[q.id] == a,
              onSelected: (_) => setState(() => _vibe[q.id] = a),
            ),
        ]),
      ];

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Text(title,
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold, color: kRose)),
      );
}
