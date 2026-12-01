import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';

import '../../auth/domain/models/user_model.dart';
import '../../subscription/data/services/subscription_service.dart';

/// Cabeçalho Hero de perfil do usuário (compacto no topo direito da AppBar
/// ou completo via modal animado ao clicar).
class SidebarUserProfileHero extends StatefulWidget {
  final UserModel? currentUser;
  final bool isCollapsed;
  final bool topBarMode;
  final bool sidebarHeaderMode;
  final SubscriptionInfo? subscriptionInfo;

  const SidebarUserProfileHero({
    super.key,
    required this.currentUser,
    this.isCollapsed = false,
    this.topBarMode = false,
    this.sidebarHeaderMode = false,
    this.subscriptionInfo,
  });

  @override
  State<SidebarUserProfileHero> createState() => _SidebarUserProfileHeroState();
}

class _SidebarUserProfileHeroState extends State<SidebarUserProfileHero> {
  bool _isUploading = false;

  String get _heroTag =>
      'user-profile-avatar-${widget.currentUser?.uid ?? "guest"}';

  String _roleBadgeLabel(UserModel? user) {
    if (user == null) return 'Usuário';
    if (user.isSuperAdmin) return 'SuperAdmin';
    switch (user.role.toLowerCase()) {
      case 'admin':
        return 'Admin';
      case 'manager':
        return 'Gerente';
      default:
        return 'Operador';
    }
  }

  Uint8List _compressAvatar(Uint8List rawBytes) {
    try {
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) return rawBytes;
      final resized = (decoded.width > 256 || decoded.height > 256)
          ? img.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? 256 : null,
              height: decoded.height > decoded.width ? 256 : null,
              interpolation: img.Interpolation.linear,
            )
          : decoded;
      return Uint8List.fromList(img.encodeJpg(resized, quality: 84));
    } catch (_) {
      return rawBytes;
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final user = widget.currentUser;
    if (user == null || _isUploading) return;

    try {
      final files = await FilePicker.pickFiles(
        type: FileType.image,
      );
      if (files.isEmpty) return;

      final pickedBytes = await files.first.readAsBytes();
      if (pickedBytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Não foi possível ler os bytes da imagem selecionada.'),
              backgroundColor: Color(0xFFEF4444),
            ),
          );
        }
        return;
      }

      if (!mounted) return;

      // Abre editor de enquadramento circular estilo Instagram
      final croppedBytes = await showDialog<Uint8List>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _AvatarCropDialog(imageBytes: pickedBytes),
      );

      if (croppedBytes == null || croppedBytes.isEmpty) return;

      if (mounted) setState(() => _isUploading = true);

      final jpegBytes = _compressAvatar(croppedBytes);
      String finalAvatarValue;

      try {
        final fileName = 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final ref = FirebaseStorage.instance
            .ref()
            .child('users')
            .child(user.uid)
            .child(fileName);

        await ref
            .putData(
              jpegBytes,
              SettableMetadata(contentType: 'image/jpeg'),
            )
            .timeout(const Duration(seconds: 10));
        finalAvatarValue =
            await ref.getDownloadURL().timeout(const Duration(seconds: 8));
      } catch (storageErr) {
        debugPrint(
            '[SidebarUserProfileHero] Storage falhou, usando fallback Base64: $storageErr');
        finalAvatarValue = 'data:image/jpeg;base64,${base64Encode(jpegBytes)}';
      }

      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'avatarUrl': finalAvatarValue,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (finalAvatarValue.startsWith('http')) {
        try {
          await FirebaseAuth.instance.currentUser
              ?.updatePhotoURL(finalAvatarValue);
        } catch (_) {}
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Foto de perfil atualizada com sucesso!'),
            backgroundColor: Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao atualizar foto: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _removeAvatar() async {
    final user = widget.currentUser;
    if (user == null || _isUploading) return;
    setState(() => _isUploading = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'avatarUrl': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      try {
        await FirebaseAuth.instance.currentUser?.updatePhotoURL(null);
      } catch (_) {}
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _openHeroPreview(String companyName) {
    final user = widget.currentUser;
    if (user == null) return;
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.78),
        pageBuilder: (ctx, _, __) {
          final hasAvatar =
              user.avatarUrl != null && user.avatarUrl!.trim().isNotEmpty;
          return Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 320,
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFF334155)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF06B6D4).withValues(alpha: 0.2),
                      blurRadius: 30,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Hero(
                      tag: _heroTag,
                      child: _AvatarCircle(
                        avatarUrl: user.avatarUrl,
                        size: 132,
                        iconSize: 64,
                        isUploading: false,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      user.name.isNotEmpty ? user.name : 'Usuário',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user.email,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                    if (companyName.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color:
                                const Color(0xFF0EA5E9).withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          'Licenciado para: $companyName',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF38BDF8),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        if (hasAvatar) ...[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _removeAvatar();
                              },
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 16,
                                color: Color(0xFFF87171),
                              ),
                              label: Text(
                                'REMOVER',
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFFF87171),
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side:
                                    const BorderSide(color: Color(0xFF7F1D1D)),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _pickAndUploadAvatar();
                            },
                            icon:
                                const Icon(Icons.camera_alt_rounded, size: 16),
                            label: Text(
                              hasAvatar ? 'ALTERAR FOTO' : 'ENVIAR FOTO',
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0EA5E9),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<Map<String, String>> _loadFullAccountDetails(UserModel user) async {
    String companyName = '';
    String companyDoc = '';
    String adminEmail = user.role.toLowerCase() == 'admin' ? user.email : '';

    final companyId = user.effectiveCompanyId;
    if (companyId.isNotEmpty) {
      try {
        final compSnap = await FirebaseFirestore.instance
            .collection('companies')
            .doc(companyId)
            .get();
        final data = compSnap.data();
        if (data != null) {
          companyName =
              (data['name'] ?? data['tradeName'] ?? '').toString().trim();
          companyDoc =
              (data['document'] ?? data['cnpj'] ?? data['cpf'] ?? '')
                  .toString()
                  .trim();
        }
      } catch (_) {}

      if (adminEmail.isEmpty) {
        try {
          final usersSnap = await FirebaseFirestore.instance
              .collection('users')
              .where('companyId', isEqualTo: companyId)
              .limit(20)
              .get();
          for (final d in usersSnap.docs) {
            final r = (d.data()['role'] ?? '').toString().toLowerCase();
            if (r == 'admin') {
              adminEmail = (d.data()['email'] ?? '').toString().trim();
              break;
            }
          }
        } catch (_) {}
      }
    }

    if (adminEmail.isEmpty) {
      adminEmail = user.email;
    }

    return {
      'companyName': companyName,
      'companyDoc': companyDoc,
      'adminEmail': adminEmail,
    };
  }

  void _openFullProfileDialog() {
    final user = widget.currentUser;
    if (user == null) return;
    final sub = widget.subscriptionInfo;
    final df = DateFormat('dd/MM/yyyy');

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar perfil',
      barrierColor: Colors.black.withValues(alpha: 0.72),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (ctx, _, __) {
        final hasAvatar =
            user.avatarUrl != null && user.avatarUrl!.trim().isNotEmpty;
        final createdAtStr = df.format(user.createdAt);
        final expiresDate = sub?.paidUntil ?? sub?.trialExpiresAt;
        final expiresStr =
            expiresDate != null ? df.format(expiresDate) : 'Sem expiração definida';
        final planTitle = sub == null
            ? 'Conta ${user.aiPlanTier.toUpperCase()}'
            : sub.isTrial
                ? '${sub.plan.title} (${sub.remainingDays} dias restantes)'
                : '${sub.plan.title} • ${user.aiPlanTier.toUpperCase()} (${sub.remainingDays} dias restantes)';

        return Center(
          child: Material(
            color: Colors.transparent,
            child: FutureBuilder<Map<String, String>>(
              future: _loadFullAccountDetails(user),
              builder: (ctx, snap) {
                final details = snap.data ?? const {};
                final companyName = details['companyName'] ?? '';
                final companyDoc = details['companyDoc'] ?? '';
                final adminEmail = details['adminEmail'] ?? user.email;

                return Container(
                  width: 410,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF06B6D4).withValues(alpha: 0.25),
                        blurRadius: 34,
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Perfil Completo da Conta',
                              style: GoogleFonts.outfit(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF38BDF8),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => Navigator.of(ctx).pop(),
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _AvatarCircle(
                          avatarUrl: user.avatarUrl,
                          size: 104,
                          iconSize: 52,
                          isUploading: _isUploading,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          user.name.isNotEmpty ? user.name : 'Usuário',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.outfit(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          user.email,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: const Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFF10B981).withValues(alpha: 0.5),
                            ),
                          ),
                          child: Text(
                            _roleBadgeLabel(user).toUpperCase(),
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF34D399),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B).withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFF334155),
                            ),
                          ),
                          child: Column(
                            children: [
                              _ProfileInfoRow(
                                icon: Icons.business_rounded,
                                label: 'Licenciado para',
                                value: snap.connectionState ==
                                        ConnectionState.waiting
                                    ? 'Carregando...'
                                    : (companyName.isNotEmpty
                                        ? (companyDoc.isNotEmpty
                                            ? '$companyName ($companyDoc)'
                                            : companyName)
                                        : 'Empresa não vinculada'),
                              ),
                              const Divider(color: Color(0xFF334155), height: 16),
                              _ProfileInfoRow(
                                icon: Icons.calendar_today_rounded,
                                label: 'Data da conta',
                                value: createdAtStr,
                              ),
                              const Divider(color: Color(0xFF334155), height: 16),
                              _ProfileInfoRow(
                                icon: Icons.workspace_premium_rounded,
                                label: 'Plano atual / Teste',
                                value: planTitle,
                                valueColor: const Color(0xFFFBBF24),
                              ),
                              const Divider(color: Color(0xFF334155), height: 16),
                              _ProfileInfoRow(
                                icon: Icons.event_available_rounded,
                                label: 'Expiração do plano',
                                value: expiresStr,
                                valueColor: const Color(0xFF38BDF8),
                              ),
                              const Divider(color: Color(0xFF334155), height: 16),
                              _ProfileInfoRow(
                                icon: Icons.admin_panel_settings_rounded,
                                label: 'E-mail do Admin da conta',
                                value: snap.connectionState ==
                                        ConnectionState.waiting
                                    ? 'Carregando...'
                                    : adminEmail,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            if (hasAvatar) ...[
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _removeAvatar();
                                  },
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('REMOVER FOTO'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFF87171),
                                    side: const BorderSide(
                                      color: Color(0xFFF87171),
                                    ),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 11),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _pickAndUploadAvatar();
                                },
                                icon: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  hasAvatar ? 'ALTERAR FOTO' : 'ENVIAR FOTO',
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0EA5E9),
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 11),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.currentUser;
    if (user == null) return const SizedBox.shrink();

    if (widget.sidebarHeaderMode) {
      final companyId = user.effectiveCompanyId;
      return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: companyId.isNotEmpty
            ? FirebaseFirestore.instance
                .collection('companies')
                .doc(companyId)
                .snapshots()
            : null,
        builder: (context, compSnap) {
          final compData = compSnap.data?.data();
          final tradeName = (compData?['tradeName'] as String?)?.trim() ?? '';
          final name = (compData?['name'] as String?)?.trim() ?? '';
          final corpName =
              (compData?['corporateName'] as String?)?.trim() ?? '';
          final companyName = tradeName.isNotEmpty
              ? tradeName
              : (name.isNotEmpty
                  ? name
                  : (corpName.isNotEmpty ? corpName : 'TAOS CRM'));
          final displayName = user.name.isNotEmpty ? user.name : 'Usuário';
          final subtitle = 'Licenciado para: $companyName';

          return Tooltip(
            message: '$displayName\n$subtitle',
            waitDuration: const Duration(milliseconds: 450),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _openFullProfileDialog,
                borderRadius: BorderRadius.circular(12),
                hoverColor: const Color(0xFF1E293B).withValues(alpha: 0.7),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Row(
                    children: [
                      _AvatarCircle(
                        avatarUrl: user.avatarUrl,
                        size: 34,
                        iconSize: 18,
                        isUploading: _isUploading,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF38BDF8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    }

    if (widget.topBarMode) {
      final rawName = user.name.trim();
      final firstName =
          rawName.isNotEmpty ? rawName.split(RegExp(r'\s+')).first : 'Usuário';
      return Center(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _openFullProfileDialog,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B).withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _AvatarCircle(
                    avatarUrl: user.avatarUrl,
                    size: 28,
                    iconSize: 16,
                    isUploading: _isUploading,
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 165),
                    child: Text(
                      'Bem-vindo, $firstName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: Color(0xFF38BDF8),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('companies')
          .doc(user.effectiveCompanyId)
          .snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data();
        final tradeName = (data?['tradeName'] as String?)?.trim() ?? '';
        final name = (data?['name'] as String?)?.trim() ?? '';
        final corpName = (data?['corporateName'] as String?)?.trim() ?? '';
        final companyName = tradeName.isNotEmpty
            ? tradeName
            : (name.isNotEmpty
                ? name
                : (corpName.isNotEmpty ? corpName : 'TAOS CRM'));

        if (widget.isCollapsed) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Center(
              child: Tooltip(
                message:
                    '${user.name}\n${user.email}\nLicenciado para: $companyName',
                child: GestureDetector(
                  onTap: () => _openHeroPreview(companyName),
                  child: Hero(
                    tag: _heroTag,
                    child: _AvatarCircle(
                      avatarUrl: user.avatarUrl,
                      size: 44,
                      iconSize: 22,
                      isUploading: _isUploading,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF334155).withValues(alpha: 0.85),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Avatar com Hero + botão de câmera para alterar foto
              Stack(
                clipBehavior: Clip.none,
                children: [
                  GestureDetector(
                    onTap: () => _openHeroPreview(companyName),
                    child: Hero(
                      tag: _heroTag,
                      child: _AvatarCircle(
                        avatarUrl: user.avatarUrl,
                        size: 68,
                        iconSize: 34,
                        isUploading: _isUploading,
                      ),
                    ),
                  ),
                  Positioned(
                    right: -4,
                    bottom: -2,
                    child: Material(
                      color: const Color(0xFF0EA5E9),
                      shape: const CircleBorder(),
                      elevation: 3,
                      child: InkWell(
                        onTap: _isUploading ? null : _pickAndUploadAvatar,
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF0F172A),
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Nome do usuário
              Text(
                user.name.isNotEmpty ? user.name : 'Usuário',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),

              // E-mail
              Text(
                user.email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  color: const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(height: 8),

              // Badge de perfil + Licenciado para Empresa
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      'LICENCIADO PARA',
                      style: GoogleFonts.inter(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: const Color(0xFF38BDF8),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      companyName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _roleBadgeLabel(user),
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFA5B4FC),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AvatarCircle extends StatelessWidget {
  final String? avatarUrl;
  final double size;
  final double iconSize;
  final bool isUploading;

  const _AvatarCircle({
    required this.avatarUrl,
    required this.size,
    required this.iconSize,
    required this.isUploading,
  });

  Widget _buildImage() {
    final trimmed = avatarUrl?.trim() ?? '';
    if (trimmed.startsWith('data:image')) {
      try {
        final commaIdx = trimmed.indexOf(',');
        if (commaIdx != -1) {
          final bytes = base64Decode(trimmed.substring(commaIdx + 1));
          return Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Icon(
              Icons.person_rounded,
              size: iconSize,
              color: Colors.white,
            ),
          );
        }
      } catch (_) {}
    }
    return Image.network(
      trimmed,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Icon(
        Icons.person_rounded,
        size: iconSize,
        color: Colors.white,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasAvatar = avatarUrl != null && avatarUrl!.trim().isNotEmpty;

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2.5),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF00E5FF), Color(0xFF6366F1)],
        ),
      ),
      child: ClipOval(
        child: Container(
          color: const Color(0xFF1E293B),
          child: isUploading
              ? const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                )
              : hasAvatar
                  ? _buildImage()
                  : Icon(
                      Icons.person_rounded,
                      size: iconSize,
                      color: Colors.white,
                    ),
        ),
      ),
    );
  }
}

/// Editor de enquadramento circular estilo Instagram (arrastar + zoom).
class _AvatarCropDialog extends StatefulWidget {
  final Uint8List imageBytes;

  const _AvatarCropDialog({required this.imageBytes});

  @override
  State<_AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<_AvatarCropDialog> {
  final GlobalKey _cropBoundaryKey = GlobalKey();
  final TransformationController _transformCtrl = TransformationController();
  double _zoom = 1.0;
  bool _isExporting = false;

  static const double _viewportSize = 270.0;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _onSliderZoomChanged(double newZoom) {
    final currentMatrix = _transformCtrl.value.clone();
    final currentScale = currentMatrix.getMaxScaleOnAxis();
    if (currentScale <= 0) return;

    final center = const Offset(_viewportSize / 2, _viewportSize / 2);
    final ratio = newZoom / currentScale;

    final nextMatrix = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(ratio, ratio, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1)
      ..multiply(currentMatrix);

    setState(() {
      _zoom = newZoom;
      _transformCtrl.value = nextMatrix;
    });
  }

  Future<void> _confirmCrop() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final boundary = _cropBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.pop(context, widget.imageBytes);
        return;
      }
      final uiImage = await boundary.toImage(pixelRatio: 1.5);
      final byteData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
      uiImage.dispose();

      if (byteData == null) {
        if (mounted) Navigator.pop(context, widget.imageBytes);
        return;
      }

      if (mounted) {
        Navigator.pop(context, byteData.buffer.asUint8List());
      }
    } catch (_) {
      if (mounted) Navigator.pop(context, widget.imageBytes);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      child: Container(
        width: 340,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.crop_free_rounded,
                  color: Color(0xFF38BDF8),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ajustar Foto de Perfil',
                    style: GoogleFonts.outfit(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _isExporting ? null : () => Navigator.pop(context),
                  icon:
                      const Icon(Icons.close_rounded, color: Color(0xFF94A3B8)),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Arraste e ajuste o zoom para enquadrar seu rosto no círculo',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 16),

            // Área de recorte estilo Instagram
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: _viewportSize,
                height: _viewportSize,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      key: _cropBoundaryKey,
                      child: Container(
                        color: const Color(0xFF020617),
                        child: InteractiveViewer(
                          transformationController: _transformCtrl,
                          minScale: 0.8,
                          maxScale: 4.5,
                          boundaryMargin: const EdgeInsets.all(220),
                          onInteractionEnd: (_) {
                            final scale =
                                _transformCtrl.value.getMaxScaleOnAxis();
                            if (mounted) {
                              setState(() => _zoom = scale.clamp(0.8, 4.5));
                            }
                          },
                          child: Center(
                            child: Image.memory(
                              widget.imageBytes,
                              width: _viewportSize,
                              height: _viewportSize,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Máscara circular escura sobreposta (não entra na captura)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _CircularMaskPainter(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Slider de Zoom
            Row(
              children: [
                const Icon(
                  Icons.zoom_out_rounded,
                  size: 18,
                  color: Color(0xFF94A3B8),
                ),
                Expanded(
                  child: Slider(
                    value: _zoom.clamp(0.8, 4.5),
                    min: 0.8,
                    max: 4.5,
                    activeColor: const Color(0xFF0EA5E9),
                    inactiveColor: const Color(0xFF334155),
                    onChanged: _onSliderZoomChanged,
                  ),
                ),
                const Icon(
                  Icons.zoom_in_rounded,
                  size: 18,
                  color: Color(0xFF38BDF8),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed:
                        _isExporting ? null : () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF334155)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'CANCELAR',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isExporting ? null : _confirmCrop,
                    icon: _isExporting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 17),
                    label: Text(
                      _isExporting ? 'SALVANDO...' : 'SALVAR FOTO',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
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

class _CircularMaskPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide / 2) - 4;

    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(Rect.fromCircle(center: center, radius: radius))
      ..fillType = PathFillType.evenOdd;

    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.62),
    );

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ProfileInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _ProfileInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF38BDF8)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? Colors.white,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
