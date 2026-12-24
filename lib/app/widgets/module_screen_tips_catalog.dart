import 'package:flutter/material.dart';
import '../layout/app_sidebar.dart';
import 'feature_guided_tour.dart';

/// Catálogo central de "Dicas da Tela" para todos os módulos do sistema.
/// (O módulo `products` possui seu tour dedicado em `products_view.dart`.)
class ModuleScreenTipsCatalog {
  static List<TourStep> stepsFor(AppSidebarItem item) {
    switch (item) {
      case AppSidebarItem.dashboard:
        return const [
          TourStep(
            title: 'Bem-vindo ao Painel Executivo TAOS! 🚀',
            description:
                'Aqui você acompanha em tempo real suas propostas, vendas fechadas, potência ofertada (kWp) e o ranking da equipe comercial.',
            icon: Icons.dashboard_rounded,
            iconColor: Color(0xFF6366F1),
            badgeText: 'DICA 1 DE 3 • VISÃO GERAL',
            badgeColor: Color(0xFF6366F1),
          ),
          TourStep(
            title: 'Atalhos Rápidos & Busca Global (CTRL+K) ⚡',
            description:
                'Use os botões no topo para criar Nova Usina, Nova Proposta ou Novo Cliente em 1 clique, ou pressione CTRL+K para localizar qualquer registro instantaneamente.',
            icon: Icons.bolt_rounded,
            iconColor: Color(0xFFF59E0B),
            badgeText: 'DICA 2 DE 3 • AGILIDADE',
            badgeColor: Color(0xFFF59E0B),
          ),
          TourStep(
            title: 'Dúvidas Rápidas? Fale com o Suporte 💬',
            description:
                'Sempre que precisar rever estas instruções, clique em "Dicas da Tela" no topo. Se não encontrar o que procura, clique em "Chat com Suporte" aqui embaixo.',
            icon: Icons.support_agent_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 3 DE 3 • SUPORTE',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.clients:
        return const [
          TourStep(
            title: 'Gestão de Clientes & Conta de Energia com I.A. 📄',
            description:
                'Cadastre clientes Pessoa Física ou Jurídica. Ao clicar em "Novo Cliente", você pode importar a conta de energia (PDF ou foto) para a I.A. preencher titular, endereço e consumo médio automaticamente.',
            icon: Icons.people_alt_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 1 DE 3 • LEITURA COM I.A.',
            badgeColor: Color(0xFF10B981),
          ),
          TourStep(
            title: 'CEP Automático e Histórico Completo 📍',
            description:
                'Ao digitar o CEP, o endereço é preenchido automaticamente via ViaCEP. Você também pode abrir o histórico do cliente para ver propostas e contratos vinculados.',
            icon: Icons.location_on_rounded,
            iconColor: Color(0xFF38BDF8),
            badgeText: 'DICA 2 DE 3 • CADASTRO RÁPIDO',
            badgeColor: Color(0xFF38BDF8),
          ),
          TourStep(
            title: 'Precisa de Ajuda? Chame o Suporte 💬',
            description:
                'Clique em "Dicas da Tela" no topo sempre que quiser rever este guia, ou use "Chat com Suporte" abaixo para tirar dúvidas na hora.',
            icon: Icons.support_agent_rounded,
            iconColor: Color(0xFF6366F1),
            badgeText: 'DICA 3 DE 3 • SUPORTE',
            badgeColor: Color(0xFF6366F1),
          ),
        ];

      case AppSidebarItem.suppliers:
        return const [
          TourStep(
            title: 'Cadastro de Fornecedores & Distribuidoras 🏭',
            description:
                'Centralize seus distribuidores de equipamentos solares e parceiros com CNPJ, contatos comerciais, condições de pagamento e endereço automático por CEP.',
            icon: Icons.local_shipping_rounded,
            iconColor: Color(0xFF06B6D4),
            badgeText: 'DICA 1 DE 2 • PARCEIROS',
            badgeColor: Color(0xFF06B6D4),
          ),
          TourStep(
            title: 'Vínculo Direto com o Catálogo 🔗',
            description:
                'Fornecedores cadastrados aqui ficam disponíveis para seleção ao montar Usinas e cadastrar módulos ou inversores, facilitando cotações e pedidos.',
            icon: Icons.inventory_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 2 DE 2 • INTEGRAÇÃO',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.proposals:
        return const [
          TourStep(
            title: 'Propostas Comerciais & Funil Kanban 📊',
            description:
                'Acompanhe seus orçamentos em tabela ou arrastando os cards no Funil Kanban entre as etapas de negociação, envio e fechamento.',
            icon: Icons.description_rounded,
            iconColor: Color(0xFF6366F1),
            badgeText: 'DICA 1 DE 3 • FUNIL DE VENDAS',
            badgeColor: Color(0xFF6366F1),
          ),
          TourStep(
            title: 'PDF Profissional + Link Web Interativo 🌐',
            description:
                'Cada proposta gera PDF personalizado com cálculos de payback, economia mensal e geração estimada, além de link para envio direto no WhatsApp.',
            icon: Icons.picture_as_pdf_rounded,
            iconColor: Color(0xFFF59E0B),
            badgeText: 'DICA 2 DE 3 • APRESENTAÇÃO',
            badgeColor: Color(0xFFF59E0B),
          ),
          TourStep(
            title: 'Filtro por Vendedor & Conversão em Contrato ✅',
            description:
                'Gerentes podem filtrar propostas por operador e transformar qualquer proposta aprovada em Contrato Jurídico em 1 clique.',
            icon: Icons.gavel_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 3 DE 3 • FECHAMENTO',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.roofScans:
        return const [
          TourStep(
            title: 'Escaneamento de Telhado em RA 📐',
            description:
                'No app do celular, caminhe sobre o telhado e marque os cantos de cada água com a câmera. O app desenha a planta 2D com as medidas, que você pode editar.',
            icon: Icons.view_in_ar_rounded,
            iconColor: Color(0xFFF97316),
            badgeText: 'DICA 1 DE 1 • ESCANEAMENTO',
            badgeColor: Color(0xFFF97316),
          ),
        ];

      case AppSidebarItem.roofStudies:
        return const [
          TourStep(
            title: 'Estúdio Solar 2D/3D & I.A. Telhado 🛰️',
            description:
                'Busque o endereço ou CEP no satélite, demarque o telhado e use a ferramenta "I.A TELHADO" para detectar águas, cumeeiras, preencher placas e gerar o render arquitetônico 2D.',
            icon: Icons.solar_power_rounded,
            iconColor: Color(0xFFF59E0B),
            badgeText: 'DICA 1 DE 3 • SATÉLITE & I.A.',
            badgeColor: Color(0xFFF59E0B),
          ),
          TourStep(
            title: 'Simulação de Sombreamento & Modelo 3D ☀️',
            description:
                'Teste o sol ao longo do dia (horário e estação do ano), visualize em 3D e capture as fotos do estudo para anexar automaticamente na proposta.',
            icon: Icons.view_in_ar_rounded,
            iconColor: Color(0xFF38BDF8),
            badgeText: 'DICA 2 DE 3 • SOMBRAS & 3D',
            badgeColor: Color(0xFF38BDF8),
          ),
          TourStep(
            title: 'Integração Direta com Propostas 📄',
            description:
                'Salve o estudo solar para vincular a potência exata (kWp), quantidade de placas e imagens ao orçamento do cliente.',
            icon: Icons.check_circle_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 3 DE 3 • RESULTADO',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.contracts:
        return const [
          TourStep(
            title: 'Editor de Contratos Estilo Word 📝',
            description:
                'Crie minutas a partir de propostas aprovadas com preenchimento automático de CPF/CNPJ, endereço e equipamentos. Formate com negrito, tamanho de fonte e alinhamento sem marcações visíveis.',
            icon: Icons.gavel_rounded,
            iconColor: Color(0xFF6366F1),
            badgeText: 'DICA 1 DE 3 • EDITOR VISUAL',
            badgeColor: Color(0xFF6366F1),
          ),
          TourStep(
            title: 'Salve o Padrão da Sua Empresa 🏢',
            description:
                'Ajustou o texto jurídico do seu jeito? Clique em "Salvar Padrão da Empresa" para que todos os próximos contratos já nasçam com o seu modelo.',
            icon: Icons.bookmark_added_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 2 DE 3 • MODELO PRÓPRIO',
            badgeColor: Color(0xFF10B981),
          ),
          TourStep(
            title: 'Prévia Rápida & Impressão A4 🖨️',
            description:
                'Confira o documento na Prévia Rápida ou Lupa Flutuante e gere o PDF multipáginas pronto para assinatura.',
            icon: Icons.print_rounded,
            iconColor: Color(0xFF38BDF8),
            badgeText: 'DICA 3 DE 3 • PDF FINAL',
            badgeColor: Color(0xFF38BDF8),
          ),
        ];

      case AppSidebarItem.homologation:
        return const [
          TourStep(
            title: 'Homologação com IA ⚡',
            description:
                'Envie RG/CNH, fatura e cotação do kit: a IA preenche o projeto. O engenheiro gera prancha, memorial e formulários da Energisa.',
            icon: Icons.verified_rounded,
            iconColor: Color(0xFFF59E0B),
            badgeText: 'DICA 1 DE 1 • HOMOLOGAÇÃO',
            badgeColor: Color(0xFFF59E0B),
          ),
        ];

      case AppSidebarItem.invoices:
        return const [
          TourStep(
            title: 'Notas fiscais de serviço 🧾',
            description:
                'Em Configurações, preencha os dados fiscais e envie o certificado A1. Comece no ambiente de TESTE e depois ligue Produção.',
            icon: Icons.receipt_long_rounded,
            iconColor: Color(0xFF6366F1),
            badgeText: 'DICA 1 DE 2 • CONFIGURAR',
            badgeColor: Color(0xFF6366F1),
          ),
          TourStep(
            title: 'Emita, baixe e cancele 📄',
            description:
                'Clique em EMITIR NOTA, escolha o cliente e o valor. Depois baixe o PDF e o XML ou cancele pela lista. Dúvidas? Aba Ajuda.',
            icon: Icons.picture_as_pdf_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 2 DE 2 • EMITIR',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.monitoring:
        return const [
          TourStep(
            title: 'Conecte os portais dos inversores ☀️',
            description:
                'Clique em "Conectar inversor", escolha a marca e informe o login do portal (do cliente ou a sua conta de instalador). As usinas da conta são importadas na hora.',
            icon: Icons.solar_power_rounded,
            iconColor: Color(0xFFF59E0B),
            badgeText: 'DICA 1 DE 2 • CONEXÃO',
            badgeColor: Color(0xFFF59E0B),
          ),
          TourStep(
            title: 'Vincule cada usina ao cliente 🔗',
            description:
                'Abra a usina para ver a geração dos últimos 30 dias e vincular ao cliente do CRM. Usinas offline ou com alarme aparecem no topo da lista.',
            icon: Icons.link_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 2 DE 2 • CLIENTES',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.finance:
        return const [
          TourStep(
            title: 'Controle Financeiro & Fluxo de Caixa 💰',
            description:
                'Gerencie contas a receber, entradas de projetos fechados, despesas operacionais e acompanhe o saldo consolidado do mês.',
            icon: Icons.account_balance_wallet_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 1 DE 2 • FLUXO DE CAIXA',
            badgeColor: Color(0xFF10B981),
          ),
          TourStep(
            title: 'Conciliação e Status de Pagamentos ✅',
            description:
                'Filtre lançamentos por período ou status (Pago, Pendente, Atrasado) e dê baixa nas parcelas rapidamente.',
            icon: Icons.receipt_long_rounded,
            iconColor: Color(0xFF38BDF8),
            badgeText: 'DICA 2 DE 2 • RECEBIMENTOS',
            badgeColor: Color(0xFF38BDF8),
          ),
        ];

      case AppSidebarItem.solarCredits:
        return const [
          TourStep(
            title: 'Gestão de Créditos Solar (GD) & Faturas ⚡',
            description:
                'Controle usinas geradoras e unidades beneficiárias de geração compartilhada, calculando rateios e faturas mensais com clareza.',
            icon: Icons.electric_bolt_rounded,
            iconColor: Color(0xFFF59E0B),
            badgeText: 'DICA 1 DE 2 • GERAÇÃO DISTRIBUÍDA',
            badgeColor: Color(0xFFF59E0B),
          ),
          TourStep(
            title: 'Boletos Demonstrativos & Alertas 📅',
            description:
                'Acompanhe vencimentos, gere demonstrativos em PDF e receba alertas de faturas próximas do vencimento.',
            icon: Icons.notifications_active_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 2 DE 2 • COBRANÇA GD',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.users:
        return const [
          TourStep(
            title: 'Equipe, Hierarquia & Permissões (RBAC) 👥',
            description:
                'Cadastre vendedores e gerentes, defina exatamente quais telas cada operador pode acessar ou editar (ícone de engrenagem) e acompanhe a produção individual.',
            icon: Icons.manage_accounts_rounded,
            iconColor: Color(0xFF6366F1),
            badgeText: 'DICA 1 DE 2 • CONTROLE DE ACESSO',
            badgeColor: Color(0xFF6366F1),
          ),
          TourStep(
            title: 'Dossiê 360º do Vendedor 📊',
            description:
                'Clique no ícone de gráfico em qualquer operador para abrir o Dossiê 360º com propostas, usinas, contratos e taxa de conversão em tempo real.',
            icon: Icons.analytics_outlined,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 2 DE 2 • DESEMPENHO',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.settings:
        return const [
          TourStep(
            title: 'Configurações da Empresa & Parâmetros ⚙️',
            description:
                'Personalize os dados da sua integradora, logomarca para propostas e contratos, além dos parâmetros técnicos de irradiação e cálculo solar.',
            icon: Icons.settings_rounded,
            iconColor: Color(0xFF38BDF8),
            badgeText: 'DICA 1 DE 2 • IDENTIDADE',
            badgeColor: Color(0xFF38BDF8),
          ),
          TourStep(
            title: 'Chave de I.A. & Preferências 🤖',
            description:
                'Configure suas preferências do sistema e conte com o Chat com Suporte abaixo sempre que precisar de ajuda.',
            icon: Icons.auto_awesome_rounded,
            iconColor: Color(0xFF6366F1),
            badgeText: 'DICA 2 DE 2 • RECURSOS',
            badgeColor: Color(0xFF6366F1),
          ),
        ];

      case AppSidebarItem.technicalVisits:
        return const [
          TourStep(
            title: 'Visitas Técnicas em Campo 📸',
            description:
                'Acompanhe fotos, PDFs, arquivos ZIP e observações enviadas pelos técnicos no WhatsApp ou cadastradas pelo painel.',
            icon: Icons.engineering_rounded,
            iconColor: Color(0xFF38BDF8),
            badgeText: 'DICA 1 DE 2 • VISTORIAS',
            badgeColor: Color(0xFF38BDF8),
          ),
          TourStep(
            title: 'Da Visita para a Proposta 🚀',
            description:
                'Abra qualquer visita técnica para baixar anexos, atualizar o status ou gerar uma proposta comercial para o cliente.',
            icon: Icons.description_outlined,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 2 DE 2 • CONVERSÃO',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.sites:
      case AppSidebarItem.marketingStudio:
      case AppSidebarItem.masterAiQuotas:
        return const [
          TourStep(
            title: 'Central de Recursos & Estúdio TAOS ✨',
            description:
                'Utilize esta área para gerenciar campanhas, materiais ou cotas de Inteligência Artificial do ecossistema.',
            icon: Icons.auto_awesome_rounded,
            iconColor: Color(0xFF6366F1),
            badgeText: 'DICA 1 DE 2 • VISÃO GERAL',
            badgeColor: Color(0xFF6366F1),
          ),
          TourStep(
            title: 'Precisa de Suporte Rápido? 💬',
            description:
                'Clique em "Chat com Suporte" abaixo para tirar qualquer dúvida diretamente com nossa equipe.',
            icon: Icons.support_agent_rounded,
            iconColor: Color(0xFF10B981),
            badgeText: 'DICA 2 DE 2 • ATENDIMENTO',
            badgeColor: Color(0xFF10B981),
          ),
        ];

      case AppSidebarItem.products:
        return const [];
    }
  }
}
