import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../../auth/domain/models/user_model.dart';

enum PromoAudience {
  all,
  paid,
  trial,
  diamond,
  gold,
  premium,
  specific,
}

extension PromoAudienceExt on PromoAudience {
  String get code {
    switch (this) {
      case PromoAudience.all:
        return 'all';
      case PromoAudience.paid:
        return 'paid';
      case PromoAudience.trial:
        return 'trial';
      case PromoAudience.diamond:
        return 'diamond';
      case PromoAudience.gold:
        return 'gold';
      case PromoAudience.premium:
        return 'premium';
      case PromoAudience.specific:
        return 'specific';
    }
  }

  String get label {
    switch (this) {
      case PromoAudience.all:
        return 'Todos os Usuários';
      case PromoAudience.paid:
        return 'Apenas Pagantes';
      case PromoAudience.trial:
        return 'Apenas Usuários em Teste';
      case PromoAudience.diamond:
        return 'Plano DIAMOND';
      case PromoAudience.gold:
        return 'Plano GOLD';
      case PromoAudience.premium:
        return 'Plano PREMIUM';
      case PromoAudience.specific:
        return 'Usuários Específicos';
    }
  }

  static PromoAudience fromCode(String? code) {
    switch ((code ?? '').trim().toLowerCase()) {
      case 'paid':
        return PromoAudience.paid;
      case 'trial':
        return PromoAudience.trial;
      case 'diamond':
        return PromoAudience.diamond;
      case 'gold':
        return PromoAudience.gold;
      case 'premium':
        return PromoAudience.premium;
      case 'specific':
        return PromoAudience.specific;
      case 'all':
      default:
        return PromoAudience.all;
    }
  }
}

enum PromoThemeColor { red, green, yellow, orange }

extension PromoThemeColorExt on PromoThemeColor {
  String get code => name;

  String get label {
    switch (this) {
      case PromoThemeColor.red:
        return 'Vermelho Urgência';
      case PromoThemeColor.green:
        return 'Verde Lucro';
      case PromoThemeColor.yellow:
        return 'Amarelo Destaque';
      case PromoThemeColor.orange:
        return 'Laranja Oferta';
    }
  }

  List<Color> get gradientColors {
    switch (this) {
      case PromoThemeColor.red:
        return const [Color(0xFFDC2626), Color(0xFF991B1B)];
      case PromoThemeColor.green:
        return const [Color(0xFF10B981), Color(0xFF047857)];
      case PromoThemeColor.yellow:
        return const [Color(0xFFFACC15), Color(0xFFCA8A04)];
      case PromoThemeColor.orange:
        return const [Color(0xFFF97316), Color(0xFFC2410C)];
    }
  }

  Color get accentColor {
    switch (this) {
      case PromoThemeColor.red:
        return const Color(0xFFEF4444);
      case PromoThemeColor.green:
        return const Color(0xFF10B981);
      case PromoThemeColor.yellow:
        return const Color(0xFFEAB308);
      case PromoThemeColor.orange:
        return const Color(0xFFF97316);
    }
  }

  Color get foregroundOnAccent {
    return this == PromoThemeColor.yellow
        ? const Color(0xFF0F172A)
        : Colors.white;
  }

  static PromoThemeColor fromCode(String? code) {
    switch ((code ?? '').trim().toLowerCase()) {
      case 'green':
        return PromoThemeColor.green;
      case 'yellow':
        return PromoThemeColor.yellow;
      case 'orange':
        return PromoThemeColor.orange;
      case 'red':
      default:
        return PromoThemeColor.red;
    }
  }
}

enum PromoMediaType { none, youtube, videoUpload, imageUpload }

extension PromoMediaTypeExt on PromoMediaType {
  String get code {
    switch (this) {
      case PromoMediaType.none:
        return 'none';
      case PromoMediaType.youtube:
        return 'youtube';
      case PromoMediaType.videoUpload:
        return 'video_upload';
      case PromoMediaType.imageUpload:
        return 'image_upload';
    }
  }

  static PromoMediaType fromCode(String? code) {
    switch ((code ?? '').trim().toLowerCase()) {
      case 'youtube':
        return PromoMediaType.youtube;
      case 'video_upload':
        return PromoMediaType.videoUpload;
      case 'image_upload':
        return PromoMediaType.imageUpload;
      case 'none':
      default:
        return PromoMediaType.none;
    }
  }
}

enum PromoCtaAction { openPlans, externalUrl, none }

extension PromoCtaActionExt on PromoCtaAction {
  String get code {
    switch (this) {
      case PromoCtaAction.openPlans:
        return 'open_plans';
      case PromoCtaAction.externalUrl:
        return 'url';
      case PromoCtaAction.none:
        return 'none';
    }
  }

  static PromoCtaAction fromCode(String? code) {
    switch ((code ?? '').trim().toLowerCase()) {
      case 'url':
        return PromoCtaAction.externalUrl;
      case 'none':
        return PromoCtaAction.none;
      case 'open_plans':
      default:
        return PromoCtaAction.openPlans;
    }
  }
}

class PromoCampaignModel {
  final String id;
  final String pushTitle;
  final String pushBody;
  final String badgeText;
  final String headline;
  final String bodyText;
  final PromoThemeColor themeColor;
  final PromoAudience audience;
  final List<String> targetUserIds;
  final PromoMediaType mediaType;
  final String mediaUrl;
  final bool isMediaRequired;
  final String mediaAspect; // '9:16' | '16:9' | '1:1'
  final int mandatoryTimerSeconds;
  final String ctaLabel;
  final PromoCtaAction ctaAction;
  final String ctaUrl;
  final bool isActive;
  final String createdBy;
  final DateTime createdAt;
  final List<String> viewedByUserIds;

  const PromoCampaignModel({
    required this.id,
    required this.pushTitle,
    required this.pushBody,
    required this.badgeText,
    required this.headline,
    required this.bodyText,
    this.themeColor = PromoThemeColor.red,
    this.audience = PromoAudience.all,
    this.targetUserIds = const [],
    this.mediaType = PromoMediaType.none,
    this.mediaUrl = '',
    this.isMediaRequired = false,
    this.mediaAspect = '9:16',
    this.mandatoryTimerSeconds = 10,
    this.ctaLabel = 'ASSINE AGORA',
    this.ctaAction = PromoCtaAction.openPlans,
    this.ctaUrl = '',
    this.isActive = true,
    this.createdBy = '',
    required this.createdAt,
    this.viewedByUserIds = const [],
  });

  bool matchesUser(UserModel user, {String? subscriptionStatus}) {
    if (!isActive) return false;
    if (viewedByUserIds.contains(user.uid)) return false;

    final status = (subscriptionStatus ?? '').trim().toLowerCase();
    final tier = user.aiPlanTier.trim().toLowerCase();

    switch (audience) {
      case PromoAudience.all:
        return true;
      case PromoAudience.paid:
        return status == 'active';
      case PromoAudience.trial:
        return status == 'trial' || status.isEmpty;
      case PromoAudience.diamond:
        return tier == 'diamond';
      case PromoAudience.gold:
        return tier == 'gold';
      case PromoAudience.premium:
        return tier == 'premium' || tier.isEmpty;
      case PromoAudience.specific:
        return targetUserIds.contains(user.uid);
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'pushTitle': pushTitle,
      'pushBody': pushBody,
      'badgeText': badgeText,
      'headline': headline,
      'bodyText': bodyText,
      'themeColor': themeColor.code,
      'audience': audience.code,
      'targetUserIds': targetUserIds,
      'mediaType': mediaType.code,
      'mediaUrl': mediaUrl,
      'isMediaRequired': isMediaRequired,
      'mediaAspect': mediaAspect,
      'mandatoryTimerSeconds': mandatoryTimerSeconds,
      'ctaLabel': ctaLabel,
      'ctaAction': ctaAction.code,
      'ctaUrl': ctaUrl,
      'isActive': isActive,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'viewedByUserIds': viewedByUserIds,
    };
  }

  factory PromoCampaignModel.fromMap(String id, Map<String, dynamic> map) {
    return PromoCampaignModel(
      id: id,
      pushTitle: (map['pushTitle'] ?? '').toString(),
      pushBody: (map['pushBody'] ?? '').toString(),
      badgeText: (map['badgeText'] ?? 'OFERTA ESPECIAL').toString(),
      headline: (map['headline'] ?? '').toString(),
      bodyText: (map['bodyText'] ?? '').toString(),
      themeColor: PromoThemeColorExt.fromCode(map['themeColor']?.toString()),
      audience: PromoAudienceExt.fromCode(map['audience']?.toString()),
      targetUserIds: (map['targetUserIds'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      mediaType: PromoMediaTypeExt.fromCode(map['mediaType']?.toString()),
      mediaUrl: (map['mediaUrl'] ?? '').toString(),
      isMediaRequired: map['isMediaRequired'] as bool? ?? false,
      mediaAspect: (map['mediaAspect'] ?? '9:16').toString(),
      mandatoryTimerSeconds:
          (map['mandatoryTimerSeconds'] as num?)?.toInt() ?? 0,
      ctaLabel: (map['ctaLabel'] ?? 'ASSINE AGORA').toString(),
      ctaAction: PromoCtaActionExt.fromCode(map['ctaAction']?.toString()),
      ctaUrl: (map['ctaUrl'] ?? '').toString(),
      isActive: map['isActive'] as bool? ?? true,
      createdBy: (map['createdBy'] ?? '').toString(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      viewedByUserIds: (map['viewedByUserIds'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}
