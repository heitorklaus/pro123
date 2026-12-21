import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Popup exclusiva do Administrador da Conta para conectar o WhatsApp da Empresa via QR Code (Evolution API)
///
/// Com [userId], conecta o WhatsApp pessoal do usuário (ex.: vendedor que envia o
/// relatório diário das usinas). O estado fica em users/{uid} em vez de companies/{id}.
/// Com [reportNumber], conecta o número exclusivo dos relatórios das usinas
/// (estado em report_whatsapp/{companyId}).
class CompanyWhatsappConnectDialog extends StatefulWidget {
  final String companyId;
  final String? userId;
  final bool reportNumber;
  final String? title;
  final String? subtitle;
  final String? connectedText;
  final String? disconnectedText;

  const CompanyWhatsappConnectDialog({
    super.key,
    required this.companyId,
    this.userId,
    this.reportNumber = false,
    this.title,
    this.subtitle,
    this.connectedText,
    this.disconnectedText,
  });

  static Future<void> show(
    BuildContext context, {
    required String companyId,
    String? userId,
    bool reportNumber = false,
    String? title,
    String? subtitle,
    String? connectedText,
    String? disconnectedText,
  }) {
    return showDialog(
      context: context,
      builder: (_) => CompanyWhatsappConnectDialog(
        companyId: companyId,
        userId: userId,
        reportNumber: reportNumber,
        title: title,
        subtitle: subtitle,
        connectedText: connectedText,
        disconnectedText: disconnectedText,
      ),
    );
  }

  @override
  State<CompanyWhatsappConnectDialog> createState() =>
      _CompanyWhatsappConnectDialogState();
}

class _CompanyWhatsappConnectDialogState
    extends State<CompanyWhatsappConnectDialog> {
  bool _isSendingAction = false;

  Future<void> _sendQueueAction(String action) async {
    setState(() => _isSendingAction = true);
    try {
      await FirebaseFirestore.instance
          .collection('whatsapp_connect_queue')
          .doc(widget.userId != null
              ? 'user_${widget.userId}'
              : (widget.reportNumber ? 'report_${widget.companyId}' : widget.companyId))
          .set({
        'companyId': widget.companyId,
        if (widget.userId != null) 'userId': widget.userId,
        if (widget.userId == null && widget.reportNumber) 'kind': 'report',
        'action': action,
        'status': 'pending',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao solicitar ação ao bot: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSendingAction = false);
      }
    }
  }

  Uint8List? _decodeQr(String? rawBase64) {
    if (rawBase64 == null || rawBase64.isEmpty) return null;
    try {
      final clean = rawBase64.contains(',')
          ? rawBase64.split(',').last
          : rawBase64;
      return base64Decode(clean);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.qr_code_2_rounded,
                color: Color(0xFF10B981), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title ?? 'WhatsApp da Conta (Cotações)',
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  widget.subtitle ?? 'Somente o Administrador pode vincular o aparelho',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF94A3B8),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 430,
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection(widget.userId != null
                  ? 'users'
                  : (widget.reportNumber ? 'report_whatsapp' : 'companies'))
              .doc(widget.userId ?? widget.companyId)
              .snapshots(),
          builder: (context, snapshot) {
            final data = snapshot.data?.data() ?? {};
            final status = (data['whatsappStatus'] as String?) ?? 'disconnected';
            final qrBytes = _decodeQr(data['whatsappQrBase64'] as String?);
            final instanceName = (data['whatsappInstanceName'] as String?) ?? '';

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (status == 'open') ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF064E3B).withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.check_circle_rounded,
                            color: Color(0xFF10B981), size: 48),
                        const SizedBox(height: 10),
                        Text(
                          'WhatsApp Conectado!',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.connectedText ?? 'Todas as cotações solicitadas para fornecedores serão enviadas diretamente pelo número conectado desta empresa.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            color: const Color(0xFFA7F3D0),
                            fontSize: 12,
                          ),
                        ),
                        if (instanceName.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Instância: $instanceName',
                            style: GoogleFonts.inter(
                              color: const Color(0xFF6EE7B7),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isSendingAction
                              ? null
                              : () => _sendQueueAction('status'),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Verificar'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF38BDF8),
                            side: const BorderSide(color: Color(0xFF334155)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isSendingAction
                              ? null
                              : () => _sendQueueAction('disconnect'),
                          icon: const Icon(Icons.link_off_rounded, size: 16),
                          label: const Text('Desconectar'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFEF4444),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else if (status == 'qrcode' && qrBytes != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Image.memory(
                      qrBytes,
                      width: 230,
                      height: 230,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '1. Abra o WhatsApp no celular da empresa\n'
                    '2. Toque em Aparelhos conectados → Conectar aparelho\n'
                    '3. Aponte a câmera para este QR Code',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      color: const Color(0xFFCBD5E1),
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: _isSendingAction
                        ? null
                        : () => _sendQueueAction('connect'),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Gerar novo QR Code'),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.phonelink_setup_rounded,
                            color: Color(0xFF38BDF8), size: 42),
                        const SizedBox(height: 10),
                        Text(
                          status == 'error'
                              ? 'Falha ao gerar QR Code. Verifique se o mavis-bot está online e tente novamente.'
                              : (widget.disconnectedText ?? 'Conecte o WhatsApp da sua empresa para que os pedidos de cotação saiam pelo seu número oficial (e não pelo número do bot).'),
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            color: const Color(0xFFCBD5E1),
                            fontSize: 12.5,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isSendingAction
                          ? null
                          : () => _sendQueueAction('connect'),
                      icon: _isSendingAction
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.qr_code_rounded, size: 18),
                      label: Text(
                        _isSendingAction
                            ? 'Solicitando QR Code...'
                            : 'Gerar QR Code para Conectar',
                        style: GoogleFonts.inter(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Fechar',
            style: GoogleFonts.inter(
              color: const Color(0xFF94A3B8),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
