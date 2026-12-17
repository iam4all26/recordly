import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// All of this person's duties for the current term, from the duty roster the admin set.
class MyDutiesScreen extends ConsumerStatefulWidget {
  const MyDutiesScreen({super.key});

  @override
  ConsumerState<MyDutiesScreen> createState() => _MyDutiesScreenState();
}

class _MyDutiesScreenState extends ConsumerState<MyDutiesScreen> {
  Map<String, dynamic> _d = {};
  bool _loading = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await _ctrl.cachedGet('me/duty') as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Widget _header(BuildContext context) {
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
      curve: 24,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Material(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('My duties', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text(
                  _d['term'] == null ? 'Your duty roster for the term' : '${_d['term']}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final all = ((_d['all'] as List?) ?? const []).whereType<Map>().toList();
    return Scaffold(
      body: Column(children: [
        _header(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                if (_loading)
                  const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
                else if (_error != null)
                  ErrorBox(_error!)
                else if (all.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Center(child: Text('You have no duties assigned for this term.')),
                  )
                else
                  for (final p in all)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: p['current'] == true ? cs.primary : Colors.transparent, width: 1.4),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          ColorTile(
                            Icons.assignment_ind_outlined,
                            color: p['current'] == true ? cs.primary : (p['past'] == true ? cs.outline : cs.tertiary),
                            size: 40,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text('${p['label']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                                if (p['current'] == true)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                                    child: Text('Now', style: TextStyle(color: cs.primary, fontSize: 12, fontWeight: FontWeight.w700)),
                                  )
                                else if (p['past'] == true)
                                  Text('Done', style: t.labelSmall?.copyWith(color: cs.outline)),
                              ]),
                              Text('${p['range']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                              const SizedBox(height: 6),
                              Text(((p['duties'] as List?) ?? const []).join(', '), style: const TextStyle(fontWeight: FontWeight.w600)),
                            ]),
                          ),
                        ]),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}
