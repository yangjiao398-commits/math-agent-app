import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';

class WeeklyPage extends StatefulWidget {
  const WeeklyPage({super.key});

  @override
  State<WeeklyPage> createState() => _WeeklyPageState();
}

class _WeeklyPageState extends State<WeeklyPage> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? report;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      report = await context.read<ApiClient>().get('/api/app/weekly');
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _section(String title, List<dynamic> rows, String empty, String Function(Map<String, dynamic>) render) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            Text(empty, style: const TextStyle(color: AppTheme.muted))
          else
            ...rows.whereType<Map>().map((raw) {
              final item = raw.cast<String, dynamic>();
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(render(item), style: const TextStyle(height: 1.45)),
              );
            }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('家长周报')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text(
                  '每周只看三件事：公式还不稳的知识点、看完详解才会的题、已经重做通过的错题。',
                  style: TextStyle(color: AppTheme.muted, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  error ?? '${report?['from'] ?? ''} 至 ${report?['to'] ?? ''}。${((report?['summary'] as List?) ?? []).join('；')}',
                  style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger),
                ),
                const SizedBox(height: 12),
                _section(
                  '公式还不稳',
                  report?['weak_formulas'] as List? ?? [],
                  '本周没有公式不稳的记录。',
                  (item) => '${item['label'] ?? item['code']} · 默写不正确 ${item['incorrect'] ?? 0} 次',
                ),
                _section(
                  '看完详解才会',
                  report?['needed_solution'] as List? ?? [],
                  '本周没有需要看详解才会的题。',
                  (item) => '${item['knowledge_label'] ?? item['knowledge_code'] ?? '题目'} · 看了 ${item['hint_steps'] ?? 0} 步',
                ),
                _section(
                  '错题已重做通过',
                  report?['cleared_wrong'] as List? ?? [],
                  '本周还没有错题重做通过。',
                  (item) => '${item['knowledge_label'] ?? item['knowledge_code'] ?? '错题'} 已连续独立做对',
                ),
              ],
            ),
    );
  }
}
