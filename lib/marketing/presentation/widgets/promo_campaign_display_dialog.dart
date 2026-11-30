import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../subscription/presentation/widgets/subscription_plans_dialog.dart';
import '../../data/repositories/promo_campaign_repository.dart';
import '../../domain/models/promo_campaign_model.dart';
import 'promo_media_player_stub.dart'
    if (dart.library.html) 'promo_media_player_web.dart';

/// Tela / Modal Promocional exibida ao clicar na notificação ou ao receber
/// campanha em tempo real (com Timer Obrigatório, Vídeo/Imagem e botão CTA).
class PromoCampaignDisplayDialog extends StatefulWidget {
  final PromoCampaignModel campaign;
  final String? currentUserId;
  final bool isPreview;

  const PromoCampaignDisplayDialog({
    super.key,
    required this.campaign,
    this.currentUserId,
    this.isPreview = false,
  });

  static Future<void> show(
    BuildContext context, {
    required PromoCampaignModel campaign,
    String? currentUserId,
    bool isPreview = false,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PromoCampaignDisplayDialog(
        campaign: campaign,
        currentUserId: currentUserId,
        isPreview: isPreview,
      ),
    );
  }

  @override
  State<PromoCampaignDisplayDialog> createState() =>
      _PromoCampaignDisplayDialogState();
}

class _PromoCampaignDisplayDialogState
    extends State<PromoCampaignDisplayDialog> {
  late int _secondsRemaining;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _secondsRemaining = widget.campaign.mandatoryTimerSeconds.clamp(0, 120);
    if (_secondsRemaining > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        if (_secondsRemaining > 1) {
          setState(() => _secondsRemaining--);
        } else {
          setState(() => _secondsRemaining = 0);
          t.cancel();
        }
      });
    }
    if (!widget.isPreview &&
        widget.currentUserId != null &&
        widget.currentUserId!.isNotEmpty) {
      PromoCampaignRepository()
          .markAsViewed(widget.campaign.id, widget.currentUserId!);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _canClose => _secondsRemaining <= 0 || widget.isPreview;

  Future<void> _handleCta() async {
    final c = widget.campaign;
    if (c.ctaAction == PromoCtaAction.openPlans) {
      if (mounted) Navigator.of(context).pop();
      if (!widget.isPreview && mounted) {
        await SubscriptionPlansDialog.show(context);
      }
      return;
    }
    if (c.ctaAction == PromoCtaAction.externalUrl && c.ctaUrl.isNotEmpty) {
      final uri = Uri.tryParse(c.ctaUrl.trim());
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    final screen = MediaQuery.of(context).size;
    final isMobile = screen.width < 680;
    final colors = c.themeColor.gradientColors;
    final accent = c.themeColor.accentColor;
    final fgOnAccent = c.themeColor.foregroundOnAccent;

    return PopScope(
      canPop: _canClose,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
        insetPadding: EdgeInsets.symmetric(
          horizontal: isMobile ? 12 : 24,
          vertical: isMobile ? 16 : 24,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: screen.height * 0.92,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: accent.withValues(alpha: 0.7),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.35),
                    blurRadius: 34,
                    spreadRadius: 2,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Cabeçalho chamativo com Badge + Timer Obrigatório / Botão X
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: colors,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.campaign_rounded,
                                size: 15,
                                color: fgOnAccent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                c.badgeText.isNotEmpty
                                    ? c.badgeText.toUpperCase()
                                    : 'AVISO ESPECIAL',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: fgOnAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        if (!_canClose)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: fgOnAccent,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Aguarde ${_secondsRemaining}s',
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: fgOnAccent,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Material(
                            color: Colors.black.withValues(alpha: 0.25),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => Navigator.of(context).pop(),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(
                                  Icons.close_rounded,
                                  color: fgOnAccent,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Corpo com rolagem
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(isMobile ? 18 : 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            c.headline,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(
                              fontSize: isMobile ? 22 : 26,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.18,
                            ),
                          ),
                          if (c.bodyText.trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              c.bodyText,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                color: const Color(0xFFCBD5E1),
                                height: 1.45,
                              ),
                            ),
                          ],

                          if (c.mediaType != PromoMediaType.none &&
                              c.mediaUrl.trim().isNotEmpty) ...[
                            const SizedBox(height: 18),
                            _buildMediaWidget(c, accent),
                          ],

                          if (c.ctaAction != PromoCtaAction.none &&
                              c.ctaLabel.trim().isNotEmpty) ...[
                            const SizedBox(height: 22),
                            SizedBox(
                              height: 52,
                              child: ElevatedButton.icon(
                                onPressed: _handleCta,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: fgOnAccent,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  elevation: 6,
                                ),
                                icon: Icon(
                                  c.ctaAction == PromoCtaAction.openPlans
                                      ? Icons.rocket_launch_rounded
                                      : Icons.open_in_new_rounded,
                                  size: 20,
                                ),
                                label: Text(
                                  c.ctaLabel.toUpperCase(),
                                  style: GoogleFonts.inter(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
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

  Widget _buildMediaWidget(PromoCampaignModel c, Color accent) {
    final isVertical = c.mediaAspect == '9:16';
    final isSquare = c.mediaAspect == '1:1';
    final aspectRatio = isVertical ? (9 / 16) : (isSquare ? 1.0 : (16 / 9));

    if (c.mediaType == PromoMediaType.imageUpload) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(
            c.mediaUrl,
            fit: BoxFit.contain,
            loadingBuilder: (ctx, child, progress) {
              if (progress == null) return child;
              return Container(
                height: 220,
                alignment: Alignment.center,
                child: CircularProgressIndicator(color: accent),
              );
            },
            errorBuilder: (_, __, ___) => Container(
              height: 160,
              color: const Color(0xFF1E293B),
              alignment: Alignment.center,
              child: const Icon(
                Icons.broken_image_rounded,
                color: Color(0xFF64748B),
                size: 42,
              ),
            ),
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isVertical ? 280 : 520,
          maxHeight: 440,
        ),
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: buildWebVideoEmbed(
            url: c.mediaUrl,
            isYouTube: c.mediaType == PromoMediaType.youtube,
            aspect: c.mediaAspect,
            accentColor: accent,
          ),
        ),
      ),
    );
  }
}

/// Página standalone para abertura via link direto (`/promo?id=...`)
class PromoCampaignStandalonePage extends StatefulWidget {
  final String campaignId;

  const PromoCampaignStandalonePage({
    super.key,
    required this.campaignId,
  });

  @override
  State<PromoCampaignStandalonePage> createState() =>
      _PromoCampaignStandalonePageState();
}

class _PromoCampaignStandalonePageState
    extends State<PromoCampaignStandalonePage> {
  PromoCampaignModel? _campaign;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await PromoCampaignRepository().getCampaignById(widget.campaignId);
    if (!mounted) return;
    setState(() {
      _campaign = c;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0B1120),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF10B981)),
        ),
      );
    }
    if (_campaign == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF0B1120),
        body: Center(
          child: Text(
            'Campanha não encontrada ou encerrada.',
            style: GoogleFonts.inter(color: Colors.white, fontSize: 16),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFF0B1120),
      body: PromoCampaignDisplayDialog(campaign: _campaign!),
    );
  }
}
