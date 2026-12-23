import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../auth/data/face_login/face_login_service.dart';

const _blue = Color(0xFF2563EB);

TextStyle _t(BuildContext c, double size, FontWeight w, {Color? color}) =>
    GoogleFonts.inter(
      fontSize: size,
      fontWeight: w,
      color: color ??
          (Theme.of(c).brightness == Brightness.dark
              ? Colors.white
              : const Color(0xFF0F172A)),
    );

void _snack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      backgroundColor:
          error ? const Color(0xFFEF4444) : const Color(0xFF10B981),
      content: Text(msg.replaceAll('Exception: ', '')),
    ),
  );
}

/// Depois do login: "Quer entrar com o rosto da próxima vez?"
class FaceLoginOfferDialog {
  static bool _shownThisSession = false;

  static Future<void> maybeShow(BuildContext context, String uid) async {
    if (_shownThisSession) return;
    if (!await FaceLoginService.shouldOfferEnroll(uid)) return;
    if (!context.mounted) return;
    _shownThisSession = true;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.face_retouching_natural_rounded,
                color: _blue, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Entrar com o rosto?',
                  style: _t(ctx, 18, FontWeight.w800)),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(
            'Da próxima vez você entra no TAOS CRM só olhando para a câmera '
            '(ou com a digital), sem digitar senha.\n\n'
            'Seu rosto fica só neste aparelho — o TAOS não guarda foto.',
            style: _t(ctx, 14, FontWeight.w500,
                color: Theme.of(ctx).brightness == Brightness.dark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF475569)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await FaceLoginService.dismissOffer(uid);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Agora não'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _blue),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Ativar'),
            onPressed: () async {
              try {
                await FaceLoginService.enrollHere();
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  _snack(context,
                      'Pronto! Na próxima vez, use "Entrar com rosto".');
                }
              } catch (e) {
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) _snack(context, e.toString(), error: true);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Gerenciar: ativar neste aparelho e ver/remover aparelhos cadastrados.
class FaceLoginManageDialog extends StatefulWidget {
  final String uid;
  const FaceLoginManageDialog({super.key, required this.uid});

  static Future<void> show(BuildContext context, String uid) => showDialog(
        context: context,
        builder: (_) => FaceLoginManageDialog(uid: uid),
      );

  @override
  State<FaceLoginManageDialog> createState() => _FaceLoginManageDialogState();
}

class _FaceLoginManageDialogState extends State<FaceLoginManageDialog> {
  bool _loading = true;
  bool _busy = false;
  bool _supported = false;
  bool _enrolledHere = false;
  List<FaceLoginItem> _items = const [];
  String? _error;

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
      final supported = await FaceLoginService.isSupportedHere();
      final enrolled = await FaceLoginService.isEnrolledHere(widget.uid);
      List<FaceLoginItem> items = const [];
      try {
        items = await FaceLoginService.listMine();
      } catch (e) {
        _error = e.toString();
      }
      if (!mounted) return;
      setState(() {
        _supported = supported;
        _enrolledHere = enrolled;
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _run(Future<void> Function() action, String okMsg) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _snack(context, okMsg);
    } catch (e) {
      if (mounted) _snack(context, e.toString(), error: true);
    }
    if (mounted) setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final card = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final fmt = DateFormat('dd/MM/yyyy HH:mm');

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.face_retouching_natural_rounded,
                      color: _blue, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('Login por rosto',
                        style: _t(context, 18, FontWeight.w800)),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: muted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Use o rosto (Windows Hello, Face ID) ou a digital do aparelho para '
                'entrar sem senha. O rosto não sai do aparelho.',
                style: _t(context, 13, FontWeight.w500, color: muted),
              ),
              const SizedBox(height: 16),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _enrolledHere
                            ? Icons.verified_rounded
                            : (_supported
                                ? Icons.devices_rounded
                                : Icons.block_rounded),
                        color: _enrolledHere
                            ? const Color(0xFF10B981)
                            : (_supported ? _blue : const Color(0xFFF87171)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          !_supported
                              ? 'Este aparelho não tem rosto/digital disponível '
                                  '(no Windows, ative o Windows Hello).'
                              : _enrolledHere
                                  ? 'Ativado neste aparelho.'
                                  : 'Ainda não ativado neste aparelho.',
                          style: _t(context, 13.5, FontWeight.w600),
                        ),
                      ),
                      if (_supported)
                        _enrolledHere
                            ? TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _run(FaceLoginService.disableHere,
                                        'Desativado neste aparelho.'),
                                child: const Text('Desativar'),
                              )
                            : FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: _blue),
                                onPressed: _busy
                                    ? null
                                    : () => _run(
                                        () => FaceLoginService.enrollHere(),
                                        'Login por rosto ativado!'),
                                child: const Text('Ativar'),
                              ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'APARELHOS CADASTRADOS',
                  style: _t(context, 11, FontWeight.w700, color: muted),
                ),
                const SizedBox(height: 8),
                if (_error != null)
                  Text(_error!.replaceAll('Exception: ', ''),
                      style: _t(context, 12.5, FontWeight.w500,
                          color: const Color(0xFFF87171)))
                else if (_items.isEmpty)
                  Text('Nenhum aparelho ainda.',
                      style: _t(context, 12.5, FontWeight.w500, color: muted))
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final it in _items)
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.only(left: 12),
                            decoration: BoxDecoration(
                              color: card,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  it.kind == 'device'
                                      ? Icons.smartphone_rounded
                                      : Icons.laptop_rounded,
                                  size: 20,
                                  color: _blue,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(it.deviceName,
                                          style:
                                              _t(context, 13, FontWeight.w700)),
                                      Text(
                                        it.lastUsedAt != null
                                            ? 'Último uso: ${fmt.format(it.lastUsedAt!.toLocal())}'
                                            : (it.createdAt != null
                                                ? 'Cadastrado: ${fmt.format(it.createdAt!.toLocal())}'
                                                : ''),
                                        style: _t(
                                            context, 11.5, FontWeight.w500,
                                            color: muted),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remover',
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      color: Color(0xFFF87171)),
                                  onPressed: _busy
                                      ? null
                                      : () => _run(
                                          () => FaceLoginService.removeItem(it),
                                          'Aparelho removido.'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
