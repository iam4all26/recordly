import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/data.dart';
import '../core/session.dart';
import 'brand.dart';
import 'school_actions.dart';
import 'widgets.dart';

int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
const _red = Color(0xFFD33F3F);
const _amber = Color(0xFFE8890C);
const _green = Color(0xFF1E9E6A);

class AppVersionsScreen extends ConsumerStatefulWidget {
  const AppVersionsScreen({super.key});

  @override
  ConsumerState<AppVersionsScreen> createState() => _AppVersionsScreenState();
}

class _AppVersionsScreenState extends ConsumerState<AppVersionsScreen> {
  String _app = 'school';
  String _platform = 'android';

  Future<bool> _post(String path, Map<String, dynamic> body) async {
    try {
      final d = await ref.read(sessionProvider.notifier).call('POST', path, body: body);
      ref.invalidate(releasesProvider);
      if (mounted && d is Map && d['message'] != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(d['message'].toString())));
      return true;
    } on ApiException catch (e) {
      if (mounted) await showMessage(context, 'Not done', e.message);
      return false;
    }
  }

  Future<void> _form(Map<String, dynamic> meta, {Map<String, dynamic>? r}) async {
    final apps = Map<String, String>.from(meta['apps'] as Map);
    final platforms = Map<String, String>.from(meta['platforms'] as Map);
    final stores = Map<String, String>.from(meta['stores'] as Map);
    final version = TextEditingController(text: r?['version']?.toString() ?? '');
    final build = TextEditingController(text: r == null ? '' : '${r['build']}');
    final value = TextEditingController(text: r?['store_value']?.toString() ?? '');
    final title = TextEditingController(text: r?['title']?.toString() ?? '');
    final message = TextEditingController(text: r?['message']?.toString() ?? '');
    var app = r?['app']?.toString() ?? _app;
    var platform = r?['platform']?.toString() ?? _platform;
    var type = r?['type']?.toString() ?? 'optional';
    var store = r?['store']?.toString() ?? (platform == 'ios' ? 'app_store' : 'play_store');
    const hints = {'play_store': 'Package name, e.g. com.recordly.school (or the full Play Store link)', 'app_store': 'Numeric app ID (or the full App Store link)', 'custom': 'Full link starting with https://, e.g. a direct APK link'};
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(r == null ? 'Publish Update' : 'Edit Release', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: PickField<String>(label: 'App', value: app, options: apps, onChanged: (v) => set(() => app = v))),
              const SizedBox(width: 10),
              Expanded(child: PickField<String>(label: 'Platform', value: platform, options: platforms, onChanged: (v) => set(() => platform = v))),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: version, decoration: const InputDecoration(labelText: 'Version name', hintText: '1.4.0'))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: build, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Build number', hintText: '42', helperText: 'Number after the +'))),
            ]),
            const SizedBox(height: 14),
            const Text('Update type', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: 'optional', label: Text('Optional')), ButtonSegment(value: 'force', label: Text('Force update'))],
              selected: {type},
              onSelectionChanged: (s) => set(() => type = s.first),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(type == 'force' ? 'Every school and user on a lower build is blocked until they update.' : 'Users on a lower build see an Update / Later prompt.', style: TextStyle(fontSize: 12, color: type == 'force' ? _red : null)),
            ),
            const SizedBox(height: 14),
            PickField<String>(label: 'Download from', value: store, options: stores, onChanged: (v) => set(() => store = v)),
            const SizedBox(height: 12),
            TextField(controller: value, keyboardType: TextInputType.url, decoration: InputDecoration(labelText: store == 'custom' ? 'Custom link' : 'Store details', helperText: hints[store], helperMaxLines: 2)),
            const SizedBox(height: 12),
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Title (optional)', hintText: 'A new version is ready')),
            const SizedBox(height: 12),
            TextField(controller: message, maxLines: 3, maxLength: 600, decoration: const InputDecoration(labelText: 'What users see / what is new', alignLabelWithHint: true)),
            const SizedBox(height: 10),
            GradButton(
              label: r == null ? 'Publish' : 'Save Release',
              icon: Icons.system_update_alt,
              onPressed: () async {
                final b = int.tryParse(build.text.trim()) ?? 0;
                if (version.text.trim().isEmpty || b < 1 || value.text.trim().isEmpty) {
                  await showMessage(c, 'Check the details', 'Version name, build number and the store details are required.');
                  return;
                }
                if (type == 'force' && !await confirm(c, 'Force this update?', 'Every ${apps[app]} user on ${platforms[platform]} below build $b will be blocked until they update. This affects all schools.', 'Force update', color: _red)) return;
                if (c.mounted) Navigator.pop(c);
                await _post('releases/save', {'id': r?['id'] ?? 0, 'app': app, 'platform': platform, 'version': version.text.trim(), 'build': b, 'type': type, 'store': store, 'store_value': value.text.trim(), 'title': title.text.trim(), 'message': message.text.trim()});
              },
            ),
          ]),
        ),
      ),
    );
    for (final x in [version, build, value, title, message]) {
      x.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final data = ref.watch(releasesProvider);
    final meta = data.valueOrNull;
    return Scaffold(
      appBar: brandBar(context, back: true),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(releasesProvider);
          try {
            await ref.read(releasesProvider.future);
          } catch (_) {}
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const PageHeader(title: 'App Versions', subtitle: 'Control optional and forced app updates', icon: Icons.system_update_alt),
            const SizedBox(height: 14),
            data.when(
              loading: () => const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
              error: (e, _) => ErrorBox(e is ApiException ? e.message : 'Could not load releases.', onRetry: () => ref.invalidate(releasesProvider)),
              data: (d) {
                final apps = Map<String, String>.from(d['apps'] as Map);
                final platforms = Map<String, String>.from(d['platforms'] as Map);
                final stores = Map<String, String>.from(d['stores'] as Map);
                final rule = (d['rules'] as List).map((e) => Map<String, dynamic>.from(e as Map)).firstWhere((x) => x['app'] == _app && x['platform'] == _platform, orElse: () => {});
                final list = (d['releases'] as List).map((e) => Map<String, dynamic>.from(e as Map)).where((x) => x['app'] == _app && x['platform'] == _platform).toList();
                final latest = _i(rule['latest_build']);
                final force = _i(rule['force_below']);
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in apps.entries) ChoiceChip(label: Text(e.value), selected: _app == e.key, onSelected: (_) => setState(() => _app = e.key)),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (final e in platforms.entries) ChoiceChip(label: Text(e.value), selected: _platform == e.key, onSelected: (_) => setState(() => _platform = e.key)),
                  ]),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(gradient: kSaGradient, borderRadius: BorderRadius.circular(18)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${apps[_app]} - ${platforms[_platform]}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 4),
                      Text(latest == 0 ? 'No release published' : 'Latest: ${rule['latest_version']} (build $latest)', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text(
                        latest == 0
                            ? 'Apps are told they are up to date.'
                            : force > 0
                                ? (latest > force ? 'Builds below $force are forced to update. Builds $force to ${latest - 1} get an optional prompt.' : 'Builds below $force are forced to update.')
                                : 'Builds below $latest get an optional update prompt. No force rule is active.',
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  GradButton(label: 'Publish Update', icon: Icons.add, onPressed: meta == null ? null : () => _form(meta)),
                  const SectionTitle('Release history'),
                  if (list.isEmpty) Card(child: Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No releases for this app and platform yet.', style: TextStyle(color: cs.onSurfaceVariant))))),
                  for (final r in list)
                    Opacity(
                      opacity: r['active'] == true ? 1 : 0.55,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${r['version']}  (build ${r['build']})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                const SizedBox(height: 6),
                                Wrap(spacing: 6, runSpacing: 6, children: [
                                  StatusChip(r['type'] == 'force' ? 'Force' : 'Optional', r['type'] == 'force' ? _red : _amber),
                                  StatusChip(r['active'] == true ? 'Live' : 'Withdrawn', r['active'] == true ? _green : const Color(0xFF8A8FA3)),
                                  StatusChip(stores[r['store']] ?? r['store'].toString(), cs.primary),
                                ]),
                                if (r['message'].toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(r['message'].toString(), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                                Padding(padding: const EdgeInsets.only(top: 6), child: Text('Published ${fmtDate(r['created_at'].toString())}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
                              ]),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'edit') {
                                  await _form(d, r: r);
                                } else if (v == 'link') {
                                  await openLink(context, r['url'].toString());
                                } else if (v == 'toggle') {
                                  final on = r['active'] == true;
                                  if (await confirm(context, on ? 'Withdraw this release?' : 'Make this release live?', on ? 'Apps will no longer be told about it${r['type'] == 'force' ? ', and its force rule stops applying' : ''}.' : 'Apps will be told about it again.', on ? 'Withdraw' : 'Make live', color: on ? _red : null)) {
                                    await _post('releases/toggle', {'id': r['id']});
                                  }
                                } else if (await confirm(context, 'Delete release?', 'This permanently removes ${r['version']} (build ${r['build']}) from the history.', 'Delete', color: _red)) {
                                  await _post('releases/delete', {'id': r['id']});
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                const PopupMenuItem(value: 'link', child: Text('Test download link')),
                                PopupMenuItem(value: 'toggle', child: Text(r['active'] == true ? 'Withdraw' : 'Make live')),
                                const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: _red))),
                              ],
                            ),
                          ]),
                        ),
                      ),
                    ),
                ]);
              },
            ),
          ],
        ),
      ),
    );
  }
}
