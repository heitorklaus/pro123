import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/services/pagarme_checkout_service.dart';
import '../../data/services/subscription_service.dart';

/// Modal oficial de Checkout Pagar.me v5 (PIX e Cartão de Crédito)
/// integrado para ativação real e imediata do plano após confirmação.
class PixCheckoutDialog extends StatefulWidget {
  final SubscriptionPlan plan;
  final double? customPriceBrl;
  final String? customPlanTitle;
  final String? tierId;
  final VoidCallback? onSuccess;

  const PixCheckoutDialog({
    super.key,
    required this.plan,
    this.customPriceBrl,
    this.customPlanTitle,
    this.tierId,
    this.onSuccess,
  });

  static Future<void> show(
    BuildContext context, {
    required SubscriptionPlan plan,
    double? customPriceBrl,
    String? customPlanTitle,
    String? tierId,
    VoidCallback? onSuccess,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PixCheckoutDialog(
        plan: plan,
        customPriceBrl: customPriceBrl,
        customPlanTitle: customPlanTitle,
        tierId: tierId,
        onSuccess: onSuccess,
      ),
    );
  }

  @override
  State<PixCheckoutDialog> createState() => _PixCheckoutDialogState();
}

class _PixCheckoutDialogState extends State<PixCheckoutDialog> {
  int _selectedMethod = 0; // 0 = PIX, 1 = Cartão de Crédito

  double get _effectivePrice => widget.customPriceBrl ?? widget.plan.price;
  String get _effectiveTitle => widget.customPlanTitle ?? widget.plan.title;
  String get _effectivePriceFormatted =>
      'R\$ ${_effectivePrice.toStringAsFixed(2).replaceAll('.', ',')}';

  // Estado PIX
  int _secondsRemaining = 900;
  Timer? _countdownTimer;
  Timer? _pollTimer;
  bool _isLoadingPix = true;
  bool _isCheckingPix = false;
  bool _copied = false;
  String? _pixError;
  PagarmePixOrderResult? _pixOrder;

  // Configuração rápida de URL do microserviço caso ainda não esteja salva
  bool _showApiConfig = false;
  final _apiUrlController = TextEditingController();
  bool _savingApiUrl = false;
  bool _needsDocumentForPix = false;
  final _pixNameController = TextEditingController();
  final _pixDocController = TextEditingController();
  final _pixPhoneController = TextEditingController();

  // Estado Cartão de Crédito
  final _cardFormKey = GlobalKey<FormState>();
  final _holderController = TextEditingController();
  final _numberController = TextEditingController();
  final _expiryController = TextEditingController();
  final _cvvController = TextEditingController();
  final _docController = TextEditingController();
  int _installments = 1;
  bool _isPayingCard = false;
  String? _cardError;

  @override
  void initState() {
    super.initState();
    _initPixOrder();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    _apiUrlController.dispose();
    _pixNameController.dispose();
    _pixDocController.dispose();
    _pixPhoneController.dispose();
    _holderController.dispose();
    _numberController.dispose();
    _expiryController.dispose();
    _cvvController.dispose();
    _docController.dispose();
    super.dispose();
  }

  Future<void> _initPixOrder({
    String? overrideName,
    String? overrideDocument,
    String? overridePhone,
  }) async {
    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _isLoadingPix = true;
      _pixError = null;
      _pixOrder = null;
      _needsDocumentForPix = false;
    });

    try {
      var nameToUse = (overrideName ?? _pixNameController.text).trim();
      var docToUse = (overrideDocument ?? _pixDocController.text)
          .replaceAll(RegExp(r'\D'), '');
      var phoneToUse = (overridePhone ?? _pixPhoneController.text)
          .replaceAll(RegExp(r'\D'), '');

      if (nameToUse.isEmpty || docToUse.isEmpty || phoneToUse.isEmpty) {
        final profile = await PagarmeCheckoutService.getSavedCustomerProfile();
        if (nameToUse.isEmpty && profile.name != 'Cliente TAOS CRM') {
          nameToUse = profile.name;
        }
        if (docToUse.isEmpty) {
          docToUse = profile.document.replaceAll(RegExp(r'\D'), '');
        }
        if (phoneToUse.isEmpty) {
          phoneToUse = profile.phone.replaceAll(RegExp(r'\D'), '');
        }
      }

      if (nameToUse.isNotEmpty && _pixNameController.text.trim().isEmpty) {
        _pixNameController.text = nameToUse;
      }
      if (docToUse.isNotEmpty && _pixDocController.text.trim().isEmpty) {
        _pixDocController.text = docToUse;
      }
      if (phoneToUse.isNotEmpty && _pixPhoneController.text.trim().isEmpty) {
        _pixPhoneController.text = phoneToUse;
      }
      if (docToUse.isNotEmpty && _docController.text.trim().isEmpty) {
        _docController.text = docToUse;
      }

      final hasValidDoc = PagarmeCheckoutService.isValidCpfOrCnpj(docToUse);
      final hasValidPhone = phoneToUse.length >= 10;
      final hasValidName = nameToUse.trim().length >= 3;

      if (!hasValidDoc || !hasValidPhone || !hasValidName) {
        if (!mounted) return;
        setState(() {
          _isLoadingPix = false;
          _needsDocumentForPix = true;
        });
        return;
      }

      final result = await PagarmeCheckoutService.createPixOrder(
        plan: widget.plan,
        customAmountBrl: _effectivePrice,
        customPlanTitle: _effectiveTitle,
        customerName: nameToUse,
        customerDocument: docToUse,
        customerPhone: phoneToUse,
      );
      if (!mounted) return;

      var remaining = 900;
      if (result.expiresAt != null) {
        final diff = result.expiresAt!.difference(DateTime.now()).inSeconds;
        if (diff > 0) remaining = diff;
      }

      setState(() {
        _pixOrder = result;
        _secondsRemaining = remaining;
        _isLoadingPix = false;
      });

      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) return;
        if (_secondsRemaining > 0) {
          setState(() => _secondsRemaining--);
        } else {
          timer.cancel();
        }
      });

      _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        _checkPixStatus(silent: true);
      });
    } catch (e) {
      if (!mounted) return;
      final savedUrl = await PagarmeCheckoutService.getMicroserviceBaseUrl();
      if (savedUrl.isNotEmpty && _apiUrlController.text.isEmpty) {
        _apiUrlController.text = savedUrl;
      }
      setState(() {
        _isLoadingPix = false;
        _pixError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _saveApiUrlAndRetry() async {
    final url = _apiUrlController.text.trim();
    if (url.isEmpty || !url.startsWith('http')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe uma URL válida iniciando com https://'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }
    setState(() => _savingApiUrl = true);
    await PagarmeCheckoutService.saveMicroserviceBaseUrl(url);
    if (!mounted) return;
    setState(() {
      _savingApiUrl = false;
      _showApiConfig = false;
    });
    await _initPixOrder();
  }

  String _formatTimer() {
    final m = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _copyPix() async {
    final code = _pixOrder?.qrCode ?? '';
    if (code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    setState(() => _copied = true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content:
            Text('Chave PIX Copia e Cola copiada para a área de transferência!'),
        backgroundColor: Color(0xFF10B981),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _checkPixStatus({bool silent = false}) async {
    final orderId = _pixOrder?.orderId ?? '';
    if (orderId.isEmpty || _isCheckingPix) return;

    if (!silent) {
      setState(() => _isCheckingPix = true);
    }

    try {
      final statusResult =
          await PagarmeCheckoutService.checkOrderStatus(orderId);
      if (!mounted) return;

      if (statusResult.paid) {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        await _completeActivation();
        return;
      }

      if (!silent) {
        setState(() => _isCheckingPix = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pagamento ainda não compensado (status: ${statusResult.status}). '
              'Assim que o banco confirmar, seu plano será liberado automaticamente.',
            ),
            backgroundColor: const Color(0xFFF59E0B),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() => _isCheckingPix = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Erro ao verificar pagamento: ${e.toString().replaceFirst('Exception: ', '')}',
            ),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _payWithCard() async {
    if (!(_cardFormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isPayingCard = true;
      _cardError = null;
    });

    try {
      final expiryParts = _expiryController.text.trim().split('/');
      final expMonth = int.parse(expiryParts[0]);
      final expYear = int.parse(expiryParts[1]);

      final cardToken = await PagarmeCheckoutService.tokenizeCard(
        number: _numberController.text,
        holderName: _holderController.text,
        expMonth: expMonth,
        expYear: expYear,
        cvv: _cvvController.text,
      );

      final result = await PagarmeCheckoutService.createCardOrder(
        plan: widget.plan,
        cardToken: cardToken,
        customAmountBrl: _effectivePrice,
        customPlanTitle: _effectiveTitle,
        installments: _installments,
        customerDocument: _docController.text,
      );

      if (!mounted) return;

      if (result.paid) {
        await _completeActivation();
        return;
      }

      setState(() {
        _isPayingCard = false;
        _cardError = result.acquirerMessage?.isNotEmpty == true
            ? 'Cartão não autorizado: ${result.acquirerMessage}'
            : 'Pagamento não aprovado (status: ${result.status}). Verifique os dados ou tente outro cartão.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isPayingCard = false;
        _cardError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _completeActivation() async {
    await SubscriptionService.activatePlan(widget.plan);
    if (widget.tierId != null && widget.tierId!.trim().isNotEmpty) {
      try {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null) {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .set({'aiPlanTier': widget.tierId}, SetOptions(merge: true));
        }
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Pagamento confirmado via Pagar.me! $_effectiveTitle ativado com sucesso.',
        ),
        backgroundColor: const Color(0xFF10B981),
        duration: const Duration(seconds: 4),
      ),
    );
    widget.onSuccess?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 700;
    final isSemiannual = widget.plan == SubscriptionPlan.semiannual;
    final maxInstallments = isSemiannual ? 6 : 1;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.25),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 18,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFF0F172A),
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  _selectedMethod == 0
                                      ? Icons.pix_rounded
                                      : Icons.credit_card_rounded,
                                  color: const Color(0xFF10B981),
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _selectedMethod == 0
                                          ? 'Pagamento com PIX'
                                          : 'Pagamento com Cartão',
                                      style: GoogleFonts.outfit(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                    Text(
                                      isSemiannual
                                          ? '$_effectiveTitle • $_effectivePriceFormatted (6 meses)'
                                          : '$_effectiveTitle • $_effectivePriceFormatted / mês',
                                      style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Color(0xFF94A3B8),
                          ),
                          tooltip: 'Fechar',
                        ),
                      ],
                    ),
                  ),

                  Padding(
                    padding: EdgeInsets.all(isDesktop ? 26 : 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Seletor PIX / Cartão
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _MethodTab(
                                  icon: Icons.pix_rounded,
                                  label: 'PIX Instantâneo',
                                  selected: _selectedMethod == 0,
                                  onTap: () =>
                                      setState(() => _selectedMethod = 0),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: _MethodTab(
                                  icon: Icons.credit_card_rounded,
                                  label: 'Cartão de Crédito',
                                  selected: _selectedMethod == 1,
                                  onTap: () =>
                                      setState(() => _selectedMethod = 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        if (_selectedMethod == 0)
                          _buildPixBody(isSemiannual)
                        else
                          _buildCardBody(isSemiannual, maxInstallments),

                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.lock_rounded,
                              size: 13,
                              color: Color(0xFF94A3B8),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Processado com segurança via Pagar.me Gateway v5',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPixBody(bool isSemiannual) {
    return Column(
      children: [
        // Valor e Timer
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'VALOR TOTAL:',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B),
                  ),
                ),
                Text(
                  _effectivePriceFormatted,
                  style: GoogleFonts.outfit(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.timer_outlined,
                    size: 15,
                    color: Color(0xFFD97706),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Expira em ${_formatTimer()}',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        if (_isLoadingPix)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 48),
            alignment: Alignment.center,
            child: Column(
              children: [
                const CircularProgressIndicator(color: Color(0xFF10B981)),
                const SizedBox(height: 14),
                Text(
                  'Gerando QR Code PIX no Pagar.me...',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: const Color(0xFF475569),
                  ),
                ),
              ],
            ),
          )
        else if (_needsDocumentForPix)
          _buildPixDocumentPromptCard()
        else if (_pixError != null)
          _buildPixErrorCard()
        else if (_pixOrder != null) ...[
          // QR Code Real
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
            ),
            child: Column(
              children: [
                Container(
                  width: 190,
                  height: 190,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: _pixOrder!.qrCode.isNotEmpty
                      ? QrImageView(
                          data: _pixOrder!.qrCode,
                          version: QrVersions.auto,
                          backgroundColor: Colors.white,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Color(0xFF0F172A),
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Color(0xFF0F172A),
                          ),
                        )
                      : const Center(
                          child: Icon(
                            Icons.qr_code_2_rounded,
                            size: 96,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Aponte a câmera do seu banco para pagar',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Aguardando confirmação automática...',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF10B981),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Copia e Cola
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _pixOrder!.qrCode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.robotoMono(
                      fontSize: 11,
                      color: const Color(0xFF334155),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _copied
                        ? const Color(0xFF10B981)
                        : const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _copyPix,
                  icon: Icon(_copied ? Icons.check : Icons.copy_rounded, size: 14),
                  label: Text(
                    _copied ? 'COPIADO!' : 'COPIAR PIX',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 4,
              ),
              onPressed: _isCheckingPix ? null : () => _checkPixStatus(),
              icon: _isCheckingPix
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.check_circle_rounded, size: 20),
              label: Text(
                _isCheckingPix
                    ? 'VERIFICANDO NO PAGAR.ME...'
                    : 'JÁ FIZ O PAGAMENTO VIA PIX',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPixDocumentPromptCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_user_outlined, color: Color(0xFF0F172A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Dados do Pagador para Emissão do PIX',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Informe um Nome, CPF/CNPJ válido e Telefone com DDD para o Pagar.me gerar o QR Code PIX.',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pixNameController,
            textCapitalization: TextCapitalization.words,
            decoration: _cardInputDecoration(
              'Nome completo ou Razão Social',
              Icons.person_outline_rounded,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pixDocController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(14),
            ],
            decoration: _cardInputDecoration(
              'CPF (11 dígitos) ou CNPJ (14 dígitos)',
              Icons.badge_outlined,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pixPhoneController,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],
            decoration: _cardInputDecoration(
              'Telefone / WhatsApp com DDD (ex: 11999999999)',
              Icons.phone_outlined,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () {
                final name = _pixNameController.text.trim();
                final docDigits =
                    _pixDocController.text.replaceAll(RegExp(r'\D'), '');
                final phoneDigits =
                    _pixPhoneController.text.replaceAll(RegExp(r'\D'), '');

                if (name.length < 3) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Informe o nome completo do pagador.'),
                      backgroundColor: Color(0xFFEF4444),
                    ),
                  );
                  return;
                }
                if (!PagarmeCheckoutService.isValidCpfOrCnpj(docDigits)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'CPF ou CNPJ inválido. Confira os dígitos informados.',
                      ),
                      backgroundColor: Color(0xFFEF4444),
                    ),
                  );
                  return;
                }
                if (phoneDigits.length < 10) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Informe um telefone válido com DDD (10 ou 11 dígitos).',
                      ),
                      backgroundColor: Color(0xFFEF4444),
                    ),
                  );
                  return;
                }
                _initPixOrder(
                  overrideName: name,
                  overrideDocument: docDigits,
                  overridePhone: phoneDigits,
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.qr_code_2_rounded, size: 18),
              label: Text(
                'GERAR QR CODE PIX',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPixErrorCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _pixError ?? 'Falha ao iniciar cobrança PIX.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF991B1B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () => setState(() {
                  _pixError = null;
                  _needsDocumentForPix = true;
                }),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Alterar CPF / Telefone'),
              ),
              ElevatedButton.icon(
                onPressed: _initPixOrder,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Tentar novamente'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _showApiConfig = !_showApiConfig),
                icon: const Icon(Icons.settings_rounded, size: 16),
                label: const Text('Configurar URL do Servidor'),
              ),
            ],
          ),
          if (_showApiConfig) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _apiUrlController,
              decoration: InputDecoration(
                labelText: 'URL do mavis_microservice (Easypanel)',
                hintText: 'https://sua-api.easypanel.host',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _savingApiUrl ? null : _saveApiUrlAndRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
              ),
              child: Text(
                _savingApiUrl ? 'Salvando...' : 'Salvar URL e Gerar PIX',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCardBody(bool isSemiannual, int maxInstallments) {
    return Form(
      key: _cardFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_cardError != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                _cardError!,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFB91C1C),
                ),
              ),
            ),
          ],
          TextFormField(
            controller: _holderController,
            textCapitalization: TextCapitalization.characters,
            decoration: _cardInputDecoration(
              'Nome impresso no cartão',
              Icons.person_outline_rounded,
            ),
            validator: (v) =>
                (v == null || v.trim().length < 3) ? 'Informe o nome' : null,
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _numberController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(19),
            ],
            decoration: _cardInputDecoration(
              'Número do cartão',
              Icons.credit_card_rounded,
            ),
            validator: (v) =>
                (v == null || v.replaceAll(RegExp(r'\D'), '').length < 13)
                    ? 'Número de cartão inválido'
                    : null,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _expiryController,
                  keyboardType: TextInputType.datetime,
                  decoration: _cardInputDecoration(
                    'Validade (MM/AA)',
                    Icons.date_range_rounded,
                  ),
                  validator: (v) {
                    if (v == null || !RegExp(r'^\d{2}/\d{2,4}$').hasMatch(v.trim())) {
                      return 'Use MM/AA';
                    }
                    final month = int.tryParse(v.trim().split('/')[0]) ?? 0;
                    if (month < 1 || month > 12) return 'Mês inválido';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _cvvController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: _cardInputDecoration(
                    'CVV',
                    Icons.lock_outline_rounded,
                  ),
                  validator: (v) => (v == null || v.trim().length < 3)
                      ? 'CVV inválido'
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _docController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(14),
            ],
            decoration: _cardInputDecoration(
              'CPF ou CNPJ do titular',
              Icons.badge_outlined,
            ),
            validator: (v) {
              final len = v?.replaceAll(RegExp(r'\D'), '').length ?? 0;
              return (len != 11 && len != 14) ? 'CPF/CNPJ inválido' : null;
            },
          ),
          if (maxInstallments > 1) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _installments,
              decoration: _cardInputDecoration(
                'Parcelamento',
                Icons.payments_outlined,
              ),
              items: List.generate(maxInstallments, (i) {
                final count = i + 1;
                final perParcel = (_effectivePrice / count)
                    .toStringAsFixed(2)
                    .replaceAll('.', ',');
                return DropdownMenuItem(
                  value: count,
                  child: Text('${count}x de R\$ $perParcel sem juros'),
                );
              }),
              onChanged: (v) => setState(() => _installments = v ?? 1),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _isPayingCard ? null : _payWithCard,
              icon: _isPayingCard
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.lock_rounded, size: 18),
              label: Text(
                _isPayingCard
                    ? 'PROCESSANDO PAGAMENTO...'
                    : 'PAGAR $_effectivePriceFormatted',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _cardInputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 18, color: const Color(0xFF64748B)),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      isDense: true,
    );
  }
}

class _MethodTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MethodTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected
                  ? const Color(0xFF10B981)
                  : const Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected
                      ? const Color(0xFF0F172A)
                      : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
