import 'package:cloud_firestore/cloud_firestore.dart';

/// Etapas do processo de homologação (Energisa NDU 013 / REN 1.000).
enum HomologationStatus {
  rascunho('Rascunho', 'O solicitante ainda está preenchendo'),
  enviado('Recebido', 'Enviado ao engenheiro'),
  emElaboracao('Em elaboração', 'Engenheiro preparando os arquivos'),
  pendencia('Pendência', 'Falta alguma informação ou documento'),
  protocolado('Protocolado', 'Enviado à Energisa (AWGPE)'),
  deferido('Deferido', 'Energisa aprovou a documentação'),
  orcamento('Orçamento de conexão', 'Orçamento e relacionamento operacional emitidos'),
  instalacao('Instalação', 'Usina sendo instalada'),
  vistoria('Vistoria', 'Vistoria e troca do medidor'),
  ligado('Ligado', 'Usina conectada e compensando'),
  cancelado('Cancelado', 'Projeto cancelado');

  final String label;
  final String description;
  const HomologationStatus(this.label, this.description);

  static HomologationStatus fromName(String? n) =>
      HomologationStatus.values.firstWhere((s) => s.name == n, orElse: () => HomologationStatus.rascunho);
}

/// Arquivo enviado (fatura, documento, retorno da Energisa...).
class HomologationFile {
  final String kind; // fatura | documento | imovel | outro | protocolo | carta | orcamento | relacionamento | trt
  final String name;
  final String url;
  final String path;
  final DateTime uploadedAt;
  final String uploadedBy;

  const HomologationFile({
    required this.kind,
    required this.name,
    required this.url,
    required this.path,
    required this.uploadedAt,
    required this.uploadedBy,
  });

  static const kindLabels = {
    'fatura': 'Fatura de energia',
    'documento': 'Documento do titular',
    'imovel': 'Comprovante do imóvel',
    'cotacao': 'Cotação do kit',
    'outro': 'Outro documento',
    'trt': 'TRT / ART',
    'protocolo': 'Protocolo de envio (AWGPE)',
    'carta': 'Carta de análise documental',
    'orcamento': 'Orçamento de conexão',
    'relacionamento': 'Relacionamento operacional',
    'vistoria': 'Relatório de vistoria',
  };

  /// Arquivos que só o engenheiro manda (retornos da Energisa).
  static const engineerKinds = {'trt', 'protocolo', 'carta', 'orcamento', 'relacionamento', 'vistoria'};

  String get label => kindLabels[kind] ?? kind;

  Map<String, dynamic> toMap() => {
        'kind': kind,
        'name': name,
        'url': url,
        'path': path,
        'uploadedAt': Timestamp.fromDate(uploadedAt),
        'uploadedBy': uploadedBy,
      };

  factory HomologationFile.fromMap(Map<String, dynamic> m) => HomologationFile(
        kind: m['kind'] as String? ?? 'outro',
        name: m['name'] as String? ?? '',
        url: m['url'] as String? ?? '',
        path: m['path'] as String? ?? '',
        uploadedAt: (m['uploadedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        uploadedBy: m['uploadedBy'] as String? ?? '',
      );
}

/// UC que recebe parte dos créditos (Anexo III).
class BeneficiaryUc {
  final String uc;
  final String holder;
  final String address;
  final double percent;
  const BeneficiaryUc({required this.uc, this.holder = '', this.address = '', required this.percent});

  Map<String, dynamic> toMap() => {'uc': uc, 'holder': holder, 'address': address, 'percent': percent};
  factory BeneficiaryUc.fromMap(Map<String, dynamic> m) => BeneficiaryUc(
        uc: m['uc'] as String? ?? '',
        holder: m['holder'] as String? ?? '',
        address: m['address'] as String? ?? '',
        percent: (m['percent'] as num?)?.toDouble() ?? 0,
      );
}

/// Projeto de homologação. Coleção `homologation_projects`.
class HomologationProject {
  final String id;
  final String companyId; // conta do engenheiro (admin)
  final String requesterUid;
  final String requesterName;
  final HomologationStatus status;
  final String statusNote; // pendência / recado do engenheiro (o solicitante vê)
  final bool filesReleased; // engenheiro liberou os arquivos gerados para o solicitante
  final String? energisaProtocol; // nº do projeto no AWGPE

  // 1. Titular e UC
  final String holderName;
  final String holderDocument; // CPF ou CNPJ
  final String holderRg; // RG / IE
  final String holderType; // person | company
  final String legalRepName;
  final String legalRepCpf;
  final String phone;
  final String email;
  final String ucNumber;
  final bool newConnection; // ligação nova
  final String distributor;
  final String tariffClass; // residencial | comercial | rural | industrial | servico_publico
  final bool isHolderOfBill;
  final bool creditCompensation; // haverá compensação para outras UCs
  final List<BeneficiaryUc> beneficiaries;

  // 2. Endereço
  final String street;
  final String number;
  final String neighborhood;
  final String city;
  final String state;
  final String zipCode;
  final double? latitude;
  final double? longitude;

  // 3. Padrão de entrada
  final String connectionType; // monofasica | bifasica | trifasica
  final String voltage; // 220/127, 380/220, 254/127...
  final int breakerA; // disjuntor geral
  final double cableMm2; // bitola do ramal
  final String branchType; // aereo | subterraneo
  final String generatorConnection; // entre_padrao_quadro | quadro_distribuicao
  final bool privateTransformer;
  final bool groupedMetering;
  final bool isExpansion;
  final double installedLoadKw; // carga instalada declarada

  // 4. Kit
  final String installationType; // telhado | solo | carport
  final String roofType;
  final String moduleBrand;
  final String moduleModel;
  final double modulePowerW;
  final int moduleQty;
  final double moduleVmp;
  final double moduleImp;
  final double moduleVoc;
  final double moduleIsc;
  final String inverterBrand;
  final String inverterModel;
  final double inverterPowerKw;
  final int inverterQty;
  final double inverterMaxCurrentA;
  final double inverterVoltageV;
  final int inverterMppts;
  final double inverterMaxDcVoltage;
  final bool isMicroinverter;
  final bool hasBattery;
  final bool gridZero;
  final String kitSupplier;
  final bool hasStringBox;
  final bool alreadyInstalled;
  final String expectedConnection; // mês/ano previsto

  // Arquivos enviados
  final List<HomologationFile> files;
  final String notes;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? submittedAt;

  const HomologationProject({
    this.id = '',
    required this.companyId,
    required this.requesterUid,
    this.requesterName = '',
    this.status = HomologationStatus.rascunho,
    this.statusNote = '',
    this.filesReleased = false,
    this.energisaProtocol,
    this.holderName = '',
    this.holderDocument = '',
    this.holderRg = '',
    this.holderType = 'person',
    this.legalRepName = '',
    this.legalRepCpf = '',
    this.phone = '',
    this.email = '',
    this.ucNumber = '',
    this.newConnection = false,
    this.distributor = 'ENERGISA MATO GROSSO',
    this.tariffClass = 'residencial',
    this.isHolderOfBill = true,
    this.creditCompensation = false,
    this.beneficiaries = const [],
    this.street = '',
    this.number = '',
    this.neighborhood = '',
    this.city = '',
    this.state = 'MT',
    this.zipCode = '',
    this.latitude,
    this.longitude,
    this.connectionType = 'bifasica',
    this.voltage = '220/127',
    this.breakerA = 63,
    this.cableMm2 = 10,
    this.branchType = 'aereo',
    this.generatorConnection = 'entre_padrao_quadro',
    this.privateTransformer = false,
    this.groupedMetering = false,
    this.isExpansion = false,
    this.installedLoadKw = 0,
    this.installationType = 'telhado',
    this.roofType = '',
    this.moduleBrand = '',
    this.moduleModel = '',
    this.modulePowerW = 0,
    this.moduleQty = 0,
    this.moduleVmp = 0,
    this.moduleImp = 0,
    this.moduleVoc = 0,
    this.moduleIsc = 0,
    this.inverterBrand = '',
    this.inverterModel = '',
    this.inverterPowerKw = 0,
    this.inverterQty = 1,
    this.inverterMaxCurrentA = 0,
    this.inverterVoltageV = 220,
    this.inverterMppts = 2,
    this.inverterMaxDcVoltage = 0,
    this.isMicroinverter = false,
    this.hasBattery = false,
    this.gridZero = false,
    this.kitSupplier = '',
    this.hasStringBox = false,
    this.alreadyInstalled = false,
    this.expectedConnection = '',
    this.files = const [],
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
    this.submittedAt,
  });

  double get moduleKwp => modulePowerW * moduleQty / 1000.0;
  double get inverterTotalKw => inverterPowerKw * inverterQty;
  String get fullAddress {
    final parts = <String>[
      [street, number].where((s) => s.trim().isNotEmpty).join(', '),
      neighborhood,
      '$city - $state',
      if (zipCode.isNotEmpty) 'CEP $zipCode',
    ].where((s) => s.trim().isNotEmpty && s.trim() != '-').toList();
    return parts.join(' • ');
  }

  int get phases => connectionType == 'trifasica' ? 3 : (connectionType == 'bifasica' ? 2 : 1);

  List<HomologationFile> filesOf(String kind) => files.where((f) => f.kind == kind).toList();

  Map<String, dynamic> toMap() => {
        'companyId': companyId,
        'requesterUid': requesterUid,
        'requesterName': requesterName,
        'status': status.name,
        'statusNote': statusNote,
        'filesReleased': filesReleased,
        'energisaProtocol': energisaProtocol,
        'holderName': holderName,
        'holderDocument': holderDocument,
        'holderRg': holderRg,
        'holderType': holderType,
        'legalRepName': legalRepName,
        'legalRepCpf': legalRepCpf,
        'phone': phone,
        'email': email,
        'ucNumber': ucNumber,
        'newConnection': newConnection,
        'distributor': distributor,
        'tariffClass': tariffClass,
        'isHolderOfBill': isHolderOfBill,
        'creditCompensation': creditCompensation,
        'beneficiaries': beneficiaries.map((b) => b.toMap()).toList(),
        'street': street,
        'number': number,
        'neighborhood': neighborhood,
        'city': city,
        'state': state,
        'zipCode': zipCode,
        'latitude': latitude,
        'longitude': longitude,
        'connectionType': connectionType,
        'voltage': voltage,
        'breakerA': breakerA,
        'cableMm2': cableMm2,
        'branchType': branchType,
        'generatorConnection': generatorConnection,
        'privateTransformer': privateTransformer,
        'groupedMetering': groupedMetering,
        'isExpansion': isExpansion,
        'installedLoadKw': installedLoadKw,
        'installationType': installationType,
        'roofType': roofType,
        'moduleBrand': moduleBrand,
        'moduleModel': moduleModel,
        'modulePowerW': modulePowerW,
        'moduleQty': moduleQty,
        'moduleVmp': moduleVmp,
        'moduleImp': moduleImp,
        'moduleVoc': moduleVoc,
        'moduleIsc': moduleIsc,
        'inverterBrand': inverterBrand,
        'inverterModel': inverterModel,
        'inverterPowerKw': inverterPowerKw,
        'inverterQty': inverterQty,
        'inverterMaxCurrentA': inverterMaxCurrentA,
        'inverterVoltageV': inverterVoltageV,
        'inverterMppts': inverterMppts,
        'inverterMaxDcVoltage': inverterMaxDcVoltage,
        'isMicroinverter': isMicroinverter,
        'hasBattery': hasBattery,
        'gridZero': gridZero,
        'kitSupplier': kitSupplier,
        'hasStringBox': hasStringBox,
        'alreadyInstalled': alreadyInstalled,
        'expectedConnection': expectedConnection,
        'files': files.map((f) => f.toMap()).toList(),
        'notes': notes,
        'moduleKwp': moduleKwp,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': Timestamp.fromDate(updatedAt),
        'submittedAt': submittedAt != null ? Timestamp.fromDate(submittedAt!) : null,
      };

  static double _d(dynamic v, [double def = 0]) => (v as num?)?.toDouble() ?? def;
  static int _i(dynamic v, [int def = 0]) => (v as num?)?.toInt() ?? def;
  static String _s(dynamic v, [String def = '']) => (v as String?) ?? def;
  static bool _b(dynamic v, [bool def = false]) => (v as bool?) ?? def;

  factory HomologationProject.fromMap(Map<String, dynamic> m, String id) => HomologationProject(
        id: id,
        companyId: _s(m['companyId']),
        requesterUid: _s(m['requesterUid']),
        requesterName: _s(m['requesterName']),
        status: HomologationStatus.fromName(m['status'] as String?),
        statusNote: _s(m['statusNote']),
        filesReleased: _b(m['filesReleased']),
        energisaProtocol: m['energisaProtocol'] as String?,
        holderName: _s(m['holderName']),
        holderDocument: _s(m['holderDocument']),
        holderRg: _s(m['holderRg']),
        holderType: _s(m['holderType'], 'person'),
        legalRepName: _s(m['legalRepName']),
        legalRepCpf: _s(m['legalRepCpf']),
        phone: _s(m['phone']),
        email: _s(m['email']),
        ucNumber: _s(m['ucNumber']),
        newConnection: _b(m['newConnection']),
        distributor: _s(m['distributor'], 'ENERGISA MATO GROSSO'),
        tariffClass: _s(m['tariffClass'], 'residencial'),
        isHolderOfBill: _b(m['isHolderOfBill'], true),
        creditCompensation: _b(m['creditCompensation']),
        beneficiaries: ((m['beneficiaries'] as List?) ?? [])
            .map((e) => BeneficiaryUc.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        street: _s(m['street']),
        number: _s(m['number']),
        neighborhood: _s(m['neighborhood']),
        city: _s(m['city']),
        state: _s(m['state'], 'MT'),
        zipCode: _s(m['zipCode']),
        latitude: (m['latitude'] as num?)?.toDouble(),
        longitude: (m['longitude'] as num?)?.toDouble(),
        connectionType: _s(m['connectionType'], 'bifasica'),
        voltage: _s(m['voltage'], '220/127'),
        breakerA: _i(m['breakerA'], 63),
        cableMm2: _d(m['cableMm2'], 10),
        branchType: _s(m['branchType'], 'aereo'),
        generatorConnection: _s(m['generatorConnection'], 'entre_padrao_quadro'),
        privateTransformer: _b(m['privateTransformer']),
        groupedMetering: _b(m['groupedMetering']),
        isExpansion: _b(m['isExpansion']),
        installedLoadKw: _d(m['installedLoadKw']),
        installationType: _s(m['installationType'], 'telhado'),
        roofType: _s(m['roofType']),
        moduleBrand: _s(m['moduleBrand']),
        moduleModel: _s(m['moduleModel']),
        modulePowerW: _d(m['modulePowerW']),
        moduleQty: _i(m['moduleQty']),
        moduleVmp: _d(m['moduleVmp']),
        moduleImp: _d(m['moduleImp']),
        moduleVoc: _d(m['moduleVoc']),
        moduleIsc: _d(m['moduleIsc']),
        inverterBrand: _s(m['inverterBrand']),
        inverterModel: _s(m['inverterModel']),
        inverterPowerKw: _d(m['inverterPowerKw']),
        inverterQty: _i(m['inverterQty'], 1),
        inverterMaxCurrentA: _d(m['inverterMaxCurrentA']),
        inverterVoltageV: _d(m['inverterVoltageV'], 220),
        inverterMppts: _i(m['inverterMppts'], 2),
        inverterMaxDcVoltage: _d(m['inverterMaxDcVoltage']),
        isMicroinverter: _b(m['isMicroinverter']),
        hasBattery: _b(m['hasBattery']),
        gridZero: _b(m['gridZero']),
        kitSupplier: _s(m['kitSupplier']),
        hasStringBox: _b(m['hasStringBox']),
        alreadyInstalled: _b(m['alreadyInstalled']),
        expectedConnection: _s(m['expectedConnection']),
        files: ((m['files'] as List?) ?? [])
            .map((e) => HomologationFile.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        notes: _s(m['notes']),
        createdAt: (m['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        updatedAt: (m['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        submittedAt: (m['submittedAt'] as Timestamp?)?.toDate(),
      );

  /// Cópia a partir de um mapa parcial (o assistente edita campo a campo).
  HomologationProject merge(Map<String, dynamic> changes) {
    final m = toMap()..addAll(changes);
    return HomologationProject.fromMap(m, id);
  }
}

/// Dados do responsável técnico e da empresa (carimbo). Doc `homologation_engineers/{companyId}`.
class EngineerProfile {
  final String name;
  final String title; // engenheiro | tecnico
  final String council; // CREA-MT | CRT-05
  final String registry; // nº do registro
  final String rnp;
  final String cpf;
  final String email;
  final String phone;
  final String companyName;
  final String companyCnpj;
  final String companyAddress;
  final String city;
  final String logoUrl;

  const EngineerProfile({
    this.name = '',
    this.title = 'engenheiro',
    this.council = 'CREA-MT',
    this.registry = '',
    this.rnp = '',
    this.cpf = '',
    this.email = '',
    this.phone = '',
    this.companyName = '',
    this.companyCnpj = '',
    this.companyAddress = '',
    this.city = '',
    this.logoUrl = '',
  });

  bool get isTechnician => title == 'tecnico';
  String get docName => isTechnician ? 'TRT' : 'ART';
  String get titlePrefix => isTechnician ? 'Téc.' : 'Eng.';
  bool get isComplete => name.trim().isNotEmpty && registry.trim().isNotEmpty;

  Map<String, dynamic> toMap() => {
        'name': name,
        'title': title,
        'council': council,
        'registry': registry,
        'rnp': rnp,
        'cpf': cpf,
        'email': email,
        'phone': phone,
        'companyName': companyName,
        'companyCnpj': companyCnpj,
        'companyAddress': companyAddress,
        'city': city,
        'logoUrl': logoUrl,
      };

  factory EngineerProfile.fromMap(Map<String, dynamic>? m) {
    m ??= {};
    String s(String k, [String d = '']) => (m![k] as String?) ?? d;
    return EngineerProfile(
      name: s('name'),
      title: s('title', 'engenheiro'),
      council: s('council', 'CREA-MT'),
      registry: s('registry'),
      rnp: s('rnp'),
      cpf: s('cpf'),
      email: s('email'),
      phone: s('phone'),
      companyName: s('companyName'),
      companyCnpj: s('companyCnpj'),
      companyAddress: s('companyAddress'),
      city: s('city'),
      logoUrl: s('logoUrl'),
    );
  }
}

/// Situação do módulo para a conta (teste de 30 dias).
class HomologationAccess {
  final bool hasModule; // já ativou (teste ou pago)
  final DateTime? trialStartedAt;
  final bool paid;
  static const trialDays = 30;

  const HomologationAccess({this.hasModule = false, this.trialStartedAt, this.paid = false});

  DateTime? get trialEndsAt => trialStartedAt?.add(const Duration(days: trialDays));
  int get trialDaysLeft {
    final end = trialEndsAt;
    if (end == null) return 0;
    final d = end.difference(DateTime.now()).inHours / 24.0;
    return d <= 0 ? 0 : d.ceil();
  }

  bool get trialExpired => !paid && trialStartedAt != null && trialDaysLeft == 0;
  bool get isActive => hasModule && (paid || !trialExpired);

  factory HomologationAccess.fromCompany(Map<String, dynamic>? company) {
    final h = Map<String, dynamic>.from((company?['homologation'] as Map?) ?? {});
    return HomologationAccess(
      hasModule: h['enabled'] == true,
      trialStartedAt: (h['trialStartedAt'] as Timestamp?)?.toDate(),
      paid: h['paid'] == true,
    );
  }
}
