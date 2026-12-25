import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_background.dart';
import '../theme/app_theme.dart';
import '../../auth/domain/models/user_model.dart';
import '../../homologation/data/homologation_release.dart';
import '../../subscription/data/services/subscription_service.dart';
import 'sidebar_user_profile_hero.dart';

enum AppSidebarItem {
  dashboard,
  clients,
  products,
  suppliers,
  proposals,
  technicalVisits,
  roofStudies,
  roofScans,
  contracts,
  finance,
  invoices,
  homologation,
  solarCredits,
  monitoring,
  sites,
  masterAiQuotas,
  marketingStudio,
  users,
  settings,
}

class AppSidebar extends StatelessWidget {
  final AppSidebarItem activeItem;
  final ValueChanged<AppSidebarItem> onItemSelected;
  final bool isCollapsed;
  final VoidCallback? onToggleCollapse;
  final String productsTitle;
  final IconData productsIcon;
  final UserModel? currentUser;
  final SubscriptionInfo? subscriptionInfo;
  final Widget? headerAction;
  final Widget? footerActions;

  /// Alertas de usina sem confirmação (número ao lado de "Monitoramento").
  final int monitoringAlertCount;

  const AppSidebar({
    super.key,
    required this.activeItem,
    required this.onItemSelected,
    this.isCollapsed = false,
    this.onToggleCollapse,
    this.productsTitle = 'Produtos',
    this.productsIcon = Icons.inventory_2_outlined,
    this.currentUser,
    this.subscriptionInfo,
    this.headerAction,
    this.footerActions,
    this.monitoringAlertCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final canViewClients = currentUser?.canViewClients ?? false;
    final canViewProducts = currentUser?.canViewProducts ?? false;
    final canViewSuppliers = currentUser?.canViewSuppliers ?? false;
    final canViewProposals = currentUser?.canViewProposals ?? false;
    final canViewContracts = currentUser?.canViewContracts ?? false;
    final canViewSolarCredits = UserModel.isMasterEmail(currentUser?.email);
    final canManageUsers = currentUser?.canManageUsers ?? false;
    final canManageSettings = currentUser?.canManageSettings ?? false;
    final isRequester = currentUser?.isHomologationRequester ?? false;

    return ListenableBuilder(
      listenable: Listenable.merge([
        AppBackgroundController.styleNotifier,
        AppBackgroundController.opacityNotifier,
        AppTheme.themeModeNotifier,
        HomologationRelease.released,
      ]),
      builder: (context, child) => AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOutCubic,
        width: isCollapsed ? 76 : 250,
        decoration: BoxDecoration(
          color: AppBackgroundController.sidebarColor(),
          border: const Border(
            right: BorderSide(color: Color(0xFF1E293B), width: 1),
          ),
        ),
        child: Column(
          children: [
            // ── CABEÇALHO DO MENU / PERFIL COMPACTO + BOTÃO DE TOGGLE ─────────
            Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Color(0xFF1E293B), width: 1),
                ),
              ),
              child: Row(
                mainAxisAlignment: isCollapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.spaceBetween,
                children: [
                  if (!isCollapsed)
                    Expanded(
                      child: SidebarUserProfileHero(
                        currentUser: currentUser,
                        subscriptionInfo: subscriptionInfo,
                        sidebarHeaderMode: true,
                      ),
                    ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onToggleCollapse,
                      borderRadius: BorderRadius.circular(8),
                      hoverColor: const Color(0xFF1E293B),
                      child: Tooltip(
                        message: isCollapsed
                            ? 'Expandir menu lateral'
                            : 'Recolher menu lateral',
                        waitDuration: const Duration(milliseconds: 300),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            isCollapsed
                                ? Icons.keyboard_double_arrow_right_rounded
                                : Icons.keyboard_double_arrow_left_rounded,
                            color: const Color(0xFF94A3B8),
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── LISTA DE ITENS DO MENU ─────────────────────────────────────────
            Expanded(
              child: ListView(
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                children: [
                  if (isCollapsed)
                    SidebarUserProfileHero(
                      currentUser: currentUser,
                      subscriptionInfo: subscriptionInfo,
                      isCollapsed: true,
                    ),
                  if (headerAction != null && !isCollapsed) ...[
                    headerAction!,
                    const SizedBox(height: 12),
                  ],
                  if (isRequester) ...[
                    _SidebarMenuItem(
                      icon: Icons.verified_rounded,
                      title: 'Homologação',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.homologation,
                      onTap: () => onItemSelected(AppSidebarItem.homologation),
                    ),
                  ] else ...[
                  _SidebarMenuItem(
                    icon: Icons.dashboard_outlined,
                    title: 'Início',
                    isCollapsed: isCollapsed,
                    isSelected: activeItem == AppSidebarItem.dashboard,
                    onTap: () => onItemSelected(AppSidebarItem.dashboard),
                  ),
                  if (canViewClients) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.people_alt_rounded,
                      title: 'Clientes',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.clients,
                      onTap: () => onItemSelected(AppSidebarItem.clients),
                    ),
                  ],
                  if (canViewProducts) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: productsIcon,
                      title: productsTitle,
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.products,
                      onTap: () => onItemSelected(AppSidebarItem.products),
                    ),
                  ],
                  if (canViewSuppliers) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.local_shipping_outlined,
                      title: 'Fornecedores',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.suppliers,
                      onTap: () => onItemSelected(AppSidebarItem.suppliers),
                    ),
                  ],
                  if (canViewProposals) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.description_outlined,
                      title: 'Propostas',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.proposals,
                      onTap: () => onItemSelected(AppSidebarItem.proposals),
                    ),
                  ],
                  const SizedBox(height: 6),
                  _SidebarMenuItem(
                    icon: Icons.engineering_rounded,
                    title: 'Visitas Técnicas',
                    isCollapsed: isCollapsed,
                    isSelected: activeItem == AppSidebarItem.technicalVisits,
                    onTap: () => onItemSelected(AppSidebarItem.technicalVisits),
                  ),
                  const SizedBox(height: 6),
                  _SidebarMenuItem(
                    icon: Icons.view_in_ar_rounded,
                    title: 'Escanear Telhado',
                    isCollapsed: isCollapsed,
                    isSelected: activeItem == AppSidebarItem.roofScans,
                    onTap: () => onItemSelected(AppSidebarItem.roofScans),
                  ),
                  if (canViewContracts) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.history_edu_rounded,
                      title: 'Contratos',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.contracts,
                      onTap: () => onItemSelected(AppSidebarItem.contracts),
                    ),
                  ],
                  const SizedBox(height: 6),
                  _SidebarMenuItem(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Financeiro',
                    isCollapsed: isCollapsed,
                    isSelected: activeItem == AppSidebarItem.finance,
                    onTap: () => onItemSelected(AppSidebarItem.finance),
                  ),
                  if (currentUser?.isAdmin == true) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.receipt_long_rounded,
                      title: 'Notas Fiscais',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.invoices,
                      onTap: () => onItemSelected(AppSidebarItem.invoices),
                    ),
                  ],
                  if (HomologationRelease.canAccess(currentUser,
                      released: HomologationRelease.released.value)) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.verified_rounded,
                      title: 'Homologação',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.homologation,
                      onTap: () => onItemSelected(AppSidebarItem.homologation),
                    ),
                  ],
                  if (currentUser?.isAdmin == true) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.solar_power_rounded,
                      title: 'Monitoramento',
                      badgeCount: monitoringAlertCount,
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.monitoring,
                      onTap: () => onItemSelected(AppSidebarItem.monitoring),
                    ),
                  ],
                  if (canViewSolarCredits) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.energy_savings_leaf_rounded,
                      title: 'Créditos Solar (GD)',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.solarCredits,
                      onTap: () => onItemSelected(AppSidebarItem.solarCredits),
                    ),
                  ],
                  if (canViewSolarCredits) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.auto_graph_rounded,
                      title: 'Cotas & Custos IA',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.masterAiQuotas,
                      onTap: () =>
                          onItemSelected(AppSidebarItem.masterAiQuotas),
                    ),
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.campaign_rounded,
                      title: 'Campanhas & Push',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.marketingStudio,
                      onTap: () =>
                          onItemSelected(AppSidebarItem.marketingStudio),
                    ),
                  ],
                  if (currentUser?.isAdmin == true ||
                      currentUser?.isSuperAdmin == true) ...[
                    const SizedBox(height: 6),
                    // _SidebarMenuItem(
                    //   icon: Icons.web_rounded,
                    //   title: 'Meu Site',
                    //   isCollapsed: isCollapsed,
                    //   isSelected: activeItem == AppSidebarItem.sites,
                    //   onTap: () => onItemSelected(AppSidebarItem.sites),
                    // ),
                  ],
                  if (canManageUsers) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.manage_accounts_rounded,
                      title: 'Usuários',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.users,
                      onTap: () => onItemSelected(AppSidebarItem.users),
                    ),
                  ],
                  if (canManageSettings) ...[
                    const SizedBox(height: 6),
                    _SidebarMenuItem(
                      icon: Icons.tune_rounded,
                      title: 'Configurações',
                      isCollapsed: isCollapsed,
                      isSelected: activeItem == AppSidebarItem.settings,
                      onTap: () => onItemSelected(AppSidebarItem.settings),
                    ),
                  ],
                  ],
                ],
              ),
            ),

            // ── AÇÕES EXTRAS NO DRAWER (EXCLUSIVO APP MOBILE: TEMA + SAIR) ─────
            if (footerActions != null && !isCollapsed)
              Container(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: Color(0xFF1E293B), width: 1),
                  ),
                ),
                child: footerActions,
              ),

            // ── RODAPÉ SUTIL DA SIDEBAR ─────────────────────────────────────────
            Container(
              padding: EdgeInsets.symmetric(
                  vertical: 12, horizontal: isCollapsed ? 6 : 14),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: Color(0xFF1E293B), width: 1),
                ),
              ),
              child: isCollapsed
                  ? Center(
                      child: Tooltip(
                        message: 'TAOS CRM v1.0',
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    )
                  : Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'TAOS CRM Online',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ITEM INDIVIDUAL DO MENU LATERAL (ADAPTÁVEL: EXPANDIDO / COLAPSADO)
// ─────────────────────────────────────────────────────────────────────────────
class _SidebarMenuItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool isSelected;
  final bool isCollapsed;
  final VoidCallback onTap;
  final int badgeCount;

  const _SidebarMenuItem({
    required this.icon,
    required this.title,
    required this.isSelected,
    required this.isCollapsed,
    required this.onTap,
    this.badgeCount = 0,
  });

  Widget _badge({bool small = false}) => Container(
        constraints: BoxConstraints(minWidth: small ? 16 : 20),
        padding: EdgeInsets.symmetric(
            horizontal: small ? 4 : 6, vertical: small ? 1 : 2),
        decoration: BoxDecoration(
          color: const Color(0xFFEF4444),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          badgeCount > 99 ? '99+' : '$badgeCount',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: small ? 9.5 : 11,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final activeBgColor = const Color(0xFF6366F1).withValues(alpha: 0.18);
    final activeBorderColor = const Color(0xFF6366F1).withValues(alpha: 0.45);
    final activeIconColor = const Color(0xFF818CF8);
    final inactiveIconColor = const Color(0xFF94A3B8);

    if (isCollapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Tooltip(
          message: title,
          waitDuration: const Duration(milliseconds: 200),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              hoverColor: const Color(0xFF1E293B),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 48,
                decoration: BoxDecoration(
                  color: isSelected ? activeBgColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: isSelected
                      ? Border.all(color: activeBorderColor, width: 1.2)
                      : null,
                ),
                child: Center(
                  child: Stack(clipBehavior: Clip.none, children: [
                    Icon(
                      icon,
                      color: isSelected ? activeIconColor : inactiveIconColor,
                      size: 22,
                    ),
                    if (badgeCount > 0)
                      Positioned(
                          right: -10, top: -8, child: _badge(small: true)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          hoverColor: const Color(0xFF1E293B),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: isSelected ? activeBgColor : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: isSelected
                  ? Border.all(color: activeBorderColor, width: 1.2)
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: isSelected ? activeIconColor : inactiveIconColor,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                      color:
                          isSelected ? Colors.white : const Color(0xFFCBD5E1),
                    ),
                  ),
                ),
                if (badgeCount > 0) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                      message: '$badgeCount alerta(s) de usina',
                      child: _badge()),
                ],
                if (isSelected) ...[
                  const SizedBox(width: 4),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      color: Color(0xFF818CF8),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
