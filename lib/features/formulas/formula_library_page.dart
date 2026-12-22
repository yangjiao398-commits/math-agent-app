import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';
import '../question/katex_webview.dart';

class FormulaLibraryPage extends StatefulWidget {
  const FormulaLibraryPage({super.key});

  @override
  State<FormulaLibraryPage> createState() => _FormulaLibraryPageState();
}

class _FormulaLibraryPageState extends State<FormulaLibraryPage> {
  bool loading = true;
  String? error;
  String status = '正在读取公式库…';
  List<dynamic> semesters = [];
  List<dynamic> categories = [];
  List<dynamic> formulas = [];
  String semester = '';
  String category = '';
  String? cssUrl;

  @override
  void initState() {
    super.initState();
    _loadSemesters();
  }

  Future<void> _loadSemesters() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await context.read<ApiClient>().get('/api/app/formulas/semesters');
      cssUrl = data['katex'] is Map ? (data['katex'] as Map)['css_url'] as String? : cssUrl;
      semesters = data['semesters'] as List? ?? [];
      if (semesters.isNotEmpty) {
        semester = '${(semesters.first as Map)['semester'] ?? ''}';
        await _loadCategories();
      } else {
        status = '公式库还是空的。';
      }
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _loadCategories() async {
    final api = context.read<ApiClient>();
    final query = semester.isEmpty ? '' : '?semester=${Uri.encodeQueryComponent(semester)}';
    final data = await api.get('/api/app/formulas/categories$query');
    categories = data['categories'] as List? ?? [];
    category = '';
    await _loadFormulas();
  }

  Future<void> _loadFormulas() async {
    final api = context.read<ApiClient>();
    final params = <String, String>{};
    if (semester.isNotEmpty) params['semester'] = semester;
    if (category.isNotEmpty) params['category'] = category;
    final query = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    final data = await api.get('/api/app/formulas$query');
    cssUrl = data['katex'] is Map ? (data['katex'] as Map)['css_url'] as String? : cssUrl;
    formulas = data['formulas'] as List? ?? [];
    status = '$semester · ${category.isEmpty ? '全部知识范畴' : category} · 共 ${formulas.length} 条公式';
  }

  Widget _math(String latex) {
    final value = latex.trim();
    if (value.isEmpty) return const SizedBox.shrink();
    final source = value.startsWith(r'$$') || value.startsWith(r'$') ? value : '\$\$$value\$\$';
    return KatexWebView(markdown: source, cssUrl: cssUrl, minHeight: 48);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('公式库')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text('按学期和知识范畴查看高中数学公式。', style: TextStyle(color: AppTheme.muted, height: 1.5)),
                const SizedBox(height: 8),
                Text(error ?? status, style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger)),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('选择学期', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: semesters.map((raw) {
                          final item = (raw as Map).cast<String, dynamic>();
                          final name = '${item['semester'] ?? ''}';
                          return ChoiceChip(
                            label: Text('$name（${item['count'] ?? 0}）'),
                            selected: semester == name,
                            onSelected: (_) async {
                              setState(() {
                                semester = name;
                                loading = true;
                              });
                              try {
                                await _loadCategories();
                              } catch (e) {
                                error = e.toString();
                              } finally {
                                if (mounted) setState(() => loading = false);
                              }
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('选择知识范畴', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('全部知识范畴'),
                            selected: category.isEmpty,
                            onSelected: (_) async {
                              setState(() {
                                category = '';
                                loading = true;
                              });
                              try {
                                await _loadFormulas();
                              } catch (e) {
                                error = e.toString();
                              } finally {
                                if (mounted) setState(() => loading = false);
                              }
                            },
                          ),
                          ...categories.map((raw) {
                            final item = (raw as Map).cast<String, dynamic>();
                            final name = '${item['category'] ?? ''}';
                            return ChoiceChip(
                              label: Text('$name（${item['count'] ?? 0}）'),
                              selected: category == name,
                              onSelected: (_) async {
                                setState(() {
                                  category = name;
                                  loading = true;
                                });
                                try {
                                  await _loadFormulas();
                                } catch (e) {
                                  error = e.toString();
                                } finally {
                                  if (mounted) setState(() => loading = false);
                                }
                              },
                            );
                          }),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ...formulas.map((raw) {
                  final item = (raw as Map).cast<String, dynamic>();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${item['major_category'] ?? ''}', style: const TextStyle(color: AppTheme.success, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text('${item['knowledge_code'] ?? ''}  ${item['knowledge_description'] ?? item['minor_category'] ?? ''}', style: const TextStyle(color: AppTheme.muted)),
                          const SizedBox(height: 6),
                          Text('${item['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          _math('${item['formula_latex'] ?? ''}'),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
