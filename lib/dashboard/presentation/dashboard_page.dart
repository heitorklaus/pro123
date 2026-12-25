import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../app/layout/app_sidebar.dart';
import '../../app/services/push_notification_service.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_background.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/feature_guided_tour.dart';
import '../../app/widgets/module_screen_tips_catalog.dart';
import '../../app/widgets/face_login_dialogs.dart';
import '../../app/widgets/personalization_panel.dart';
import '../../app/widgets/top_shortcuts.dart';
import '../../app/widgets/taos_logo.dart';
import '../../app/widgets/taos_splash_view.dart';
import '../../auth/data/repositories/auth_repository.dart';
import '../../auth/domain/models/user_model.dart';
import '../../clients/data/repositories/client_repository.dart';
import '../../clients/domain/models/client_model.dart';
import '../../clients/presentation/clients_view.dart';
import '../../clients/presentation/widgets/client_form_dialog.dart';
import '../../products/data/repositories/product_repository.dart';
import '../../products/domain/models/product_model.dart';
import '../../products/presentation/products_view.dart';
import '../../proposals/data/repositories/proposal_repository.dart';
import '../../proposals/data/services/proposal_auto_pdf_sync_service.dart';
import '../../proposals/domain/models/proposal_item_model.dart';
import '../../proposals/domain/models/proposal_model.dart';
import '../../proposals/presentation/proposals_view.dart';
import '../../contracts/data/repositories/contract_repository.dart';
import '../../contracts/domain/models/contract_model.dart';
import '../../contracts/presentation/contracts_view.dart';
import '../../finance/presentation/finance_view.dart';
import '../../marketing/data/repositories/promo_campaign_repository.dart';
import '../../marketing/domain/models/promo_campaign_model.dart';
import '../../marketing/presentation/master_promo_studio_view.dart';
import '../../technical_visits/presentation/technical_visits_view.dart';
import '../../invoices/presentation/invoices_view.dart';
import '../../homologation/data/homologation_release.dart';
import '../../homologation/presentation/homologation_view.dart';
import '../../marketing/presentation/widgets/promo_campaign_display_dialog.dart';
import '../../solar_credits/data/repositories/solar_credit_repository.dart';
import '../../solar_credits/domain/models/solar_credit_models.dart';
import '../../solar_credits/presentation/solar_credits_view.dart';
import '../../solar_credits/presentation/widgets/solar_credit_due_alert_dialog.dart';
import '../../suppliers/presentation/suppliers_view.dart';
import '../../users/presentation/users_view.dart';
import '../../users/presentation/widgets/ai_usage_badge.dart';
import '../../users/presentation/widgets/user_dossier_dialog.dart';
import '../../settings/data/services/company_service.dart';
import '../../settings/data/services/settings_service.dart';
import '../../settings/data/services/system_settings_service.dart';
import '../../settings/presentation/settings_view.dart';
import 'master_ai_quotas_view.dart';
import '../../sites/presentation/site_builder_view.dart';
import 'widgets/global_search_dialog.dart';
import 'widgets/support_chat_fab.dart';
import 'widgets/super_admin_profit_alert_dialog.dart';
import '../../solar_designer/presentation/roof_studies_view.dart';
import '../../roof_scan/presentation/roof_scans_view.dart';
import '../../solar_designer/domain/models/roof_study_model.dart';
import '../../monitoring/data/repositories/monitoring_repository.dart';
import '../../monitoring/presentation/monitoring_view.dart';
import '../../monitoring/presentation/widgets/plant_alerts_dialog.dart';
import '../../onboarding/presentation/onboarding_page.dart';
import '../../subscription/data/services/subscription_service.dart';
import '../../subscription/presentation/widgets/subscription_plans_dialog.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final AuthRepository _authRepo;
  StreamSubscription<UserModel?>? _userSub;
  StreamSubscription<SubscriptionInfo>? _subscriptionSub;
  Timer? _trialExpiryTimer;
  UserModel? _currentUser;
  bool _profitAlertChecked = false;
  // Alertas de usina: número no menu + popup ao abrir o sistema (1x por sessão).
  StreamSubscription? _plantAlertsSub;
  int _plantAlertCount = 0;
  bool _plantAlertPopupShown = false;
  bool _solarCreditAlertChecked = false;
  bool _solarCreditStartupGateDone = false;
  List<SolarCreditBillModel> _startupSolarAlertBills = [];
  SolarCreditRepository? _startupSolarAlertRepo;
  bool _pushInitialized = false;
  bool _usersSortByHighestConsumption = false;

  AppSidebarItem _activeItem = AppSidebarItem.dashboard;
  bool _isSidebarCollapsed = false;
  bool _isMobileNavMinimized = false;
  ProposalItemModel? _pendingProposalItem;
  ClientModel? _pendingProposalClient;
  RoofStudyModel? _pendingRoofStudy;
  bool _pendingNewSolarPlant = false;
  SolarCatalogViewFilter _solarCatalogFilter = SolarCatalogViewFilter.plants;
  bool _pendingNewProposal = false;
  ProductSector? _preferredSector = ProductSector.solarPlant;

  final GlobalKey<FeatureGuidedTourBannerState> _moduleTourKey =
      GlobalKey<FeatureGuidedTourBannerState>();
  bool _isCheckingOnboarding = true;
  bool _needsOnboarding = false;

  @override
  void initState() {
    super.initState();
    AppBackgroundController.styleNotifier.addListener(_onBackgroundChanged);
    AppBackgroundController.opacityNotifier.addListener(_onBackgroundChanged);
    _authRepo = Modular.get<AuthRepository>();

    final initialItem = Modular.args.data;
    if (initialItem is ProposalItemModel) {
      _pendingProposalItem = initialItem;
      _activeItem = AppSidebarItem.proposals;
    }

    _listenCurrentUser();
    _loadPreferredSector();
    _loadSubscriptionInfo();
    _checkFirstLoginOnboarding();
    _startPromoListener();
    FeatureTourSupportRegistry.openSupportChat = () {
      if (!mounted || _currentUser == null) return;
      SupportChatFab.openDirectSupportChat(context, _currentUser!);
    };
    _listenGlobalTourConfig();
  }

  StreamSubscription? _globalConfigSub;

  void _listenGlobalTourConfig() {
    _globalConfigSub?.cancel();
    _globalConfigSub = SystemSettingsService.getGlobalConfigStream().listen((cfg) {
      FeatureTourSupportRegistry.tourEnabledNotifier.value =
          cfg.moduleTipsTourEnabled;
    }, onError: (_) {});
  }

  StreamSubscription<List<PromoCampaignModel>>? _promoSub;
  final Set<String> _notifiedPromoIds = {};

  void _startPromoListener() {
    _promoSub?.cancel();
    _promoSub =
        PromoCampaignRepository().watchActiveCampaigns().listen((campaigns) {
      if (!mounted || _currentUser == null) return;
      if (_isSuperMasterEmail || _needsOnboarding) return;

      for (final campaign in campaigns) {
        if (_notifiedPromoIds.contains(campaign.id)) continue;
        final matches = campaign.matchesUser(
          _currentUser!,
          subscriptionStatus: _subscriptionInfo?.status,
        );
        if (!matches) continue;

        _notifiedPromoIds.add(campaign.id);
        final accent = campaign.themeColor.accentColor;
        final fg = campaign.themeColor.foregroundOnAccent;
        final uid = _currentUser!.uid;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 20),
            behavior: SnackBarBehavior.floating,
            backgroundColor: accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            content: InkWell(
              onTap: () {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                PromoCampaignDisplayDialog.show(
                  context,
                  campaign: campaign,
                  currentUserId: uid,
                );
              },
              child: Row(
                children: [
                  Icon(Icons.campaign_rounded, color: fg, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          campaign.pushTitle,
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: fg,
                          ),
                        ),
                        if (campaign.pushBody.isNotEmpty)
                          Text(
                            campaign.pushBody,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: fg.withValues(alpha: 0.92),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            action: SnackBarAction(
              label: 'ABRIR',
              textColor: fg,
              onPressed: () {
                PromoCampaignDisplayDialog.show(
                  context,
                  campaign: campaign,
                  currentUserId: uid,
                );
              },
            ),
          ),
        );
        break;
      }
    });
  }

  void _onHomologationReleaseChanged() {
    if (mounted) setState(() {});
  }

  void _listenCurrentUser() {
    HomologationRelease.released.addListener(_onHomologationReleaseChanged);
    HomologationRelease.start();
    _userSub = _authRepo.getCurrentUserStream().listen((user) {
      if (mounted) {
        setState(() {
          _currentUser = user;
          // Solicitante da homologação só vê o módulo de homologação
          if (user?.isHomologationRequester == true) {
            _activeItem = AppSidebarItem.homologation;
          }
        });
        if (user != null) {
          AppBackgroundController.loadForUser(user.uid);
          TopShortcutsController.loadForUser(user.uid);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) FaceLoginOfferDialog.maybeShow(context, user.uid);
          });
        }

        // Desativado em 20/12/2026: evitava recompilar dezenas de PDFs antigos ao abrir o painel.
        // Caso algum fluxo volte a precisar de compilação automática em segundo plano, basta descomentar abaixo.
        if (user != null) {
          // ProposalAutoPdfSyncService.startSync(
          //     companyId: user.effectiveCompanyId);
          if (!_needsOnboarding && !_isCheckingOnboarding) {
            _checkFirstLoginOnboarding();
          }
          if (_plantAlertsSub == null && user.isAdmin) {
            _listenPlantAlerts(user);
          }
          if (!_profitAlertChecked) {
            _profitAlertChecked = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              SuperAdminProfitAlertDialog.checkAndShowIfNeeded(
                context,
                currentUser: user,
                onGoToUsers: () {
                  if (mounted) {
                    setState(() {
                      _usersSortByHighestConsumption = true;
                      _activeItem = AppSidebarItem.users;
                    });
                  }
                },
              );
            });
          }
          if (!_pushInitialized) {
            _pushInitialized = true;
            PushNotificationService.initializeForUser(
              user: user,
              onSolarCreditPushOpened: (billId) {
                if (!mounted) return;
                SolarCreditDueAlertDialog.checkAndShowIfNeeded(
                  context,
                  currentUser: user,
                  focusBillId: billId,
                  forceShow: true,
                  onOpenSolarCredits: () {
                    if (mounted) {
                      setState(() => _activeItem = AppSidebarItem.solarCredits);
                    }
                  },
                );
              },
              onForegroundSolarCreditPush: (title, body, billId) {
                if (!mounted) return;
                SolarCreditDueAlertDialog.checkAndShowIfNeeded(
                  context,
                  currentUser: user,
                  focusBillId: billId,
                  forceShow: true,
                  onOpenSolarCredits: () {
                    if (mounted) {
                      setState(() => _activeItem = AppSidebarItem.solarCredits);
                    }
                  },
                );
              },
              onPromoCampaignPushOpened: (campaignId) async {
                final campaign =
                    await PromoCampaignRepository().getCampaignById(campaignId);
                if (!mounted || campaign == null) return;
                PromoCampaignDisplayDialog.show(
                  context,
                  campaign: campaign,
                  currentUserId: user.uid,
                );
              },
              onForegroundPromoPush: (title, body, campaignId) async {
                final campaign =
                    await PromoCampaignRepository().getCampaignById(campaignId);
                if (!mounted || campaign == null) return;
                PromoCampaignDisplayDialog.show(
                  context,
                  campaign: campaign,
                  currentUserId: user.uid,
                );
              },
            );
          }
          if (!_solarCreditAlertChecked) {
            _solarCreditAlertChecked = true;
            _checkStartupSolarAlerts(user);
          }
        }
      }
    });
  }

  void _listenPlantAlerts(UserModel user) {
    final repo = MonitoringRepository();
    _plantAlertsSub = repo.alertsStream(user.effectiveCompanyId).listen((alerts) {
      final n = alerts.where((a) => a.needsAttention).length;
      if (!mounted) return;
      if (n != _plantAlertCount) setState(() => _plantAlertCount = n);
      if (n > 0 && !_plantAlertPopupShown) {
        _plantAlertPopupShown = true;
        // Espera o popup de Créditos Solar (se houver) e o primeiro frame.
        Future.delayed(const Duration(seconds: 2), () {
          if (!mounted || _activeItem == AppSidebarItem.monitoring) return;
          PlantAlertsDialog.show(
            context,
            repository: repo,
            companyId: user.effectiveCompanyId,
            userName: user.name.isEmpty ? 'Admin' : user.name,
            onOpenMonitoring: () {
              if (mounted) setState(() => _activeItem = AppSidebarItem.monitoring);
            },
          );
        });
      }
    }, onError: (_) {});
  }

  Future<void> _checkStartupSolarAlerts(UserModel user) async {
    if (!SolarCreditDueAlertDialog.isUserEligibleForAlerts(user)) {
      if (mounted) {
        setState(() => _solarCreditStartupGateDone = true);
      }
      return;
    }
    try {
      final repo = SolarCreditRepository();
      final bills = await SolarCreditDueAlertDialog.fetchPendingAlerts(
        currentUser: user,
        repository: repo,
      );
      if (mounted) {
        setState(() {
          _startupSolarAlertRepo = repo;
          _startupSolarAlertBills = bills;
          _solarCreditStartupGateDone = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _solarCreditStartupGateDone = true);
      }
    }
  }

  /// Atalhos possíveis da barra do topo, conforme as permissões do usuário.
  List<TopShortcutDef> _topShortcutDefs({
    required String productsTitle,
    required IconData productsIcon,
  }) {
    final u = _currentUser;
    final isSolar = _preferredSector == ProductSector.solarPlant;
    final isAdmin = u?.isAdmin == true;
    final isMaster = UserModel.isMasterEmail(u?.email);
    TopShortcutDef mod(String id, String label, IconData icon, Color color,
            AppSidebarItem item) =>
        TopShortcutDef(
          id: id,
          label: label,
          icon: icon,
          color: color,
          isAction: false,
          onTap: () => _handleSidebarItemSelected(item),
        );
    return [
      if (u?.canCreateProducts ?? false)
        TopShortcutDef(
          id: 'acao_nova_usina',
          label: isSolar ? 'Nova Usina' : 'Novo Estudo',
          icon: isSolar
              ? Icons.solar_power_rounded
              : Icons.design_services_rounded,
          color: const Color(0xFFF59E0B),
          isAction: true,
          onTap: _quickNewSolarPlant,
        ),
      if (u?.canCreateProposals ?? false)
        TopShortcutDef(
          id: 'acao_nova_proposta',
          label: 'Nova Proposta',
          icon: Icons.description_rounded,
          color: const Color(0xFF818CF8),
          isAction: true,
          onTap: _quickNewProposal,
        ),
      if (u?.canCreateClients ?? false)
        TopShortcutDef(
          id: 'acao_novo_cliente',
          label: 'Novo Cliente',
          icon: Icons.person_add_alt_1_rounded,
          color: const Color(0xFF10B981),
          isAction: true,
          onTap: _quickNewClient,
        ),
      mod('mod_inicio', 'Início', Icons.dashboard_outlined,
          const Color(0xFF60A5FA), AppSidebarItem.dashboard),
      if (u?.canViewClients ?? false)
        mod('mod_clientes', 'Clientes', Icons.people_alt_rounded,
            const Color(0xFF34D399), AppSidebarItem.clients),
      if (u?.canViewProducts ?? false)
        mod('mod_produtos', productsTitle, productsIcon,
            const Color(0xFFFBBF24), AppSidebarItem.products),
      if (u?.canViewSuppliers ?? false)
        mod('mod_fornecedores', 'Fornecedores', Icons.local_shipping_outlined,
            const Color(0xFF94A3B8), AppSidebarItem.suppliers),
      if (u?.canViewProposals ?? false)
        mod('mod_propostas', 'Propostas', Icons.description_outlined,
            const Color(0xFF818CF8), AppSidebarItem.proposals),
      mod('mod_visitas', 'Visitas Técnicas', Icons.engineering_rounded,
          const Color(0xFF22D3EE), AppSidebarItem.technicalVisits),
      mod('mod_escanear_telhado', 'Escanear Telhado', Icons.view_in_ar_rounded,
          const Color(0xFFF97316), AppSidebarItem.roofScans),
      if (u?.canViewContracts ?? false)
        mod('mod_contratos', 'Contratos', Icons.history_edu_rounded,
            const Color(0xFFC084FC), AppSidebarItem.contracts),
      mod('mod_financeiro', 'Financeiro', Icons.account_balance_wallet_outlined,
          const Color(0xFF4ADE80), AppSidebarItem.finance),
      if (isAdmin)
        mod('mod_notas', 'Notas Fiscais', Icons.receipt_long_rounded,
            const Color(0xFF38BDF8), AppSidebarItem.invoices),
      if (HomologationRelease.canAccess(_currentUser,
          released: HomologationRelease.released.value))
        mod('mod_homologacao', 'Homologação', Icons.verified_rounded,
            const Color(0xFFF59E0B), AppSidebarItem.homologation),
      if (isAdmin)
        mod('mod_monitoramento', 'Monitoramento', Icons.solar_power_rounded,
            const Color(0xFFFB923C), AppSidebarItem.monitoring),
      if (isMaster)
        mod('mod_creditos', 'Créditos Solar', Icons.energy_savings_leaf_rounded,
            const Color(0xFF86EFAC), AppSidebarItem.solarCredits),
      if (u?.canManageUsers ?? false)
        mod('mod_usuarios', 'Usuários', Icons.manage_accounts_rounded,
            const Color(0xFFF472B6), AppSidebarItem.users),
      if (u?.canManageSettings ?? false)
        mod('mod_config', 'Configurações', Icons.tune_rounded,
            const Color(0xFFCBD5E1), AppSidebarItem.settings),
    ];
  }

  void _onBackgroundChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AppBackgroundController.styleNotifier.removeListener(_onBackgroundChanged);
    AppBackgroundController.opacityNotifier
        .removeListener(_onBackgroundChanged);
    HomologationRelease.released.removeListener(_onHomologationReleaseChanged);
    HomologationRelease.stop();
    _plantAlertsSub?.cancel();
    _userSub?.cancel();
    _subscriptionSub?.cancel();
    _trialExpiryTimer?.cancel();
    _promoSub?.cancel();
    _globalConfigSub?.cancel();
    ProposalAutoPdfSyncService.stopSync();
    super.dispose();
  }

  SubscriptionInfo? _subscriptionInfo;
  bool _renewalLoginPromptShown = false;
  bool _isExpiringSoonDialogOpen = false;
  String? _lastTenAmPromptDate;

  String _todayKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  bool get _isSuperMasterEmail =>
      (_currentUser?.email.trim().toLowerCase() ?? '') ==
      'heitorklaus@hotmail.com';

  bool get _isSubscriptionExpiredLocked {
    if (_isCheckingOnboarding || _needsOnboarding) return false;
    final email = _currentUser?.email.trim().toLowerCase() ?? '';
    if (_isSuperMasterEmail || UserModel.isMasterEmail(email)) {
      return false;
    }
    final info = _subscriptionInfo;
    if (info == null) return false;
    return info.isExpired;
  }

  void _maybeShowExpiringSoonPrompt(
    SubscriptionInfo info, {
    required bool isScheduledTenAm,
  }) {
    if (_isCheckingOnboarding || _needsOnboarding) return;
    final email = _currentUser?.email.trim().toLowerCase() ?? '';
    if (_isSuperMasterEmail || UserModel.isMasterEmail(email)) return;
    if (!info.isExpiringSoon || _isExpiringSoonDialogOpen) return;

    final today = _todayKey(DateTime.now());
    if (isScheduledTenAm) {
      if (_lastTenAmPromptDate == today) return;
      _lastTenAmPromptDate = today;
    } else {
      if (_renewalLoginPromptShown) return;
      _renewalLoginPromptShown = true;
      _lastTenAmPromptDate = today;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _isExpiringSoonDialogOpen ||
          _isSubscriptionExpiredLocked) {
        return;
      }
      _showExpiringSoonDialog(info);
    });
  }

  Future<void> _showExpiringSoonDialog(SubscriptionInfo info) async {
    if (_isExpiringSoonDialogOpen || !mounted) return;
    _isExpiringSoonDialogOpen = true;
    final days = info.remainingDays;
    final planLabel = info.tierName?.isNotEmpty == true
        ? 'Plano ${info.tierName}'
        : info.plan.title;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.6),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.notifications_active_rounded,
                    color: Color(0xFFFBBF24),
                    size: 32,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Seu plano vence em $days ${days == 1 ? 'dia' : 'dias'}!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'O seu $planLabel está próximo do vencimento ($days ${days == 1 ? 'dia restante' : 'dias restantes'}). '
                  'Você já pode renovar agora para evitar qualquer bloqueio no acesso ao sistema.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    color: const Color(0xFF94A3B8),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _openSubscriptionPlansDialog();
                    },
                    icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                    label: Text(
                      'RENOVAR PLANO AGORA',
                      style: GoogleFonts.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF59E0B),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (_currentUser != null)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        SupportChatFab.openDirectSupportChat(
                          context,
                          _currentUser!,
                        );
                      },
                      icon: const Icon(Icons.support_agent_rounded, size: 18),
                      label: Text(
                        'Chat com Suporte',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF38BDF8),
                        side: const BorderSide(color: Color(0xFF0284C7)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(
                    'Lembrar depois',
                    style: GoogleFonts.inter(
                      color: const Color(0xFF94A3B8),
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    _isExpiringSoonDialogOpen = false;
  }

  Future<void> _loadSubscriptionInfo() async {
    try {
      final user = _currentUser ?? await _authRepo.getCurrentUser();
      final cid = user?.effectiveCompanyId;
      final uid = user?.uid;

      final info = await SubscriptionService.getSubscriptionInfo(
        companyId: cid,
        userId: uid,
      );
      if (mounted) {
        setState(() {
          _subscriptionInfo = info;
        });
        _maybeShowExpiringSoonPrompt(info, isScheduledTenAm: false);
      }

      await _subscriptionSub?.cancel();
      _subscriptionSub = SubscriptionService.watchSubscriptionInfo(
        companyId: cid,
        userId: uid,
      ).listen((liveInfo) {
        if (!mounted) return;
        setState(() {
          _subscriptionInfo = liveInfo;
        });
        _maybeShowExpiringSoonPrompt(liveInfo, isScheduledTenAm: false);
      }, onError: (e) {
        debugPrint('[DashboardPage] Erro no stream de assinatura: $e');
      });

      _trialExpiryTimer?.cancel();
      _trialExpiryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!mounted || _subscriptionInfo == null) return;
        final now = DateTime.now();
        final current = _subscriptionInfo!;
        final until =
            current.isActive ? current.paidUntil : current.trialExpiresAt;
        if (until != null &&
            !until.isAfter(now) &&
            !current.isExpired) {
          setState(() {
            _subscriptionInfo = SubscriptionInfo(
              status: 'expired',
              plan: current.plan,
              tierName: current.tierName,
              trialStartedAt: current.trialStartedAt,
              trialExpiresAt: current.trialExpiresAt,
              paidUntil: current.paidUntil,
              remainingDays: 0,
            );
          });
          return;
        }
        // Dispara popup diária às 10:00 da manhã se o usuário já estiver logado
        if (now.hour == 10 && now.minute == 0 && current.isExpiringSoon) {
          _maybeShowExpiringSoonPrompt(current, isScheduledTenAm: true);
        }
      });
    } catch (e) {
      debugPrint('[DashboardPage] Erro ao carregar assinatura: $e');
    }
  }

  void _openSubscriptionPlansDialog() {
    SubscriptionPlansDialog.show(
      context,
      onSubscribed: () {
        _loadSubscriptionInfo();
      },
    );
  }

  /// Popup animada de assinatura disparada pela faixa diagonal de dias no APP
  void _openAnimatedSubscriptionDialog() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar assinatura',
      barrierColor: Colors.black.withValues(alpha: 0.68),
      transitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (ctx, animation, secondaryAnimation) {
        return SubscriptionPlansDialog(
          onSubscribed: () {
            _loadSubscriptionInfo();
          },
        );
      },
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        final fade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
        );
        return FadeTransition(
          opacity: fade,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.06, -0.06),
              end: Offset.zero,
            ).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.86, end: 1.0).animate(curved),
              child: child,
            ),
          ),
        );
      },
    );
  }

  /// Botão laranja de Assinar Premium com coroa acima de "Início" no Drawer do APP
  Widget _buildNativeDrawerSubscribeButton(BuildContext drawerContext) {
    final days = _subscriptionInfo?.remainingDays ?? 0;
    final daysLabel =
        days == 1 ? '1 dia restante de teste' : '$days dias restantes de teste';
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(drawerContext).pop();
          _openAnimatedSubscriptionDialog();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFEA580C).withValues(alpha: 0.38),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 16,
                child: CustomPaint(
                  painter: _CrownIconPainter(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'ASSINE PREMIUM',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      daysLabel,
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFFEF08A),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.white,
                size: 13,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ações de Tema (Sol/Lua) e Sair movidas para dentro do Menu Drawer no APP
  Widget _buildNativeDrawerFooterActions(BuildContext drawerContext) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<ThemeMode>(
          valueListenable: AppTheme.themeModeNotifier,
          builder: (context, themeMode, _) {
            final isDark = themeMode == ThemeMode.dark;
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => AppTheme.toggleThemeMode(),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B).withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF334155).withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        color: isDark
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFF94A3B8),
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          isDark ? 'Tema Claro' : 'Tema Escuro',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFE2E8F0),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              Navigator.of(drawerContext).pop();
              Modular.to.navigate('/auth/login');
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFF87171).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFF87171),
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Sair do Sistema',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFF87171),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _loadPreferredSector() async {
    final sector = await SettingsService.getPreferredSector(
      companyId: _currentUser?.effectiveCompanyId,
      userId: _currentUser?.uid,
    );
    if (mounted) {
      setState(() {
        _preferredSector = sector;
      });
    }
  }

  Future<void> _checkFirstLoginOnboarding() async {
    try {
      final user = _currentUser ?? await _authRepo.getCurrentUser();
      // Verifica se é administrador / dono da empresa
      final isAdmin = user == null ||
          user.isAdmin ||
          user.role == 'admin' ||
          user.isSuperAdmin;
      if (!isAdmin) {
        if (mounted) {
          setState(() {
            _isCheckingOnboarding = false;
            _needsOnboarding = false;
          });
        }
        return;
      }

      // 1. Verifica no Banco de Dados se o usuário ou a empresa já têm um nicho salvo
      final hasSectorInDb = await CompanyService.hasCompletedOnboarding(
        companyId: user?.effectiveCompanyId,
        userId: user?.uid,
      );

      if (hasSectorInDb) {
        // Nicho já está salvo no banco de dados! Garante sincronia local e exibe o dashboard
        await _loadPreferredSector();
        await SettingsService.setCompletedOnboarding(true);
        if (mounted) {
          setState(() {
            _isCheckingOnboarding = false;
            _needsOnboarding = false;
          });
        }
        return;
      }

      // 2. Se o usuário NÃO completou o onboarding, entra direto no Onboarding
      if (mounted) {
        setState(() {
          _isCheckingOnboarding = false;
          _needsOnboarding = true;
        });
      }
    } catch (e) {
      debugPrint('[DashboardPage] Erro ao verificar onboarding: $e');
      if (mounted) {
        setState(() {
          _isCheckingOnboarding = false;
        });
      }
    }
  }

  void _toggleSidebar() {
    setState(() {
      _isSidebarCollapsed = !_isSidebarCollapsed;
    });
  }

  void _navigateToProposalWithItem(
    ProposalItemModel item, {
    ClientModel? client,
    RoofStudyModel? study,
  }) {
    setState(() {
      _pendingProposalItem = item;
      _pendingProposalClient = client;
      _pendingRoofStudy = study;
      _activeItem = AppSidebarItem.proposals;
    });
  }

  @override
  Widget build(BuildContext context) {
    final waitingSolarGate = _currentUser != null &&
        SolarCreditDueAlertDialog.isUserEligibleForAlerts(_currentUser!) &&
        !_solarCreditStartupGateDone;

    if (_isCheckingOnboarding || waitingSolarGate) {
      return const TaosSplashView();
    }

    if (_needsOnboarding) {
      return OnboardingPage(
        onCompleted: () {
          setState(() {
            _needsOnboarding = false;
          });
          _loadPreferredSector();
          _loadSubscriptionInfo();
        },
      );
    }

    if (_startupSolarAlertBills.isNotEmpty && _startupSolarAlertRepo != null) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return Scaffold(
        backgroundColor:
            isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        body: Center(
          child: SolarCreditDueAlertDialog(
            bills: _startupSolarAlertBills,
            repository: _startupSolarAlertRepo!,
            onClose: () {
              if (mounted) {
                setState(() => _startupSolarAlertBills = []);
              }
            },
            onOpenSolarCredits: () {
              if (mounted) {
                setState(() {
                  _startupSolarAlertBills = [];
                  _activeItem = AppSidebarItem.solarCredits;
                });
              }
            },
          ),
        ),
      );
    }

    final isMobile = MediaQuery.of(context).size.width < 768;
    final isNativeMobileApp = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    final showNativeTrialRibbon = !_isSuperMasterEmail &&
        isNativeMobileApp &&
        _subscriptionInfo != null &&
        _subscriptionInfo!.isTrial;
    final isSolar = _preferredSector == ProductSector.solarPlant;
    final isHomeAutomation = _preferredSector == ProductSector.homeAutomation;
    final productsTitle = isSolar
        ? 'Usinas Solares'
        : isHomeAutomation
            ? 'Estudo de Solução'
            : 'Produtos';
    final productsIcon = isSolar
        ? Icons.solar_power_rounded
        : isHomeAutomation
            ? Icons.sensors_rounded
            : Icons.inventory_2_outlined;


    final hasCustomBg = AppBackgroundController.isActive;
    final scaffoldWidget = Scaffold(
      backgroundColor: hasCustomBg
          ? Colors.transparent
          : Theme.of(context).scaffoldBackgroundColor,
      extendBody: isMobile,
      floatingActionButton: _currentUser != null
          ? SupportChatFab(currentUser: _currentUser!)
          : null,
      bottomNavigationBar: isMobile
          ? _buildMobileBottomNavBar(productsIcon: productsIcon)
          : null,
      drawer: isMobile
          ? Drawer(
              backgroundColor: const Color(0xFF0F172A),
              child: SafeArea(
                child: Builder(
                  builder: (drawerCtx) => AppSidebar(
                    activeItem: _activeItem,
                    isCollapsed: false,
                    productsTitle: productsTitle,
                    productsIcon: productsIcon,
                    currentUser: _currentUser,
                    subscriptionInfo: _subscriptionInfo,
                    monitoringAlertCount: _plantAlertCount,
                    headerAction: showNativeTrialRibbon
                        ? _buildNativeDrawerSubscribeButton(drawerCtx)
                        : null,
                    footerActions: isNativeMobileApp
                        ? _buildNativeDrawerFooterActions(drawerCtx)
                        : null,
                    onItemSelected: (item) {
                      Navigator.pop(drawerCtx);
                      _handleSidebarItemSelected(item);
                    },
                  ),
                ),
              ),
            )
          : null,
      appBar: AppBar(
        backgroundColor: AppBackgroundController.sidebarColor(),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        // Com fundo personalizado, a linha que separa o menu do miolo
        // continua por baixo da barra do topo.
        shape: hasCustomBg && !isMobile
            ? const Border(
                bottom: BorderSide(color: Color(0xFF1E293B), width: 1),
              )
            : null,
        foregroundColor: Colors.white,
        elevation: 0,
        toolbarHeight: isMobile ? null : 64,
        centerTitle: isNativeMobileApp ? true : null,
        titleSpacing: isNativeMobileApp ? null : 0,
        leading: Builder(
          builder: (appBarCtx) => IconButton(
            tooltip: isMobile
                ? 'Abrir Menu'
                : (_isSidebarCollapsed
                    ? 'Expandir Menu Lateral'
                    : 'Recolher Menu Lateral'),
            icon: Icon(
              isMobile
                  ? Icons.menu_rounded
                  : (_isSidebarCollapsed
                      ? Icons.menu_rounded
                      : Icons.menu_open_rounded),
              color: Colors.white,
              size: 22,
            ),
            onPressed: isMobile
                ? () => Scaffold.of(appBarCtx).openDrawer()
                : _toggleSidebar,
          ),
        ),
        title: isNativeMobileApp
            ? _buildClickableLogo(height: 48)
            : isMobile
                ? _buildClickableLogo(height: 35.2)
                : Row(
                    children: [
                      SizedBox(
                        width: _isSidebarCollapsed ? 184 : 200,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: _buildClickableLogo(height: 48.4),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              TopSearchBox(
                                onTap: _openGlobalSearch,
                                width: _isSidebarCollapsed ? 380 : 340,
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: 'Configurar atalhos do topo',
                                icon: const Icon(
                                  Icons.dashboard_customize_outlined,
                                  color: Color(0xFF93C5FD),
                                  size: 21,
                                ),
                                onPressed: () => TopShortcutsDialog.show(
                                  context,
                                  _topShortcutDefs(
                                    productsTitle: productsTitle,
                                    productsIcon: productsIcon,
                                  ),
                                ),
                              ),
                              ValueListenableBuilder<List<String>>(
                                valueListenable:
                                    TopShortcutsController.idsNotifier,
                                builder: (context, ids, _) {
                                  final defs = {
                                    for (final d in _topShortcutDefs(
                                      productsTitle: productsTitle,
                                      productsIcon: productsIcon,
                                    ))
                                      d.id: d,
                                  };
                                  final chosen = ids
                                      .where(defs.containsKey)
                                      .map((id) => defs[id]!)
                                      .toList();
                                  return Row(
                                    children: [
                                      for (var i = 0;
                                          i < chosen.length;
                                          i++) ...[
                                        if (i > 0) const _TopDivider(),
                                        if (i == 0) const SizedBox(width: 6),
                                        _QuickTopButton(
                                          label: chosen[i].label.toUpperCase(),
                                          icon: chosen[i].icon,
                                          color: chosen[i].color,
                                          onTap: chosen[i].onTap,
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
        actions: [
          if (isMobile)
            IconButton(
              tooltip: 'Busca Rápida Gold',
              icon: const Icon(Icons.search_rounded, color: Color(0xFFFBBF24)),
              onPressed: _openGlobalSearch,
            ),
          if (isNativeMobileApp)
            SizedBox(width: showNativeTrialRibbon ? 60 : 6)
          else ...[
            // Contador de Teste Grátis & Botão de Assinar Agora (Web / Desktop)
            if (!_isSuperMasterEmail &&
                _subscriptionInfo != null &&
                _subscriptionInfo!.isTrial) ...[
              Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timer_outlined,
                          size: 14, color: Color(0xFFF59E0B)),
                      const SizedBox(width: 5),
                      Text(
                        '${_subscriptionInfo!.remainingDays} dias de teste',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFF59E0B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Center(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    elevation: 2,
                  ),
                  onPressed: _openSubscriptionPlansDialog,
                  icon: const Icon(Icons.star_rounded,
                      size: 15, color: Color(0xFFFBBF24)),
                  label: Text(
                    'ASSINAR AGORA',
                    style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ] else if (_subscriptionInfo != null &&
                _subscriptionInfo!.isActive) ...[
              Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF10B981)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.verified_rounded,
                          size: 14, color: Color(0xFF10B981)),
                      const SizedBox(width: 5),
                      Text(
                        _subscriptionInfo!.isExpiringSoon
                            ? '${(_subscriptionInfo!.tierName ?? 'PRO').toUpperCase()} • ${_subscriptionInfo!.remainingDays}D RESTANTES'
                            : '${(_subscriptionInfo!.tierName ?? 'PRO').toUpperCase()} ATIVO',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _subscriptionInfo!.isExpiringSoon
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (_subscriptionInfo!.isExpiringSoon) ...[
                Center(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF59E0B),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                    ),
                    onPressed: _openSubscriptionPlansDialog,
                    icon: const Icon(Icons.workspace_premium_rounded, size: 14),
                    label: Text(
                      'RENOVAR',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ],
            if (ModuleScreenTipsCatalog.stepsFor(_activeItem).isNotEmpty)
              ValueListenableBuilder<bool>(
                valueListenable: FeatureTourSupportRegistry.tourEnabledNotifier,
                builder: (context, tourEnabled, _) {
                  if (!tourEnabled) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Tooltip(
                      message: 'Abrir Dicas da Tela deste módulo',
                      child: TextButton.icon(
                        onPressed: () => _moduleTourKey.currentState?.reopen(),
                        icon: const Icon(
                          Icons.lightbulb_outline_rounded,
                          color: Color(0xFFFBBF24),
                          size: 18,
                        ),
                        label: isMobile
                            ? const SizedBox.shrink()
                            : Text(
                                'Dicas da Tela',
                                style: GoogleFonts.inter(
                                  color: const Color(0xFFFDE68A),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                        style: TextButton.styleFrom(
                          backgroundColor:
                              const Color(0xFFF59E0B).withValues(alpha: 0.12),
                          padding: EdgeInsets.symmetric(
                            horizontal: isMobile ? 8 : 11,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(
                              color: const Color(0xFFF59E0B)
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            Builder(
              builder: (btnCtx) => IconButton(
                tooltip: 'Personalizar (tema e plano de fundo)',
                icon: const Icon(
                  Icons.palette_outlined,
                  color: Color(0xFF818CF8),
                  size: 22,
                ),
                onPressed: () => PersonalizationPanel.show(btnCtx),
              ),
            ),
            IconButton(
              tooltip: 'Sair do Sistema',
              icon: const Icon(Icons.logout_rounded, color: Color(0xFFF87171)),
              onPressed: () {
                Modular.to.navigate('/auth/login');
              },
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: isMobile
          ? NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.metrics.axis != Axis.vertical) return false;
                if (notification is ScrollUpdateNotification &&
                    notification.scrollDelta != null) {
                  final delta = notification.scrollDelta!;
                  final pixels = notification.metrics.pixels;
                  if (delta > 5 && pixels > 16 && !_isMobileNavMinimized) {
                    setState(() => _isMobileNavMinimized = true);
                  } else if ((delta < -5 || pixels <= 12) &&
                      _isMobileNavMinimized) {
                    setState(() => _isMobileNavMinimized = false);
                  }
                }
                return false;
              },
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Stack(
                    children: [
                      SizedBox(
                        width: constraints.maxWidth,
                        height: constraints.maxHeight,
                        child: _buildMioloWithModuleTips(),
                      ),
                    ],
                  );
                },
              ),
            )
          : Stack(
              children: [
                Row(
              children: [
                AppSidebar(
                  activeItem: _activeItem,
                  isCollapsed: _isSidebarCollapsed,
                  onToggleCollapse: _toggleSidebar,
                  productsTitle: productsTitle,
                  productsIcon: productsIcon,
                  currentUser: _currentUser,
                  subscriptionInfo: _subscriptionInfo,
                  monitoringAlertCount: _plantAlertCount,
                  onItemSelected: _handleSidebarItemSelected,
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SizedBox(
                        width: constraints.maxWidth,
                        height: constraints.maxHeight,
                        child: _buildMioloWithModuleTips(),
                      );
                    },
                  ),
                ),
              ],
            ),
              ],
            ),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _openGlobalSearch,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _openGlobalSearch,
      },
      child: Stack(
        children: [
          // Plano de fundo único atrás da barra do topo, menu lateral e miolo
          if (hasCustomBg) ...[
            Positioned.fill(
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
            const Positioned.fill(child: AppBackgroundLayer()),
          ],
          scaffoldWidget,
          if (showNativeTrialRibbon && !_isSubscriptionExpiredLocked)
            Positioned(
              top: 0,
              right: 0,
              child: _NativeTrialCornerRibbon(
                onTap: _openAnimatedSubscriptionDialog,
              ),
            ),
          if (_isSubscriptionExpiredLocked)
            _buildExpiredSubscriptionLockOverlay(),
        ],
      ),
    );
  }

  Widget _buildExpiredSubscriptionLockOverlay() {
    final email = _currentUser?.email ?? '';
    return Positioned.fill(
      child: Material(
        color: const Color(0xFF020617).withValues(alpha: 0.92),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.65),
                      blurRadius: 36,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Icon(
                        Icons.lock_clock_rounded,
                        color: Color(0xFFFBBF24),
                        size: 38,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Período Grátis Encerrado',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Seu período de avaliação gratuita ou plano para $email chegou ao fim. '
                      'Renove sua assinatura para continuar acessando clientes, propostas, contratos e o Estúdio Solar.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        color: const Color(0xFF94A3B8),
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _openSubscriptionPlansDialog,
                        icon: const Icon(Icons.workspace_premium_rounded,
                            size: 20),
                        label: Text(
                          'RENOVAR PLANO AGORA',
                          style: GoogleFonts.outfit(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFF59E0B),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_currentUser != null)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => SupportChatFab.openDirectSupportChat(
                            context,
                            _currentUser!,
                            initialTopic: 'Usuario com plano Vencido',
                          ),
                          icon: const Icon(Icons.support_agent_rounded, size: 18),
                          label: Text(
                            'Chat com Suporte',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF38BDF8),
                            side: const BorderSide(color: Color(0xFF0284C7)),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () async {
                        await _authRepo.logout();
                        if (!mounted) return;
                        Modular.to.navigate('/auth/login');
                      },
                      icon: const Icon(
                        Icons.logout_rounded,
                        size: 16,
                        color: Color(0xFFF87171),
                      ),
                      label: Text(
                        'Sair / Trocar de Conta',
                        style: GoogleFonts.inter(
                          color: const Color(0xFFF87171),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildClickableLogo({required double height}) {
    return Tooltip(
      message: 'Ir para o Início',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _handleSidebarItemSelected(AppSidebarItem.dashboard),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: TaosLogo(height: height),
          ),
        ),
      ),
    );
  }

  void _openGlobalSearch() {
    showDialog(
      context: context,
      builder: (_) => GlobalSearchDialog(
        currentUser: _currentUser,
        onNavigate: (section) {
          setState(() => _activeItem = section);
        },
      ),
    );
  }

  Widget? _buildMobileBottomNavBar({required IconData productsIcon}) {
    final canViewProducts = _currentUser?.canViewProducts ?? false;
    final canViewProposals = _currentUser?.canViewProposals ?? false;
    final canViewClients = _currentUser?.canViewClients ?? false;
    final canViewContracts = _currentUser?.canViewContracts ?? false;

    final entries = <({
      AppSidebarItem item,
      IconData icon,
      IconData selectedIcon,
      String label
    })>[
      (
        item: AppSidebarItem.dashboard,
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        label: 'Início',
      ),
      if (canViewProducts)
        (
          item: AppSidebarItem.products,
          icon: productsIcon,
          selectedIcon: productsIcon,
          label: 'Usinas',
        ),
      if (canViewProposals)
        (
          item: AppSidebarItem.proposals,
          icon: Icons.description_outlined,
          selectedIcon: Icons.description_rounded,
          label: 'Propostas',
        ),
      if (canViewClients)
        (
          item: AppSidebarItem.clients,
          icon: Icons.people_outline_rounded,
          selectedIcon: Icons.people_rounded,
          label: 'Clientes',
        ),
      if (canViewContracts)
        (
          item: AppSidebarItem.contracts,
          icon: Icons.gavel_rounded,
          selectedIcon: Icons.gavel_rounded,
          label: 'Contratos',
        ),
    ];

    if (entries.length < 2) return null;

    final matchedIdx = entries.indexWhere((e) => e.item == _activeItem);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final bottomPadding = bottomInset > 0
        ? (_isMobileNavMinimized
            ? (bottomInset * 0.30).clamp(8.0, 12.0)
            : (bottomInset * 0.44).clamp(12.0, 16.0))
        : (_isMobileNavMinimized ? 6.0 : 10.0);

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomPadding),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _isMobileNavMinimized
            ? Center(
                key: const ValueKey('nav-minimized'),
                heightFactor: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Material(
                      color: isDark
                          ? const Color(0xFF0F172A).withValues(alpha: 0.72)
                          : Colors.white.withValues(alpha: 0.8),
                      child: InkWell(
                        onTap: () =>
                            setState(() => _isMobileNavMinimized = false),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 56,
                          height: 32,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.16)
                                  : Colors.black.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 22,
                            color: isDark
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF0284C7),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : ClipRRect(
                key: const ValueKey('nav-expanded'),
                borderRadius: BorderRadius.circular(34),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    height: 64,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A).withValues(alpha: 0.72)
                          : Colors.white.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(34),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.black.withValues(alpha: 0.08),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: isDark ? 0.35 : 0.12),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        for (int i = 0; i < entries.length; i++)
                          Expanded(
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () =>
                                    _handleSidebarItemSelected(entries[i].item),
                                borderRadius: BorderRadius.circular(28),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: i == matchedIdx
                                        ? (isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.14)
                                            : const Color(0xFF0EA5E9)
                                                .withValues(alpha: 0.14))
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(28),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        i == matchedIdx
                                            ? entries[i].selectedIcon
                                            : entries[i].icon,
                                        size: 22,
                                        color: i == matchedIdx
                                            ? (isDark
                                                ? const Color(0xFF38BDF8)
                                                : const Color(0xFF0284C7))
                                            : (isDark
                                                ? const Color(0xFFCBD5E1)
                                                : const Color(0xFF475569)),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        entries[i].label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 10,
                                          fontWeight: i == matchedIdx
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: i == matchedIdx
                                              ? (isDark
                                                  ? Colors.white
                                                  : const Color(0xFF0284C7))
                                              : (isDark
                                                  ? const Color(0xFFCBD5E1)
                                                  : const Color(0xFF475569)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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

  void _handleSidebarItemSelected(AppSidebarItem item) {
    if (item == AppSidebarItem.products &&
        _preferredSector == ProductSector.solarPlant) {
      _showSolarCatalogMenuDialog();
      return;
    }
    setState(() {
      _isMobileNavMinimized = false;
      _activeItem = item;
    });
  }

  Future<void> _showSolarCatalogMenuDialog() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chosen = await showDialog<SolarCatalogViewFilter>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 440,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.solar_power_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Usinas Solares & Equipamentos',
                          style: GoogleFonts.outfit(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'Escolha o que deseja gerenciar no catálogo',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(
                      Icons.close_rounded,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _buildSolarMenuOption(
                ctx: ctx,
                isDark: isDark,
                filter: SolarCatalogViewFilter.plants,
                icon: Icons.solar_power_rounded,
                color: const Color(0xFFD97706),
                title: 'Usinas',
                subtitle: 'Usinas solares completas e kits fotovoltaicos',
              ),
              const SizedBox(height: 10),
              _buildSolarMenuOption(
                ctx: ctx,
                isDark: isDark,
                filter: SolarCatalogViewFilter.modules,
                icon: Icons.grid_view_rounded,
                color: const Color(0xFFF59E0B),
                title: 'Módulos',
                subtitle: 'Painéis e placas fotovoltaicas (cadastrar e editar)',
              ),
              const SizedBox(height: 10),
              _buildSolarMenuOption(
                ctx: ctx,
                isDark: isDark,
                filter: SolarCatalogViewFilter.inverters,
                icon: Icons.offline_bolt_rounded,
                color: const Color(0xFF0284C7),
                title: 'Inversores',
                subtitle:
                    'Inversores string e microinversores (cadastrar e editar)',
              ),
              const SizedBox(height: 10),
              _buildSolarMenuOption(
                ctx: ctx,
                isDark: isDark,
                filter: SolarCatalogViewFilter.otherItems,
                icon: Icons.handyman_rounded,
                color: const Color(0xFF6366F1),
                title: 'Outros Itens',
                subtitle:
                    'Estruturas, cabos, conectores, baterias e acessórios',
              ),
            ],
          ),
        ),
      ),
    );

    if (chosen != null && mounted) {
      setState(() {
        _pendingNewSolarPlant = false;
        _solarCatalogFilter = chosen;
        _activeItem = AppSidebarItem.products;
      });
    }
  }

  Widget _buildSolarMenuOption({
    required BuildContext ctx,
    required bool isDark,
    required SolarCatalogViewFilter filter,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop(ctx, filter),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 15,
                color:
                    isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _quickNewSolarPlant() {
    setState(() {
      _solarCatalogFilter = SolarCatalogViewFilter.plants;
      _pendingNewSolarPlant = true;
      _activeItem = AppSidebarItem.products;
    });
  }

  void _quickNewProposal() {
    setState(() {
      _pendingNewProposal = true;
      _activeItem = AppSidebarItem.proposals;
    });
  }

  void _quickNewClient() {
    showDialog(
      context: context,
      builder: (_) => ClientFormDialog(
        currentUser: _currentUser,
        onClientSaved: (saved) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Cliente "${saved.name}" salvo com sucesso!'),
              backgroundColor: const Color(0xFF10B981),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  Widget _buildMioloWithModuleTips() {
    final tips = ModuleScreenTipsCatalog.stepsFor(_activeItem);
    if (tips.isEmpty) {
      return _buildMiolo();
    }
    return ValueListenableBuilder<bool>(
      valueListenable: FeatureTourSupportRegistry.tourEnabledNotifier,
      builder: (context, tourEnabled, _) {
        if (!tourEnabled) {
          return _buildMiolo();
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: FeatureGuidedTourBanner(
                key: _moduleTourKey,
                tourKey: 'module_tour_${_activeItem.name}',
                steps: tips,
                onSupportChatTap: _currentUser != null
                    ? () => SupportChatFab.openDirectSupportChat(
                        context, _currentUser!)
                    : null,
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, inner) {
                  return SizedBox(
                    width: inner.maxWidth,
                    height: inner.maxHeight,
                    child: _buildMiolo(),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMiolo() {
    final canViewClients = _currentUser?.canViewClients ?? false;
    final canViewProducts = _currentUser?.canViewProducts ?? false;
    final canViewSuppliers = _currentUser?.canViewSuppliers ?? false;
    final canViewProposals = _currentUser?.canViewProposals ?? false;
    final canViewContracts = _currentUser?.canViewContracts ?? false;
    final canManageUsers = _currentUser?.canManageUsers ?? false;
    final canManageSettings = _currentUser?.canManageSettings ?? false;

    if (_currentUser?.isHomologationRequester == true) {
      return HomologationView(currentUser: _currentUser);
    }
    switch (_activeItem) {
      case AppSidebarItem.homologation:
        return HomologationView(currentUser: _currentUser);
      case AppSidebarItem.dashboard:
        if (_currentUser?.isSuperAdmin == true) {
          return _SuperAdminMasterDashboard(
            currentUser: _currentUser!,
            onNavigate: (item) => setState(() => _activeItem = item),
          );
        }
        if (_currentUser?.isAdmin == true ||
            _currentUser?.isManager == true ||
            _currentUser?.canViewAllProposals == true) {
          return _CompanyExecutiveDashboard(
            currentUser: _currentUser!,
            onNavigate: (item) => setState(() => _activeItem = item),
          );
        }
        return const Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(32.0),
            child: _WelcomeCard(),
          ),
        );
      case AppSidebarItem.clients:
        if (!canViewClients) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return ClientsView(currentUser: _currentUser);
      case AppSidebarItem.products:
        if (!canViewProducts) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return ProductsView(
          currentUser: _currentUser,
          onProceedToProposal: _navigateToProposalWithItem,
          startWithNewSolarPlant: _pendingNewSolarPlant,
          solarCatalogFilter: _solarCatalogFilter,
          onConsumeStartFlag: () {
            if (_pendingNewSolarPlant && mounted) {
              setState(() => _pendingNewSolarPlant = false);
            }
          },
        );
      case AppSidebarItem.suppliers:
        if (!canViewSuppliers) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return SuppliersView(currentUser: _currentUser);
      case AppSidebarItem.proposals:
        if (!canViewProposals) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return ProposalsView(
          currentUser: _currentUser,
          initialItem: _pendingProposalItem,
          initialClient: _pendingProposalClient,
          initialRoofStudy: _pendingRoofStudy,
          startWithNewProposal: _pendingNewProposal,
          onConsumeStartFlag: () {
            if (_pendingNewProposal && mounted) {
              setState(() => _pendingNewProposal = false);
            }
          },
          onClearInitialItem: () => setState(() {
            _pendingProposalItem = null;
            _pendingProposalClient = null;
            _pendingRoofStudy = null;
          }),
        );
      case AppSidebarItem.technicalVisits:
        return TechnicalVisitsView(
          currentUser: _currentUser,
          onCreateProposalFromVisit: (_) {
            setState(() => _activeItem = AppSidebarItem.proposals);
          },
        );
      case AppSidebarItem.roofScans:
        return RoofScansView(currentUser: _currentUser);
      case AppSidebarItem.roofStudies:
        return RoofStudiesView(
          currentUser: _currentUser,
          onProceedToProposal: _navigateToProposalWithItem,
        );
      case AppSidebarItem.contracts:
        if (!canViewContracts) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return ContractsView(currentUser: _currentUser);
      case AppSidebarItem.sites:
        return SiteBuilderView(currentUser: _currentUser);
      case AppSidebarItem.solarCredits:
        if (!UserModel.isMasterEmail(_currentUser?.email)) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return SolarCreditsView(currentUser: _currentUser);
      case AppSidebarItem.finance:
        return FinanceView(currentUser: _currentUser);
      case AppSidebarItem.invoices:
        return InvoicesView(currentUser: _currentUser);
      case AppSidebarItem.monitoring:
        return MonitoringView(currentUser: _currentUser);
      case AppSidebarItem.masterAiQuotas:
        if (!UserModel.isMasterEmail(_currentUser?.email)) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return MasterAiQuotasView(currentUser: _currentUser);
      case AppSidebarItem.marketingStudio:
        if (!UserModel.isMasterEmail(_currentUser?.email)) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return MasterPromoStudioView(currentUser: _currentUser);
      case AppSidebarItem.users:
        if (!canManageUsers) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return UsersView(
          currentUser: _currentUser,
          initialSortByHighestConsumption: _usersSortByHighestConsumption,
        );
      case AppSidebarItem.settings:
        if (!canManageSettings) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32.0),
              child: _WelcomeCard(),
            ),
          );
        }
        return SettingsView(onSectorChanged: _loadPreferredSector);
    }
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard();

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      constraints: const BoxConstraints(maxWidth: 600),
      padding: EdgeInsets.all(isMobile ? 24.0 : 40.0),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
        border:
            Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.all(isMobile ? 16 : 20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFEEF2FF),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.waving_hand_rounded,
              color: AppColors.primary,
              size: isMobile ? 36 : 48,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Boas-vindas ao TAOS CRM!',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: isMobile ? 22 : 28,
              fontWeight: FontWeight.bold,
              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Você está autenticado no painel principal. Utilize o menu lateral para navegar entre as seções do sistema.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: isMobile ? 14 : 16,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0B1120) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: isDark ? AppColors.darkBorder : Colors.transparent),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  'Sistema Online & Conectado',
                  style: GoogleFonts.inter(
                    fontSize: isMobile ? 12.5 : 14,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : const Color(0xFF334155),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PAINEL DE CONTROLE GERAL / MASTER AUDIT DASHBOARD (SUPER ADMIN)
// ─────────────────────────────────────────────────────────────────────────────
class _SuperAdminMasterDashboard extends StatefulWidget {
  final UserModel currentUser;
  final void Function(AppSidebarItem) onNavigate;

  const _SuperAdminMasterDashboard({
    required this.currentUser,
    required this.onNavigate,
  });

  @override
  State<_SuperAdminMasterDashboard> createState() =>
      _SuperAdminMasterDashboardState();
}

class _SuperAdminMasterDashboardState
    extends State<_SuperAdminMasterDashboard> {
  late final AuthRepository _authRepo;
  late final ProposalRepository _proposalRepo;
  late final ProductRepository _productRepo;
  late final ContractRepository _contractRepo;
  late final ClientRepository _clientRepo;

  @override
  void initState() {
    super.initState();
    try {
      _authRepo = Modular.get<AuthRepository>();
    } catch (_) {
      _authRepo = AuthRepository();
    }
    try {
      _proposalRepo = Modular.get<ProposalRepository>();
    } catch (_) {
      _proposalRepo = ProposalRepository();
    }
    try {
      _productRepo = Modular.get<ProductRepository>();
    } catch (_) {
      _productRepo = ProductRepository();
    }
    try {
      _contractRepo = Modular.get<ContractRepository>();
    } catch (_) {
      _contractRepo = ContractRepository();
    }
    try {
      _clientRepo = Modular.get<ClientRepository>();
    } catch (_) {
      _clientRepo = ClientRepository();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;

    return StreamBuilder<List<UserModel>>(
      stream: _authRepo.getUsersStream(isSuperAdmin: true),
      builder: (context, userSnap) {
        return StreamBuilder<List<ProposalModel>>(
          stream: _proposalRepo.getProposalsStream(isSuperAdmin: true),
          builder: (context, propSnap) {
            return StreamBuilder<List<ProductModel>>(
              stream: _productRepo.getProductsStream(isSuperAdmin: true),
              builder: (context, prodSnap) {
                return StreamBuilder<List<ContractModel>>(
                  stream: _contractRepo.getContractsStream(isSuperAdmin: true),
                  builder: (context, contSnap) {
                    return StreamBuilder<List<ClientModel>>(
                      stream: _clientRepo.getClientsStream(isSuperAdmin: true),
                      builder: (context, clientSnap) {
                        final users = userSnap.data ?? [];
                        final proposals = propSnap.data ?? [];
                        final products = prodSnap.data ?? [];
                        final contracts = contSnap.data ?? [];
                        final clients = clientSnap.data ?? [];

                        final adminsCount = users
                            .where((u) => u.isAdmin || u.isSuperAdmin)
                            .length;
                        final totalRevenue = proposals.fold<double>(
                          0.0,
                          (acc, p) => acc + p.totalAmount,
                        );

                        return SingleChildScrollView(
                          padding: EdgeInsets.all(isMobile ? 16 : 32),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ── Header Master ───────────────────────────
                              Container(
                                padding: EdgeInsets.all(isMobile ? 18 : 24),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF0F172A),
                                      Color(0xFF1E293B),
                                      Color(0xFF312E81)
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.15),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF6366F1)
                                            .withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: const Color(0xFF818CF8)
                                              .withValues(alpha: 0.4),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.admin_panel_settings_rounded,
                                        color: Color(0xFFA5B4FC),
                                        size: 32,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                'Painel',
                                                style: GoogleFonts.outfit(
                                                  fontSize: isMobile ? 18 : 22,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFF7E22CE),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  'SUPER ADMIN',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Visão global consolidada de todos os usuários, propostas e movimentações do sistema em tempo real.',
                                            style: GoogleFonts.inter(
                                              fontSize: isMobile ? 12 : 13.5,
                                              color: const Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 24),

                              // ── KPIs Globais em Grade ─────────────────────
                              Wrap(
                                spacing: 16,
                                runSpacing: 16,
                                children: [
                                  _KpiCard(
                                    title: 'ADMINISTRADORES',
                                    value: '$adminsCount',
                                    subtitle: 'Contas & Empresas Ativas',
                                    icon: Icons.shield_rounded,
                                    color: const Color(0xFFF59E0B),
                                    isMobile: isMobile,
                                    onTap: () =>
                                        widget.onNavigate(AppSidebarItem.users),
                                  ),
                                  _KpiCard(
                                    title: 'TOTAL DE USUÁRIOS',
                                    value: '${users.length}',
                                    subtitle:
                                        '${users.length - adminsCount} operadores vinculados',
                                    icon: Icons.people_alt_rounded,
                                    color: const Color(0xFF6366F1),
                                    isMobile: isMobile,
                                    onTap: () =>
                                        widget.onNavigate(AppSidebarItem.users),
                                  ),
                                  _KpiCard(
                                    title: 'PROPOSTAS EMITIDAS',
                                    value: '${proposals.length}',
                                    subtitle: 'No funil e relatórios',
                                    icon: Icons.description_rounded,
                                    color: const Color(0xFF0284C7),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.proposals),
                                  ),
                                  _KpiCard(
                                    title: 'VOLUME DE NEGÓCIOS',
                                    value:
                                        'R\$ ${_formatCurrency(totalRevenue)}',
                                    subtitle: 'Em propostas geradas',
                                    icon: Icons.payments_rounded,
                                    color: const Color(0xFF10B981),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.proposals),
                                  ),
                                  _KpiCard(
                                    title: 'CLIENTES CADASTRADOS',
                                    value: '${clients.length}',
                                    subtitle: 'Pessoas Físicas e Jurídicas',
                                    icon: Icons.person_pin_circle_rounded,
                                    color: const Color(0xFF8B5CF6),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.clients),
                                  ),
                                  _KpiCard(
                                    title: 'CATÁLOGO & USINAS',
                                    value: '${products.length}',
                                    subtitle: 'Equipamentos e kits',
                                    icon: Icons.solar_power_rounded,
                                    color: const Color(0xFFEA580C),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.products),
                                  ),
                                  _NewUsersKpiPanel(
                                    users: users,
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.users),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 28),

                              // ── Ranking Geral de Vendedores & Operadores ───
                              _TeamPerformanceRankingCard(
                                users: users,
                                proposals: proposals,
                                products: products,
                                contracts: contracts,
                                currentUser: widget.currentUser,
                                onOpenDossier: (u) {
                                  showDialog(
                                    context: context,
                                    builder: (ctx) => UserDossierDialog(
                                      user: u,
                                      currentUser: widget.currentUser,
                                    ),
                                  );
                                },
                              ),

                              const SizedBox(height: 28),

                              // ── Feed de Auditoria em Tempo Real ────────────
                              if (isMobile) ...[
                                _RecentProposalsAuditCard(
                                  proposals: proposals,
                                  onViewAll: () => widget
                                      .onNavigate(AppSidebarItem.proposals),
                                ),
                                const SizedBox(height: 16),
                                _RecentClientsAuditCard(
                                  clients: clients,
                                  onViewAll: () =>
                                      widget.onNavigate(AppSidebarItem.clients),
                                ),
                              ] else ...[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: _RecentProposalsAuditCard(
                                        proposals: proposals,
                                        onViewAll: () => widget.onNavigate(
                                            AppSidebarItem.proposals),
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      flex: 2,
                                      child: _RecentClientsAuditCard(
                                        clients: clients,
                                        onViewAll: () => widget
                                            .onNavigate(AppSidebarItem.clients),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  String _formatCurrency(double val) {
    if (val >= 1000000) {
      return '${(val / 1000000).toStringAsFixed(2).replaceAll('.', ',')}M';
    }
    if (val >= 1000) {
      return '${(val / 1000).toStringAsFixed(1).replaceAll('.', ',')}k';
    }
    return val.toStringAsFixed(2).replaceAll('.', ',');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD DE KPI INDIVIDUAL
// ─────────────────────────────────────────────────────────────────────────────
class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool isMobile;
  final VoidCallback onTap;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.isMobile,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: isMobile ? double.infinity : 260,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                value,
                style: GoogleFonts.outfit(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  color: const Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewUsersKpiPanel extends StatelessWidget {
  final List<UserModel> users;
  final bool isMobile;
  final VoidCallback onTap;

  const _NewUsersKpiPanel({
    required this.users,
    required this.isMobile,
    required this.onTap,
  });

  String _resolveNicheLabel(Map<String, dynamic>? companyData) {
    final raw = companyData?['preferredSector'] as String?;
    if (raw == null || raw.trim().isEmpty) return 'Não definido';
    for (final sector in ProductSector.values) {
      if (sector.name == raw.trim()) return sector.title;
    }
    return raw.trim();
  }

  ({String label, Color bg, Color fg}) _resolvePlanStatus(
    UserModel user,
    Map<String, dynamic>? companyData,
  ) {
    if (UserModel.isMasterEmail(user.email)) {
      return (
        label: 'MASTER',
        bg: const Color(0xFFEDE9FE),
        fg: const Color(0xFF6D28D9),
      );
    }
    final status = (companyData?['subscriptionStatus'] as String? ?? '')
        .toLowerCase()
        .trim();
    final plan = (companyData?['subscriptionPlan'] as String? ?? '')
        .toLowerCase()
        .trim();

    if (status == 'active' && plan != 'trial') {
      final planTag = plan == 'annual'
          ? 'Anual'
          : (plan == 'semiannual' ? 'Semestral' : 'Mensal');
      return (
        label: 'PAGANDO ($planTag)',
        bg: const Color(0xFFD1FAE5),
        fg: const Color(0xFF047857),
      );
    }
    if (status == 'expired') {
      return (
        label: 'EXPIRADO',
        bg: const Color(0xFFFEE2E2),
        fg: const Color(0xFFDC2626),
      );
    }
    return (
      label: 'GRÁTIS (Trial)',
      bg: const Color(0xFFE0F2FE),
      fg: const Color(0xFF0369A1),
    );
  }

  ({String label, IconData icon, Color bg, Color fg})? _resolveNewBadge(
    DateTime createdAt,
    DateTime now,
  ) {
    final diff = now.difference(createdAt);
    final isToday = createdAt.year == now.year &&
        createdAt.month == now.month &&
        createdAt.day == now.day;
    if (isToday || diff.inHours < 24) {
      return (
        label: 'NOVO • HOJE',
        icon: Icons.fiber_new_rounded,
        bg: const Color(0xFFD1FAE5),
        fg: const Color(0xFF047857),
      );
    }
    if (diff.inDays <= 7) {
      return (
        label: 'NOVO • SEMANA',
        icon: Icons.auto_awesome_rounded,
        bg: const Color(0xFFFEF3C7),
        fg: const Color(0xFFB45309),
      );
    }
    if (diff.inDays <= 30) {
      return (
        label: 'NOVO • MÊS',
        icon: Icons.schedule_rounded,
        bg: const Color(0xFFEEF2FF),
        fg: const Color(0xFF4F46E5),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sortedUsers = List<UserModel>.from(users)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final todayCount = sortedUsers.where((u) {
      final isToday = u.createdAt.year == now.year &&
          u.createdAt.month == now.month &&
          u.createdAt.day == now.day;
      return isToday || now.difference(u.createdAt).inHours < 24;
    }).length;
    final weekCount = sortedUsers
        .where((u) => now.difference(u.createdAt).inDays <= 7)
        .length;

    return Container(
      width: isMobile ? double.infinity : 536,
      height: isMobile ? 220 : 149,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('companies').snapshots(),
        builder: (context, compSnap) {
          final Map<String, Map<String, dynamic>> companiesById = {};
          if (compSnap.hasData) {
            for (final doc in compSnap.data!.docs) {
              companiesById[doc.id] = doc.data();
            }
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        'NOVOS USUÁRIOS',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${sortedUsers.length}',
                          style: GoogleFonts.inter(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF4F46E5),
                          ),
                        ),
                      ),
                      if (todayCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1FAE5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.fiber_new_rounded,
                                  size: 12, color: Color(0xFF047857)),
                              const SizedBox(width: 3),
                              Text(
                                '+$todayCount hoje',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF047857),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (weekCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.auto_awesome_rounded,
                                  size: 11, color: Color(0xFFB45309)),
                              const SizedBox(width: 3),
                              Text(
                                '+$weekCount na semana',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFFB45309),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      child: Text(
                        'Ver todos →',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF4F46E5),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: sortedUsers.isEmpty
                    ? Center(
                        child: Text(
                          'Nenhum usuário cadastrado ainda.',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFF94A3B8),
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: sortedUsers.length,
                        separatorBuilder: (_, __) => const Divider(
                          height: 8,
                          thickness: 0.6,
                          color: Color(0xFFF1F5F9),
                        ),
                        itemBuilder: (context, idx) {
                          final u = sortedUsers[idx];
                          final cid = (u.companyId != null &&
                                  u.companyId!.isNotEmpty)
                              ? u.companyId!
                              : u.uid;
                          final compData =
                              companiesById[cid] ?? companiesById[u.uid];
                          final niche = _resolveNicheLabel(compData);
                          final plan = _resolvePlanStatus(u, compData);
                          final newBadge = _resolveNewBadge(u.createdAt, now);

                          return InkWell(
                            onTap: onTap,
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor: newBadge != null
                                        ? newBadge.bg
                                        : const Color(0xFFEEF2FF),
                                    child: Text(
                                      u.name.isNotEmpty
                                          ? u.name[0].toUpperCase()
                                          : 'U',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: newBadge != null
                                            ? newBadge.fg
                                            : const Color(0xFF4F46E5),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 4,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                u.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.inter(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: const Color(0xFF0F172A),
                                                ),
                                              ),
                                            ),
                                            if (newBadge != null) ...[
                                              const SizedBox(width: 5),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 1.5),
                                                decoration: BoxDecoration(
                                                  color: newBadge.bg,
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(newBadge.icon,
                                                        size: 10,
                                                        color: newBadge.fg),
                                                    const SizedBox(width: 2),
                                                    Text(
                                                      newBadge.label,
                                                      style: GoogleFonts.inter(
                                                        fontSize: 8.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: newBadge.fg,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        Text(
                                          u.email,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.inter(
                                            fontSize: 10,
                                            color: const Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      niche,
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF334155),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: plan.bg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      plan.label,
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: plan.fg,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PaginationBar extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final int totalItems;
  final int pageSize;
  final ValueChanged<int> onPageChanged;

  const _PaginationBar({
    required this.currentPage,
    required this.totalPages,
    required this.totalItems,
    required this.pageSize,
    required this.onPageChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (totalItems <= pageSize) return const SizedBox.shrink();
    final start = currentPage * pageSize + 1;
    final end = ((currentPage + 1) * pageSize).clamp(1, totalItems);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Text(
              'Mostrando $start–$end de $totalItems  •  Pág. ${currentPage + 1}/$totalPages',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: currentPage > 0
                      ? () => onPageChanged(currentPage - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded, size: 16),
                  label: const Text('Anterior'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: currentPage < totalPages - 1
                      ? () => onPageChanged(currentPage + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded, size: 16),
                  label: const Text('Próxima'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _RecentProposalsAuditCard extends StatefulWidget {
  final List<ProposalModel> proposals;
  final VoidCallback onViewAll;

  const _RecentProposalsAuditCard({
    required this.proposals,
    required this.onViewAll,
  });

  @override
  State<_RecentProposalsAuditCard> createState() =>
      _RecentProposalsAuditCardState();
}

class _RecentProposalsAuditCardState extends State<_RecentProposalsAuditCard> {
  static const int _pageSize = 10;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final total = widget.proposals.length;
    final totalPages = total == 0 ? 1 : (total / _pageSize).ceil();
    final safePage = _page.clamp(0, totalPages - 1);
    final recent =
        widget.proposals.skip(safePage * _pageSize).take(_pageSize).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.history_rounded,
                        size: 20, color: Color(0xFF6366F1)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Últimas Propostas Emitidas',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: widget.onViewAll,
                child: Text(
                  'Ver todas ↗',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Nenhuma proposta registrada no momento.',
                  style: GoogleFonts.inter(
                      color: const Color(0xFF94A3B8), fontSize: 13),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: recent.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: AppColors.divider),
              itemBuilder: (_, i) {
                final p = recent[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.insert_drive_file_outlined,
                            size: 18, color: Color(0xFF475569)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  p.proposalNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: const Color(0xFF0F172A)),
                                ),
                                if (p.createdByUserName?.isNotEmpty == true)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF2FF),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Por: ${p.createdByUserName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                          fontSize: 10,
                                          color: const Color(0xFF4F46E5),
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              p.clientName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                  fontSize: 12, color: const Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'R\$ ${p.totalAmount.toStringAsFixed(2).replaceAll('.', ',')}',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: const Color(0xFF10B981)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p.status.label,
                            style: GoogleFonts.inter(
                                fontSize: 11, color: const Color(0xFF94A3B8)),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          if (total > _pageSize)
            _PaginationBar(
              currentPage: safePage,
              totalPages: totalPages,
              totalItems: total,
              pageSize: _pageSize,
              onPageChanged: (p) => setState(() => _page = p),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD DE AUDITORIA DE CLIENTES RECENTES
// ─────────────────────────────────────────────────────────────────────────────
class _RecentClientsAuditCard extends StatefulWidget {
  final List<ClientModel> clients;
  final VoidCallback onViewAll;

  const _RecentClientsAuditCard({
    required this.clients,
    required this.onViewAll,
  });

  @override
  State<_RecentClientsAuditCard> createState() =>
      _RecentClientsAuditCardState();
}

class _RecentClientsAuditCardState extends State<_RecentClientsAuditCard> {
  static const int _pageSize = 10;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final total = widget.clients.length;
    final totalPages = total == 0 ? 1 : (total / _pageSize).ceil();
    final safePage = _page.clamp(0, totalPages - 1);
    final recent =
        widget.clients.skip(safePage * _pageSize).take(_pageSize).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.people_alt_outlined,
                      size: 20, color: Color(0xFF8B5CF6)),
                  const SizedBox(width: 8),
                  Text(
                    'Últimos Clientes',
                    style: GoogleFonts.outfit(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: widget.onViewAll,
                child: Text(
                  'Ver todos ↗',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Nenhum cliente cadastrado.',
                  style: GoogleFonts.inter(
                      color: const Color(0xFF94A3B8), fontSize: 13),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: recent.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: AppColors.divider),
              itemBuilder: (_, i) {
                final c = recent[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: const Color(0xFFF3E8FF),
                        child: Text(
                          c.name.isNotEmpty ? c.name[0].toUpperCase() : 'C',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: const Color(0xFF7E22CE),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.name,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: const Color(0xFF0F172A)),
                            ),
                            Text(
                              c.email.isNotEmpty ? c.email : (c.phone ?? ''),
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          c.type == ClientType.company ? 'PJ' : 'PF',
                          style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF475569)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          if (total > _pageSize)
            _PaginationBar(
              currentPage: safePage,
              totalPages: totalPages,
              totalItems: total,
              pageSize: _pageSize,
              onPageChanged: (p) => setState(() => _page = p),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PAINEL EXECUTIVO DA EMPRESA / GESTÃO COMERCIAL DA EQUIPE (ADMIN / GERENTE)
// ─────────────────────────────────────────────────────────────────────────────
class _CompanyExecutiveDashboard extends StatefulWidget {
  final UserModel currentUser;
  final void Function(AppSidebarItem) onNavigate;

  const _CompanyExecutiveDashboard({
    required this.currentUser,
    required this.onNavigate,
  });

  @override
  State<_CompanyExecutiveDashboard> createState() =>
      _CompanyExecutiveDashboardState();
}

class _CompanyExecutiveDashboardState
    extends State<_CompanyExecutiveDashboard> {
  late final AuthRepository _authRepo;
  late final ProposalRepository _proposalRepo;
  late final ProductRepository _productRepo;
  late final ContractRepository _contractRepo;
  late final ClientRepository _clientRepo;
  final _currency = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

  @override
  void initState() {
    super.initState();
    try {
      _authRepo = Modular.get<AuthRepository>();
    } catch (_) {
      _authRepo = AuthRepository();
    }
    try {
      _proposalRepo = Modular.get<ProposalRepository>();
    } catch (_) {
      _proposalRepo = ProposalRepository();
    }
    try {
      _productRepo = Modular.get<ProductRepository>();
    } catch (_) {
      _productRepo = ProductRepository();
    }
    try {
      _contractRepo = Modular.get<ContractRepository>();
    } catch (_) {
      _contractRepo = ContractRepository();
    }
    try {
      _clientRepo = Modular.get<ClientRepository>();
    } catch (_) {
      _clientRepo = ClientRepository();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    final cid = widget.currentUser.effectiveCompanyId;

    return StreamBuilder<List<UserModel>>(
      stream: _authRepo.getUsersStream(companyId: cid, isSuperAdmin: false),
      builder: (context, userSnap) {
        return StreamBuilder<List<ProposalModel>>(
          stream: _proposalRepo.getProposalsStream(
            companyId: cid,
            isSuperAdmin: false,
            isAllProposalsVisible: true,
          ),
          builder: (context, propSnap) {
            return StreamBuilder<List<ProductModel>>(
              stream: _productRepo.getProductsStream(
                companyId: cid,
                isSuperAdmin: false,
              ),
              builder: (context, prodSnap) {
                return StreamBuilder<List<ContractModel>>(
                  stream: _contractRepo.getContractsStream(
                    companyId: cid,
                    isSuperAdmin: false,
                  ),
                  builder: (context, contSnap) {
                    return StreamBuilder<List<ClientModel>>(
                      stream: _clientRepo.getClientsStream(
                        companyId: cid,
                        isSuperAdmin: false,
                      ),
                      builder: (context, clientSnap) {
                        final users = userSnap.data ?? [];
                        final proposals = propSnap.data ?? [];
                        final products = prodSnap.data ?? [];
                        final contracts = contSnap.data ?? [];
                        final clients = clientSnap.data ?? [];

                        final totalRevenue = proposals.fold<double>(
                            0.0, (acc, p) => acc + p.totalAmount);
                        final closedProposals = proposals
                            .where((p) => p.status == ProposalStatus.closed)
                            .toList();
                        final closedRevenue = closedProposals.fold<double>(
                            0.0, (acc, p) => acc + p.totalAmount);
                        final conversionRate = proposals.isEmpty
                            ? 0.0
                            : (closedProposals.length / proposals.length) * 100;
                        final solarPlants = products
                            .where((p) =>
                                p.sector == ProductSector.solarPlant ||
                                p.isSolarPlantKit)
                            .toList();
                        final totalKwp = solarPlants.fold<double>(
                            0.0, (acc, p) => acc + (p.solarKilowatts ?? 0.0));
                        final signedContracts = contracts
                            .where((c) => c.status == ContractStatus.signed)
                            .toList();

                        return SingleChildScrollView(
                          padding: EdgeInsets.all(isMobile ? 16 : 32),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ── Header Executivo da Empresa ────────────────
                              Container(
                                padding: EdgeInsets.all(isMobile ? 18 : 24),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF0F172A),
                                      Color(0xFF1E293B),
                                      Color(0xFF1E1B4B)
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.15),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF6366F1)
                                            .withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: const Color(0xFF818CF8)
                                              .withValues(alpha: 0.4),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.analytics_rounded,
                                        color: Color(0xFFA5B4FC),
                                        size: 32,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  'Painel Executivo da Empresa',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: GoogleFonts.outfit(
                                                    fontSize:
                                                        isMobile ? 18 : 22,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFF6366F1),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  widget.currentUser.isAdmin
                                                      ? 'ADMINISTRADOR'
                                                      : 'GERENTE COMERCIAL',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Acompanhe o desempenho, faturamento e ranking de vendas de toda a sua equipe em tempo real.',
                                            style: GoogleFonts.inter(
                                              fontSize: isMobile ? 12 : 13.5,
                                              color: const Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 24),

                              // ── KPIs da Empresa ────────────────────────────
                              Wrap(
                                spacing: 16,
                                runSpacing: 16,
                                children: [
                                  _KpiCard(
                                    title: 'VENDAS FECHADAS (GANHAS)',
                                    value: _formatCurrency(closedRevenue),
                                    subtitle:
                                        '${closedProposals.length} propostas ganhas',
                                    icon: Icons.verified_rounded,
                                    color: const Color(0xFF10B981),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.proposals),
                                  ),
                                  _KpiCard(
                                    title: 'TOTAL EM PROPOSTAS',
                                    value: _formatCurrency(totalRevenue),
                                    subtitle:
                                        '${proposals.length} orçamentos emitidos',
                                    icon: Icons.receipt_long_rounded,
                                    color: const Color(0xFF6366F1),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.proposals),
                                  ),
                                  _KpiCard(
                                    title: 'TAXA DE CONVERSÃO',
                                    value:
                                        '${conversionRate.toStringAsFixed(1)}%',
                                    subtitle: 'Aprovação geral da equipe',
                                    icon: Icons.trending_up_rounded,
                                    color: const Color(0xFF0284C7),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.proposals),
                                  ),
                                  _KpiCard(
                                    title: 'POTÊNCIA OFERTADA',
                                    value: '${totalKwp.toStringAsFixed(1)} kWp',
                                    subtitle:
                                        '${solarPlants.length} usinas solares no catálogo',
                                    icon: Icons.solar_power_rounded,
                                    color: const Color(0xFFF59E0B),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.products),
                                  ),
                                  _KpiCard(
                                    title: 'CONTRATOS GERADOS',
                                    value: '${contracts.length}',
                                    subtitle:
                                        '${signedContracts.length} assinados / fechados',
                                    icon: Icons.gavel_rounded,
                                    color: const Color(0xFF8B5CF6),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.contracts),
                                  ),
                                  _KpiCard(
                                    title: 'CLIENTES NA CARTEIRA',
                                    value: '${clients.length}',
                                    subtitle: 'Cadastrados pela equipe',
                                    icon: Icons.person_pin_circle_rounded,
                                    color: const Color(0xFFEC4899),
                                    isMobile: isMobile,
                                    onTap: () => widget
                                        .onNavigate(AppSidebarItem.clients),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 28),

                              // ── Ranking de Performance da Equipe de Vendas ─
                              _TeamPerformanceRankingCard(
                                users: users,
                                proposals: proposals,
                                products: products,
                                contracts: contracts,
                                currentUser: widget.currentUser,
                                onOpenDossier: (u) {
                                  showDialog(
                                    context: context,
                                    builder: (ctx) => UserDossierDialog(
                                      user: u,
                                      currentUser: widget.currentUser,
                                    ),
                                  );
                                },
                              ),

                              const SizedBox(height: 28),

                              // ── Feed de Propostas e Clientes Recentes ──────
                              if (isMobile) ...[
                                _RecentProposalsAuditCard(
                                  proposals: proposals,
                                  onViewAll: () => widget
                                      .onNavigate(AppSidebarItem.proposals),
                                ),
                                const SizedBox(height: 16),
                                _RecentClientsAuditCard(
                                  clients: clients,
                                  onViewAll: () =>
                                      widget.onNavigate(AppSidebarItem.clients),
                                ),
                              ] else ...[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: _RecentProposalsAuditCard(
                                        proposals: proposals,
                                        onViewAll: () => widget.onNavigate(
                                            AppSidebarItem.proposals),
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      flex: 2,
                                      child: _RecentClientsAuditCard(
                                        clients: clients,
                                        onViewAll: () => widget
                                            .onNavigate(AppSidebarItem.clients),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  String _formatCurrency(double val) {
    if (val >= 1000000) {
      return 'R\$ ${(val / 1000000).toStringAsFixed(2).replaceAll('.', ',')}M';
    }
    if (val >= 1000) {
      return 'R\$ ${(val / 1000).toStringAsFixed(1).replaceAll('.', ',')}k';
    }
    return _currency.format(val);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD DE RANKING & PERFORMANCE DA EQUIPE DE VENDAS
// ─────────────────────────────────────────────────────────────────────────────
class _TeamPerformanceRankingCard extends StatefulWidget {
  final List<UserModel> users;
  final List<ProposalModel> proposals;
  final List<ProductModel> products;
  final List<ContractModel> contracts;
  final UserModel currentUser;
  final void Function(UserModel) onOpenDossier;

  const _TeamPerformanceRankingCard({
    required this.users,
    required this.proposals,
    required this.products,
    required this.contracts,
    required this.currentUser,
    required this.onOpenDossier,
  });

  @override
  State<_TeamPerformanceRankingCard> createState() =>
      _TeamPerformanceRankingCardState();
}

class _TeamPerformanceRankingCardState
    extends State<_TeamPerformanceRankingCard> {
  static const int _pageSize = 15;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final now = DateTime.now();

    // Estrutura de dados agregados por usuário
    final List<_UserSellerStats> statsList = widget.users.map((u) {
      final userProps = widget.proposals
          .where((p) =>
              p.createdByUserId == u.uid ||
              (p.createdByUserId == null && p.createdByUserName == u.name))
          .toList();
      final userClosed =
          userProps.where((p) => p.status == ProposalStatus.closed).toList();
      final userProducts = widget.products
          .where((p) =>
              p.createdByUserId == u.uid ||
              (p.createdByUserId == null && p.createdByUserName == u.name))
          .toList();
      final userSolar = userProducts
          .where(
              (p) => p.sector == ProductSector.solarPlant || p.isSolarPlantKit)
          .toList();
      final userContracts = widget.contracts
          .where((c) =>
              c.createdByUserId == u.uid ||
              (c.createdByUserId == null && c.createdByUserName == u.name))
          .toList();

      final totalPropsVal =
          userProps.fold<double>(0.0, (acc, p) => acc + p.totalAmount);
      final closedVal =
          userClosed.fold<double>(0.0, (acc, p) => acc + p.totalAmount);
      final totalKwp = userSolar.fold<double>(
          0.0, (acc, p) => acc + (p.solarKilowatts ?? 0.0));
      final conversion = userProps.isEmpty
          ? 0.0
          : (userClosed.length / userProps.length) * 100;

      return _UserSellerStats(
        user: u,
        proposalsCount: userProps.length,
        proposalsTotalValue: totalPropsVal,
        closedCount: userClosed.length,
        closedTotalValue: closedVal,
        solarPlantsCount: userSolar.length,
        totalKwp: totalKwp,
        contractsCount: userContracts.length,
        conversionRate: conversion,
      );
    }).toList();

    bool isUserOnline(UserModel u) {
      final last = u.lastLoginAt ?? u.updatedAt;
      return now.difference(last).inMinutes <= 20;
    }

    // Prioriza quem está online / mais usando o sistema (propostas, IA, vendas)
    statsList.sort((a, b) {
      final aOn = isUserOnline(a.user) ? 1 : 0;
      final bOn = isUserOnline(b.user) ? 1 : 0;
      if (bOn != aOn) return bOn.compareTo(aOn);
      final aProps = a.proposalsCount;
      final bProps = b.proposalsCount;
      if (bProps != aProps) return bProps.compareTo(aProps);
      final cmp = b.closedTotalValue.compareTo(a.closedTotalValue);
      if (cmp != 0) return cmp;
      return b.proposalsTotalValue.compareTo(a.proposalsTotalValue);
    });

    final totalItems = statsList.length;
    final totalPages = totalItems == 0 ? 1 : (totalItems / _pageSize).ceil();
    final safePage = _page.clamp(0, totalPages - 1);
    final pageItems =
        statsList.skip(safePage * _pageSize).take(_pageSize).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.emoji_events_rounded,
                    size: 22, color: Color(0xFFD97706)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Desempenho & Ranking da Equipe de Vendas',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      'Acompanhamento consolidado de propostas, usinas cadastradas, contratos e conversão por operador.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFC7D2FE)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.people_rounded,
                        size: 14, color: Color(0xFF4F46E5)),
                    const SizedBox(width: 6),
                    Text(
                      '${statsList.length} ${statsList.length == 1 ? "vendedor" : "vendedores"}',
                      style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF4338CA)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (statsList.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'Nenhum usuário cadastrado na equipe.',
                  style: GoogleFonts.inter(color: const Color(0xFF94A3B8)),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 880),
                child: DataTable(
                  horizontalMargin: 12,
                  columnSpacing: 14,
                  headingRowHeight: 40,
                  dataRowMinHeight: 52,
                  dataRowMaxHeight: 56,
                  headingRowColor:
                      WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                  columns: [
                    DataColumn(label: Text('RANK', style: _headerStyle())),
                    DataColumn(
                        label:
                            Text('VENDEDOR / OPERADOR', style: _headerStyle())),
                    DataColumn(
                        label: Text('PROPOSTAS (R\$)', style: _headerStyle())),
                    DataColumn(
                        label: Text('VENDAS GANHAS', style: _headerStyle())),
                    DataColumn(label: Text('POTÊNCIA', style: _headerStyle())),
                    DataColumn(label: Text('CONTRATOS', style: _headerStyle())),
                    DataColumn(label: Text('CONVERSÃO', style: _headerStyle())),
                    DataColumn(label: Text('IA HOJE', style: _headerStyle())),
                    DataColumn(label: Text('AÇÃO', style: _headerStyle())),
                  ],
                  rows: List.generate(pageItems.length, (index) {
                    final s = pageItems[index];
                    final rank = safePage * _pageSize + index + 1;
                    final online = isUserOnline(s.user);

                    Widget rankBadge;
                    if (rank == 1) {
                      rankBadge = Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6)),
                        child: const Text('🥇 1º',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Color(0xFFB45309))),
                      );
                    } else if (rank == 2) {
                      rankBadge = Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6)),
                        child: const Text('🥈 2º',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Color(0xFF475569))),
                      );
                    } else if (rank == 3) {
                      rankBadge = Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                            color: const Color(0xFFFFEDD5),
                            borderRadius: BorderRadius.circular(6)),
                        child: const Text('🥉 3º',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Color(0xFFC2410C))),
                      );
                    } else {
                      rankBadge = Text('$rankº',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF94A3B8)));
                    }

                    return DataRow(
                      cells: [
                        DataCell(rankBadge),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: const Color(0xFFEEF2FF),
                                child: Text(
                                  s.user.name.isNotEmpty
                                      ? s.user.name[0].toUpperCase()
                                      : 'U',
                                  style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary,
                                      fontSize: 11),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        s.user.name,
                                        style: GoogleFonts.inter(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                          color: const Color(0xFF0F172A),
                                        ),
                                      ),
                                      if (online) ...[
                                        const SizedBox(width: 6),
                                        Tooltip(
                                          message: 'Online recentemente',
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF10B981)
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(
                                                  width: 6,
                                                  height: 6,
                                                  decoration:
                                                      const BoxDecoration(
                                                    color: Color(0xFF10B981),
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Online',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        const Color(0xFF059669),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  Text(
                                    s.user.role.toUpperCase(),
                                    style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(currency.format(s.proposalsTotalValue),
                                  style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: const Color(0xFF0F172A))),
                              Text('${s.proposalsCount} orçamentos',
                                  style: GoogleFonts.inter(
                                      fontSize: 10.5,
                                      color: const Color(0xFF64748B))),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(currency.format(s.closedTotalValue),
                                  style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: const Color(0xFF10B981))),
                              Text('${s.closedCount} ganhas',
                                  style: GoogleFonts.inter(
                                      fontSize: 10.5,
                                      color: const Color(0xFF059669))),
                            ],
                          ),
                        ),
                        DataCell(
                          Text(
                            '${s.totalKwp.toStringAsFixed(1)} kWp',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: const Color(0xFFD97706)),
                          ),
                        ),
                        DataCell(
                          Text(
                            '${s.contractsCount}',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: const Color(0xFF6366F1)),
                          ),
                        ),
                        DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: s.conversionRate > 0
                                  ? const Color(0xFFDCFCE7)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${s.conversionRate.toStringAsFixed(1)}%',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: s.conversionRate > 0
                                    ? const Color(0xFF15803D)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ),
                        DataCell(
                          AiUsageBadge(user: s.user, compact: true),
                        ),
                        DataCell(
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => widget.onOpenDossier(s.user),
                              borderRadius: BorderRadius.circular(8),
                              child: Ink(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF6366F1)
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: const Color(0xFF6366F1)
                                          .withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.analytics_outlined,
                                        size: 14, color: Color(0xFF6366F1)),
                                    const SizedBox(width: 4),
                                    Text(
                                      'DOSSIÊ',
                                      style: GoogleFonts.inter(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF4F46E5)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          if (totalItems > _pageSize)
            _PaginationBar(
              currentPage: safePage,
              totalPages: totalPages,
              totalItems: totalItems,
              pageSize: _pageSize,
              onPageChanged: (p) => setState(() => _page = p),
            ),
        ],
      ),
    );
  }

  TextStyle _headerStyle() => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
        color: const Color(0xFF64748B),
      );
}

class _UserSellerStats {
  final UserModel user;
  final int proposalsCount;
  final double proposalsTotalValue;
  final int closedCount;
  final double closedTotalValue;
  final int solarPlantsCount;
  final double totalKwp;
  final int contractsCount;
  final double conversionRate;

  _UserSellerStats({
    required this.user,
    required this.proposalsCount,
    required this.proposalsTotalValue,
    required this.closedCount,
    required this.closedTotalValue,
    required this.solarPlantsCount,
    required this.totalKwp,
    required this.contractsCount,
    required this.conversionRate,
  });
}

class _TopDivider extends StatelessWidget {
  const _TopDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: const Color(0xFF334155),
    );
  }
}

class _QuickTopButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickTopButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 7),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FAIXA DIAGONAL ESTILO BANNER "DEBUG" DO FLUTTER — COROA + ASSINE NO TOPO
// ─────────────────────────────────────────────────────────────────────────────
class _NativeTrialCornerRibbon extends StatelessWidget {
  final VoidCallback onTap;

  const _NativeTrialCornerRibbon({
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _TopRightTriangleClipper(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: const SizedBox(
            width: 112,
            height: 112,
            child: CustomPaint(
              painter: _TrialDiagonalRibbonPainter(),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopRightTriangleClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _TrialDiagonalRibbonPainter extends CustomPainter {
  const _TrialDiagonalRibbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Rotaciona 45° colado exatamente no topo direito do app (igual Banner DEBUG)
    canvas.save();
    canvas.translate(size.width, 0);
    canvas.rotate(math.pi / 4);

    // Faixa diagonal ampliada para acomodar Coroa + ASSINE + PREMIUM com ótima área de clique
    const ribbonHeight = 35.0;
    const ribbonTop = 34.0;
    final ribbonRect = Rect.fromLTWH(-110, ribbonTop, 220, ribbonHeight);

    // Sombra suave sob a faixa
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.48)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawRect(ribbonRect.shift(const Offset(0, 2)), shadowPaint);

    // Gradiente âmbar/laranja premium
    final fillPaint = Paint()
      ..shader = const LinearGradient(
        colors: [
          Color(0xFFF59E0B),
          Color(0xFFEA580C),
        ],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ).createShader(ribbonRect);
    canvas.drawRect(ribbonRect, fillPaint);

    // Linhas sutis de brilho nas bordas da faixa
    final edgePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.42)
      ..strokeWidth = 0.9;
    canvas.drawLine(
      Offset(ribbonRect.left, ribbonRect.top + 0.5),
      Offset(ribbonRect.right, ribbonRect.top + 0.5),
      edgePaint,
    );
    canvas.drawLine(
      Offset(ribbonRect.left, ribbonRect.bottom - 0.5),
      Offset(ribbonRect.right, ribbonRect.bottom - 0.5),
      edgePaint,
    );

    // Linha 1: Coroa + "ASSINE"
    final tpTitle = TextPainter(
      text: const TextSpan(
        text: 'ASSINE',
        style: TextStyle(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.9,
          height: 1.0,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: ui.TextDirection.ltr,
    )..layout();

    // Linha 2: "PREMIUM" logo abaixo
    final tpSub = TextPainter(
      text: const TextSpan(
        text: 'PREMIUM',
        style: TextStyle(
          color: Color(0xFFFEF08A),
          fontSize: 7.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.5,
          height: 1.0,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: ui.TextDirection.ltr,
    )..layout();

    const crownW = 12.5;
    const crownH = 10.0;
    const gap = 4.0;
    final line1W = crownW + gap + tpTitle.width;
    final line1StartX = -line1W / 2;
    final line1CenterY = ribbonTop + 12.5;

    final crownLeft = line1StartX;
    final crownTop = line1CenterY - crownH / 2;
    final crownPath = Path()
      ..moveTo(crownLeft, crownTop + crownH * 0.85)
      ..lineTo(crownLeft + crownW * 0.08, crownTop + crownH * 0.25)
      ..lineTo(crownLeft + crownW * 0.30, crownTop + crownH * 0.56)
      ..lineTo(crownLeft + crownW * 0.50, crownTop + crownH * 0.06)
      ..lineTo(crownLeft + crownW * 0.70, crownTop + crownH * 0.56)
      ..lineTo(crownLeft + crownW * 0.92, crownTop + crownH * 0.25)
      ..lineTo(crownLeft + crownW, crownTop + crownH * 0.85)
      ..close();

    final crownPaint = Paint()
      ..color = const Color(0xFFFEF08A) // Dourado luminoso claro
      ..style = PaintingStyle.fill;
    canvas.drawPath(crownPath, crownPaint);

    // Base da coroa
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          crownLeft + 0.5,
          crownTop + crownH * 0.88,
          crownW - 1.0,
          1.6,
        ),
        const Radius.circular(1),
      ),
      crownPaint,
    );

    // Desenha "ASSINE" na linha 1
    tpTitle.paint(
      canvas,
      Offset(line1StartX + crownW + gap, line1CenterY - tpTitle.height / 2),
    );

    // Desenha "PREMIUM" centralizado logo abaixo na linha 2
    final line2CenterY = ribbonTop + 25.0;
    tpSub.paint(
      canvas,
      Offset(-tpSub.width / 2, line2CenterY - tpSub.height / 2),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TrialDiagonalRibbonPainter oldDelegate) =>
      false;
}

class _CrownIconPainter extends CustomPainter {
  const _CrownIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final crownPath = Path()
      ..moveTo(0, h * 0.84)
      ..lineTo(w * 0.08, h * 0.24)
      ..lineTo(w * 0.30, h * 0.56)
      ..lineTo(w * 0.50, h * 0.04)
      ..lineTo(w * 0.70, h * 0.56)
      ..lineTo(w * 0.92, h * 0.24)
      ..lineTo(w, h * 0.84)
      ..close();

    final paint = Paint()
      ..color = const Color(0xFFFEF08A)
      ..style = PaintingStyle.fill;
    canvas.drawPath(crownPath, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.04, h * 0.88, w * 0.92, h * 0.12),
        const Radius.circular(1.5),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CrownIconPainter oldDelegate) => false;
}
