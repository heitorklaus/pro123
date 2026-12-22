import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Atalhos da barra do topo, escolhidos por cada usuário.
/// Todo usuário começa sem nenhum atalho. Salvo em SharedPreferences,
/// com chave por usuário (mesmo mecanismo do tema).
abstract class TopShortcutsController {
  static const _key = 'mavis_crm_top_shortcuts';

  static final ValueNotifier<List<String>> idsNotifier =
      ValueNotifier<List<String>>(const []);

  static String? _uid;

  static Future<void> loadForUser(String uid) async {
    if (uid.isEmpty || _uid == uid) return;
    _uid = uid;
    try {
      final prefs = await SharedPreferences.getInstance();
      idsNotifier.value = prefs.getStringList('${_key}_$uid') ?? const [];
    } catch (_) {
      idsNotifier.value = const [];
    }
  }

  static Future<void> _save(List<String> ids) async {
    idsNotifier.value = List.unmodifiable(ids);
    if (_uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('${_key}_$_uid', ids);
    } catch (_) {}
  }

  static Future<void> add(String id) async {
    if (idsNotifier.value.contains(id)) return;
    await _save([...idsNotifier.value, id]);
  }

  static Future<void> remove(String id) =>
      _save(idsNotifier.value.where((e) => e != id).toList());

  static Future<void> move(int from, int to) async {
    final list = [...idsNotifier.value];
    if (from < 0 || from >= list.length) return;
    final item = list.removeAt(from);
    list.insert(to.clamp(0, list.length), item);
    await _save(list);
  }
}

/// Um atalho possível (ação rápida ou módulo do sistema).
class TopShortcutDef {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final bool isAction;
  final VoidCallback onTap;

  const TopShortcutDef({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    required this.isAction,
    required this.onTap,
  });
}

/// Caixa de busca longa, em azul translúcido com escrita azul clara.
class TopSearchBox extends StatelessWidget {
  final VoidCallback onTap;
  final double width;

  const TopSearchBox({super.key, required this.onTap, this.width = 340});

  @override
  Widget build(BuildContext context) {
    const light = Color(0xFF93C5FD);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF3B82F6).withValues(alpha: 0.18),
                const Color(0xFF0EA5E9).withValues(alpha: 0.08),
              ],
            ),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: const Color(0xFF60A5FA).withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, color: light, size: 17),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Buscar clientes, propostas, usinas...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: light.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'CTRL K',
                  style: GoogleFonts.inter(
                    color: light,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Janela para escolher os atalhos do topo.
class TopShortcutsDialog extends StatelessWidget {
  final List<TopShortcutDef> available;

  const TopShortcutsDialog({super.key, required this.available});

  static Future<void> show(BuildContext context, List<TopShortcutDef> defs) {
    return showDialog(
      context: context,
      builder: (_) => TopShortcutsDialog(available: defs),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final title = isDark ? Colors.white : const Color(0xFF0F172A);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final card = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final byId = {for (final d in available) d.id: d};

    TextStyle label() => GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: muted,
        );

    return Dialog(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
        child: ValueListenableBuilder<List<String>>(
          valueListenable: TopShortcutsController.idsNotifier,
          builder: (context, ids, _) {
            final chosen = ids.where(byId.containsKey).toList();
            final actions =
                available.where((d) => d.isAction && !ids.contains(d.id));
            final modules =
                available.where((d) => !d.isAction && !ids.contains(d.id));

            Widget addTile(TopShortcutDef d) => ActionChip(
                  avatar: Icon(d.icon, size: 17, color: d.color),
                  label: Text(d.label),
                  labelStyle: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: title,
                  ),
                  backgroundColor: card,
                  side: BorderSide(color: d.color.withValues(alpha: 0.35)),
                  onPressed: () => TopShortcutsController.add(d.id),
                );

            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.dashboard_customize_outlined,
                          color: Color(0xFF60A5FA)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Atalhos da barra do topo',
                          style: GoogleFonts.inter(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: title,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fechar',
                        icon: Icon(Icons.close_rounded, color: muted),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text('NO TOPO', style: label()),
                  const SizedBox(height: 8),
                  if (chosen.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: card,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Nenhum atalho ainda. Clique em um item abaixo para adicionar.',
                        style: GoogleFonts.inter(fontSize: 12.5, color: muted),
                      ),
                    )
                  else
                    for (var i = 0; i < chosen.length; i++)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.only(left: 12),
                        decoration: BoxDecoration(
                          color: card,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(byId[chosen[i]]!.icon,
                                size: 18, color: byId[chosen[i]]!.color),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                byId[chosen[i]]!.label,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: title,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Mover para a esquerda',
                              icon: Icon(Icons.arrow_upward_rounded,
                                  size: 18, color: muted),
                              onPressed: i == 0
                                  ? null
                                  : () => TopShortcutsController.move(
                                      ids.indexOf(chosen[i]),
                                      ids.indexOf(chosen[i - 1])),
                            ),
                            IconButton(
                              tooltip: 'Remover',
                              icon: const Icon(Icons.close_rounded,
                                  size: 18, color: Color(0xFFF87171)),
                              onPressed: () =>
                                  TopShortcutsController.remove(chosen[i]),
                            ),
                          ],
                        ),
                      ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('AÇÕES RÁPIDAS', style: label()),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final d in actions) addTile(d)],
                    ),
                  ],
                  if (modules.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('MÓDULOS DO SISTEMA', style: label()),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final d in modules) addTile(d)],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
