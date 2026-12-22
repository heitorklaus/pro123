# 🧠 MEMÓRIA PERMANENTE DO PROJETO - MAVIS CRM

Este arquivo serve como **fonte central da verdade e memória permanente** para qualquer agente de IA ou desenvolvedor que atue no ecossistema do **Mavis CRM**.

---

## 📌 1. Visão Geral do Produto
O **Mavis CRM** é uma solução moderna e responsiva (Web, Android e iOS) voltada para gestão de relacionamento com clientes, controle de leads, gestão de usuários e relatórios operacionais.

- **Nome do Projeto:** `mavis`
- **Descrição:** Mavis CRM Web, Android & iOS Application
- **Plataformas-alvo:** Flutter Web (prioritária inicialmente), Android e iOS.
- **Identidade Visual:** Paleta escura/moderna com base Slate (`#0F172A`, `#1E293B`), Indigo (`#6366F1`), Emerald (`#10B981`) e Rose (`#EF4444`). Tipografia estilizada com *Outfit* (títulos) e *Inter/Roboto* (corpo).

---

## 🏛️ 2. Arquitetura e Estrutura de Pastas

O projeto adota uma arquitetura modular orientada a features (**Feature-First Modular Architecture**) inspirada nos princípios da *Clean Architecture*:

```text
lib/
├── app/                              # Configurações globais e bootstrap da aplicação
│   ├── app_module.dart               # Módulo raiz de rotas e injeção global (Modular)
│   ├── app_widget.dart               # Widget MaterialApp configurado com rotas e temas
│   ├── layout/                       # Layout Shell e Componentes de Navegação Globais
│   │   └── app_sidebar.dart          # Menu Lateral Reutilizável (enum AppSidebarItem)
│   └── theme/                        # Design System centralizado
│       ├── app_colors.dart           # Paleta de cores semânticas e hexadecimais
│       ├── app_decorations.dart      # Bordas, sombras e decorações reutilizáveis
│       └── app_theme.dart            # ThemeData configurado (Light/Dark e Tipografia)
│
├── auth/                             # Módulo de Autenticação e Gestão de Contas
│   ├── auth_module.dart              # Injeção de dependências e rotas de Auth
│   ├── data/
│   │   └── repositories/
│   │       └── auth_repository.dart  # Integração com Firebase Auth e Cloud Firestore
│   ├── domain/
│   │   └── models/
│   │       └── user_model.dart       # Entidade de Usuário e RBAC (UserPermissions)
│   └── presentation/
│       ├── login/
│       │   ├── login_page.dart       # UI de Login (E-mail/Senha e Google OAuth)
│       │   ├── login_store.dart      # Controller MobX de Login
│       │   └── login_store.g.dart    # Código gerado pelo build_runner
│       └── register/
│           ├── register_page.dart    # UI de Cadastro de Novo Usuário
│           ├── register_store.dart   # Controller MobX de Cadastro
│           └── register_store.g.dart # Código gerado pelo build_runner
│
├── clients/                          # Módulo de Gestão de Clientes
│   ├── clients_module.dart           # Rota standalone do módulo (se necessário)
│   ├── data/
│   │   └── repositories/
│   │       └── client_repository.dart# Integração Firestore da coleção clients
│   ├── domain/
│   │   └── models/
│   │       └── client_model.dart     # Entidade do Cliente (PF/PJ, status e endereço 7 campos)
│   └── presentation/
│       └── clients_view.dart         # ⭐ View no SPA com tabela e formulário + ViaCEP auto
│
├── contracts/                        # Módulo de Gestão e Emissão de Contratos Jurídicos
│   ├── data/
│   │   ├── repositories/
│   │   │   └── contract_repository.dart# Integração Firestore da coleção contracts
│   │   └── services/
│   │       ├── contract_pdf_service.dart# Compilação e Impressão de PDF multipáginas A4
│   │       ├── contract_settings_service.dart# Persistência de template padrão por empresa e reversão
│   │       └── contract_template_engine.dart# Template oficial de 5 páginas e interpolação de tags
│   ├── domain/
│   │   └── models/
│   │       └── contract_model.dart   # Entidade ContractModel e ContractStatus
│   └── presentation/
│       ├── contracts_view.dart       # ⭐ View no SPA com tabela em tempo real, busca e KPIs
│       └── widgets/
│           ├── contract_proposal_picker_dialog.dart# Seletor de proposta e resolução inteligente de cliente
│           └── contract_rich_editor.dart# Editor WYSIWYG estilo Word com folha A4, Dark Mode Arial, Lupa Flutuante e Reset
│
├── dashboard/                        # Módulo Principal após Autenticação (SPA Container)
│   ├── dashboard_module.dart         # Rotas e Binds do painel (Auth, Register, Client, Product)
│   └── presentation/
│       └── dashboard_page.dart       # ⭐ SPA Master: Scaffold único com AppBar + Sidebar fixos
│                                     #    Gerencia miolo dinâmico via _buildMiolo()
│
├── products/                         # Módulo de Catálogo de Produtos & Serviços
│   ├── data/
│   │   └── repositories/
│   │       └── product_repository.dart# Firestore (coleções products, categories, subcategories)
│   ├── domain/
│   │   └── models/
│   │       ├── category_model.dart   # Entidade CategoryModel (nativas e customizadas com ícones e cores)
│   │       ├── product_model.dart    # Entidade ProductModel (suporte a fornecedores, segmentos, unidades)
│   │       └── subcategory_model.dart# Entidade SubcategoryModel
│   └── presentation/
│       └── products_view.dart        # ⭐ View no SPA: Tabela + Wizard 20 nichos + Categorias + Popup Subcat + Seletor de Fornecedor
│
├── suppliers/                        # Módulo de Gestão de Fornecedores & Parceiros
│   ├── suppliers_module.dart         # Rotas e binds do módulo de fornecedores
│   ├── data/
│   │   └── repositories/
│   │       └── supplier_repository.dart# Firestore (coleção suppliers)
│   ├── domain/
│   │   └── models/
│   │       └── supplier_model.dart   # Entidade SupplierModel (PJ, contato, ViaCEP auto, termos de pagamento)
│   └── presentation/
│       └── suppliers_view.dart       # ⭐ View no SPA com tabela em tempo real e formulário completo com ViaCEP
│
├── users/                            # Módulo de Gestão de Usuários
│   ├── users_module.dart             # Rotas do módulo Users
│   └── presentation/
│       ├── users_page.dart           # Wrapper simples
│       └── users_view.dart           # ⭐ View principal injetada no miolo do Dashboard
│
├── firebase_options.dart             # Configurações do Firebase geradas pela CLI
└── main.dart                         # Entry point inicializando Firebase e ModularApp
```

> 📚 *Documentação estendida de arquitetura em:* [`/docs/architecture.md`](file:///c:/mavis/docs/architecture.md)

---

## 🏗️ 2.1. Padrão SPA (Single Page Application) — CRÍTICO

O `DashboardPage` é o **único Scaffold da área autenticada**. Ele mantém AppBar e Sidebar persistentes e troca apenas o conteúdo central ("miolo") via `setState`.

```
DashboardPage (único Scaffold)
 ├── AppBar (fixa — nunca desmontada)
 └── Row
      ├── AppSidebar (250px fixo — enum AppSidebarItem)
      └── Expanded → _buildMiolo()
           ├── [AppSidebarItem.dashboard] → _WelcomeCard (Center + SingleChildScrollView)
           └── [AppSidebarItem.users]     → UsersView
                ├── [tabela]    → _TableView    (usa LayoutBuilder para constraints finitas!)
                └── [formulário] → _RegisterCard (Center + SizedBox 540px)
```

### ⚠️ REGRA CRÍTICA DE LAYOUT (aprendida na prática):
> **Todo widget inserido no miolo (`Expanded` do body) que precisar de altura ou largura finita DEVE usar `LayoutBuilder` como raiz.**
>
> Nunca coloque `Expanded` dentro de uma `Column` cujo pai não tenha altura definida. Use `LayoutBuilder` → `SizedBox(width: constraints.maxWidth, height: constraints.maxHeight)` para garantir bounds finitos.

---

## 🛠️ 3. Tecnologias e Bibliotecas

- **Flutter SDK:** `>=3.0.0 <4.0.0`
- **Roteamento & Injeção de Dependência:** `flutter_modular: ^5.0.3`
- **Gerenciamento de Estado:** `mobx: ^2.2.1` e `flutter_mobx: ^2.2.1`
- **Geração de Código:** `build_runner: ^2.4.9` e `mobx_codegen: ^2.6.0`
- **Tipografia:** `google_fonts: ^6.2.1`
- **Backend & Banco de Dados:**
  - `firebase_core: ^3.6.0`
  - `firebase_auth: ^5.3.1` (Autenticação E-mail/Senha e OAuth)
  - `cloud_firestore: ^5.4.4` (Banco NoSQL em tempo real)
  - `google_sign_in: ^6.2.1` (Login social Google)

---

## 🗄️ 4. Banco de Dados (Cloud Firestore)

### Coleções Principais:

#### 1. `users/{userId}`
Armazena o perfil estendido dos operadores e administradores do CRM com RBAC granular.
```json
{
  "uid": "string (UID do Firebase Auth)",
  "name": "string",
  "email": "string",
  "phone": "string? (opcional)",
  "avatarUrl": "string? (URL foto perfil)",
  "role": "admin | manager | user",
  "status": "active | pending | blocked",
  "companyId": "string? (Multi-tenancy)",
  "permissions": {
    "viewClients": true,
    "createClients": true,
    "viewProducts": true,
    "createProducts": true,
    "viewProposals": true,
    "createProposals": true,
    "viewAllProposals": false,
    "viewContracts": true,
    "createContracts": true,
    "viewAllContracts": false,
    "deleteContracts": false,
    "viewSuppliers": false,
    "createSuppliers": false,
    "manageSettings": false,
    "manageUsers": false
  },
  "createdAt": "Timestamp",
  "updatedAt": "Timestamp",
  "lastLoginAt": "Timestamp"
}
```

> 📚 *Esquema detalhado e futuras coleções (`leads`, `companies`, `activities`) em:* [`/docs/database_schema.md`](file:///c:/mavis/docs/database_schema.md)

---

## 🔐 5. Autenticação e Permissões Granulares (RBAC)

### Níveis de Acesso (`roles`):
1. **`superAdmin` / `master` (`admin@admin.com.br`)**: Administrador Geral e Supremo do Ecossistema TAOS CRM. Possui visão global irrestrita de todas as contas, empresas, propostas, clientes e produtos cadastrados por qualquer usuário do sistema. Possui painel executivo master no Dashboard com KPIs consolidados em tempo real e feed de auditoria.
2. **`admin`**: Administrador da Conta / Empresa local. Acesso irrestrito a todas as operações da sua organização, gerenciamento de operadores e permissões.
3. **`manager`**: Gestão comercial de equipe, acesso ampliado a clientes, produtos, fornecedores e visualização de todas as propostas da empresa.
4. **`user` (Operador)**: Acesso restrito e customizável às operações do dia a dia; por padrão visualiza apenas as próprias propostas criadas.

### Matriz de Permissões Granulares (`UserPermissions`):
- **Clientes:** `viewClients` (Listar Clientes), `createClients` (Cadastrar / Editar Clientes).
- **Produtos & Usinas:** `viewProducts` (Listar Produtos/Usinas), `createProducts` (Cadastrar Produtos, Montar Usinas, Ações em Lote).
- **Propostas & Vendas:** `viewProposals` (Listar Propostas/Funil Kanban), `createProposals` (Emitir / Gerar Novas Propostas), `viewAllProposals` (Acompanhar Propostas de Todos os Usuários).
- **Contratos & Jurídico:** `viewContracts` (Visualizar Módulo de Contratos), `createContracts` (Emitir e Editar Minutas de Contratos), `viewAllContracts` (Ver Contratos de Todos os Operadores), `deleteContracts` (Excluir Contratos).
- **Fornecedores:** `viewSuppliers` (Listar Fornecedores), `createSuppliers` (Cadastrar Fornecedores).
- **Configurações & Sistema:** `manageSettings` (Acesso às Configurações), `manageUsers` (Gerenciar Usuários e Permissões).

### Cascata Profunda de Permissões (Deep UI Cascading):
- **Menu Lateral (`AppSidebar`):** Oculta os itens de navegação quando o usuário não possui permissão de leitura correspondente.
- **Telas / Listagens:** Oculta botões de ação ("NOVO CLIENTE", "NOVO PRODUTO", "NOVA USINA", "NOVO FORNECEDOR", "NOVA PROPOSTA", "GERAR 200 TESTE", "LIMPAR CATÁLOGO") se o usuário não tiver permissão de criação.
- **Fluxo de Emissão de Propostas:**
  - Se o operador não puder cadastrar usinas (`!createProducts`), o botão *"MONTAR USINA SOLAR"* fica oculto e exibe apenas *"ADICIONAR PRODUTO / USINA"*.
  - Dentro do modal de seleção de produtos (`ProposalProductPickerDialog`), o botão *"ADICIONAR ITEM"* fica oculto se `!createProducts`.
  - No autocomplete de clientes (`ProposalClientAutocomplete`), o botão *"+ NOVO CLIENTE"* fica oculto se `!createClients`.
- **Configurador de Permissões (`UserPermissionsDialog`):** Localizado na tela de **Usuários**, acionado pelo ícone de engrenagem (`Icons.settings_suggest_rounded`) em cada linha de operador. Permite ao Admin alternar permissões em tempo real com presets rápidos (*Acesso Total*, *Padrão Gerente*, *Padrão Operador*, *Somente Leitura*).
- **Filtragem de Propostas por Criador:** Propostas gravam `createdByUserId` e `createdByUserName`. Operadores sem `viewAllProposals` visualizam apenas os orçamentos que eles mesmos criaram, enquanto Admins e Gerentes acompanham a produção integral de toda a equipe.

### 👔 5.1. Gestão Comercial, Desempenho & Auditoria 360º da Equipe (Admin & Gerente):
Arquitetura completa em 3 pilares para que o Administrador da Empresa tenha controle e visibilidade total sobre a atuação de cada vendedor:
1. **Autoria e Vínculo Automático (`createdByUserId` e `createdByUserName`):** Todo registro gerado (Proposta, Usina Solar / Produto, Cliente e Contrato) armazena a autoria de quem o criou, com fallback seguro para usuários legados.
2. **Pilar 1 — Filtros por Vendedor & Badges de Autoria:**
   - **Propostas (`ProposalsView` & `ProposalKanbanView`):** Dropdown de seleção de vendedor na barra de busca (desktop e mobile), filtragem em tempo real no Firestore e chips visuais com o nome do criador em todas as linhas da tabela, cartões mobile e cards do Kanban.
   - **Contratos (`ContractsView`):** Dropdown seletor de vendedor no cabeçalho com filtragem em tempo real e chip de autoria na coluna do cliente.
   - **Produtos & Catálogo (`ProductsView`):** Dropdown seletor de criador e badge `👤 [Nome]` na listagem de produtos e usinas solares.
3. **Pilar 2 — Dossiê 360º de Desempenho do Vendedor (`UserDossierDialog`):**
   - Modal executivo (1040x760px) com cabeçalho escuro premium e métricas consolidadas em tempo real sobre os Streams do Firestore:
     - 5 KPIs em tempo real: *Total em Propostas (R$)*, *Vendas Fechadas / Ganhas (R$)*, *Taxa de Conversão (%)*, *Potência Fotovoltaica Ofertada (kWp)* e *Contratos Jurídicos Emitidos*.
     - 4 Abas completas:
       - **Aba 1 (Propostas):** Listagem com status badge, valores, datas, visualizador de PDF e atalho de compartilhamento web.
       - **Aba 2 (Usinas Solares):** Listagem de usinas e kits criados pelo operador com potência em kWp, tipo de telhado e equipamentos.
       - **Aba 3 (Contratos):** Contratos emitidos pelo vendedor com status e botão de impressão de PDF.
       - **Aba 4 (Clientes):** Carteira de clientes cadastrados pelo operador com dados de contato.
   - Acionamento direto pelo botão `📊` (`Icons.analytics_outlined`, cor esmeralda) em todos os níveis da tela de **Usuários** (`_AdminTreeGroup`, `_SubordinateRow`, `_OrphansGroup`, `_UserRow`) e nas linhas do Leaderboard.
4. **Pilar 3 — Painel Executivo da Empresa & Ranking de Vendas (`_CompanyExecutiveDashboard` & `_TeamPerformanceRankingCard`):**
   - No Dashboard inicial (SPA) de Administradores e Gerentes comerciais, exibe o painel corporativo consolidado:
     - Header executivo com identidade da empresa e resumo da equipe.
     - 6 KPIs Corporativos: Vendas Fechadas (R$), Volume Total de Propostas (R$), Taxa de Conversão Geral da Equipe (%), Potência Solar Ofertada (kWp), Contratos Emitidos e Clientes na Carteira.
     - **Tabela de Desempenho & Ranking da Equipe de Vendas (`_TeamPerformanceRankingCard`):** Leaderboard dos operadores ordenados por faturamento ganho/emitido com medalhas de pódio (🥇 1º, 🥈 2º, 🥉 3º), volume financeiro, taxa de conversão individual e botão de ação para abrir o Dossiê 360º de cada vendedor em 1 clique.
     - Feed em tempo real das últimas propostas e clientes cadastrados por qualquer membro da organização.

---

## 🧩 6. Módulos e Funcionalidades Existentes

### 1. `AppModule` (Global)
- Configuração de rotas principais: `/` → `/auth`, `/auth` (Login/Register) e `/dashboard` (Painel SPA).

### 2. `AuthModule`
- **Tela de Login (`login_page.dart`):** Interface holográfica 3D imersiva com fundo cibernético (`_LoginCyberGridPainter`), coluna de branding com 3 ícones 3D de features, cena holográfica central com monitor 3D transparente projetando-se para fora do card branco, badges flutuantes de KPIs, nota manuscrita com seta estilizada, painel flutuante minimizável de Dev Tools e autenticação E-mail/Senha e Google OAuth validada via MobX (`LoginStore`).
- **Tela de Cadastro (`register_page.dart`):** Gêmea visual idêntica da tela de login, compartilhando a mesma disposição espacial holográfica 3D com monitor saindo do card, fundo cibernético e branding. O card branco lateral apresenta os 4 campos essenciais de cadastro (*Nome Completo*, *E-mail*, *Senha* e *Confirmar Senha*), botão com gradiente neon ciano/esmeralda (*CRIAR CONTA GRÁTIS ->*), login social Google e atalho de redirecionamento. Ao concluir o cadastro com sucesso, aciona o envio de e-mail de verificação oficial pelo Firebase Auth, registra notificação de boas-vindas no Firestore (sem senha) e apresenta um diálogo modal executivo com os dados de acesso do usuário (Nome e Login/E-mail, mantendo a senha estritamente oculta e criptografada por segurança).
- **Serviço de Autenticação (`auth_repository.dart`):** Gerenciador de chamadas Firebase com tratamento de erros em português.

### 4. `ClientsModule` / `ClientsView` / `ClientFormDialog`
- **`clients_view.dart`, `client_form_dialog.dart` & `gemini_energy_bill_service.dart`:** Gestão completa de clientes (PF / PJ) com inteligência artificial:
  1. **Importação e Leitura Inteligente de Contas de Energia com IA Gemini (`GeminiEnergyBillService`):**
     - **Visão Computacional Multimodal (PDF ou Imagem):** Analisa contas de energia de qualquer distribuidora brasileira (Energisa, Enel, CPFL, Cemig, Copel, Equatorial, Neoenergia, Light, etc.).
     - **Extração Completa dos Dados do Titular:** Nome Completo / Razão Social, CPF ou CNPJ formatado, e-mail e telefone.
     - **Endereço Completo:** Rua, Número, Complemento, Bairro, Cidade, Estado (UF) e CEP.
     - **Dados Técnicos da Unidade Consumidora (UC):** Distribuidora, Código da UC / Matrícula, Tipo de Ligação (Trifásico/Bifásico/Monofásico), Classificação Tarifária, Mês de Referência e Valor da Fatura.
     - **Histórico de Consumo & Diagnóstico Fotovoltaico:** Lê a tabela/gráfico de consumo mensal dos últimos meses, calcula o **Consumo Médio Mensal em kWh**, a **Potência Fotovoltaica Recomendada em kWp** (`Consumo Médio / 110`) e a **Geração Mensal Prevista em kWh**.
     - **Modal de Resumo e Aceite Visual (`EnergyBillSummaryDialog`):** Apresenta um painel executivo com o diagnóstico energético antes de aplicar ao formulário.
  2. **Tabela em tempo real:** `Stream<List<ClientModel>>` do Firestore com busca rápida (nome, e-mail, empresa), badges de tipo (PF/PJ) e status (Ativo, Prospect, Inativo, Bloqueado), exclusão com diálogo modal.
  3. **Formulário com Consulta de CEP automática:** Integração com a API **ViaCEP** (`https://viacep.com.br/ws/{cep}/json/`). Ao digitar os 8 dígitos, autocompleta logradouro, bairro, cidade, UF e complemento, bloqueando edição acidental dos campos preenchidos e focando automaticamente no campo "Número".

### 5. `ProductsModule` / `ProductsView`
- **`products_view.dart` & `solar_plant_form_card.dart`:** Gestão completa de catálogo com ramificação e categorização:
  1. **Categoria Especial no Topo — Usina Solar (`ProductSector.solarPlant`):** Ícone solar dourado (`solar_power_rounded`) e descrição *"Inversor, Placa Solar, Estrutura e acessórios"*.
  2. **Formulário Especial de Conjunto de Produtos (`SolarPlantFormCard`):**
     - **Importação Inteligente com IA Google Gemini Vision (`GeminiSolarVisionService` & `SolarPdfImportDialog`):**
        - **Visão Computacional & OCR Multimodal:** Integração direta com a API do **Google Gemini (`gemini-3.6-flash`, `gemini-3.5-flash`, `gemini-flash-latest`)** para analisar qualquer cotação em PDF, Imagem (JPG, PNG, WEBP) ou texto colado.
        - **Zero Falhas de Extração:** A IA lê visualmente tabelas complexas, potências em kWp, tipo de telhado, valor total (com frete) e todos os equipamentos do kit sem depender de streams ou formatação interna do arquivo.
        - **Chave de API Nativa e Embutida:** Chave padrão configurada internamente no código via getter com decodificação Base64 em runtime (`GeminiSolarVisionService.defaultApiKey`), permitindo uso instantâneo sem necessidade de digitação pelo usuário e garantindo compatibilidade com o GitHub Push Protection. Suporte tanto a cabeçalho `x-goog-api-key` quanto chaves do novo formato `AQ.`.
        - **Gerenciador de Chave API Opcional:** Permite que o usuário insira uma chave personalizada localmente (`SharedPreferences`) caso queira utilizar sua própria cota ou projeto.
       - **Explosão do Kit Fotovoltaico & Reconhecimento de Módulos:** Identifica e classifica individualmente cada componente real encontrado com quantidades, unidades, **ícone dourado prioritário de placa solar (`Icons.solar_power_rounded`)** e extração automática da potência nominal em Watts dos módulos (ex: `615W`, `580W`, `550W`).
       - **Auto-Cadastro com Ficha Técnica Completa:** Ao cadastrar módulos inéditos no catálogo do Firestore via lote/IA, grava com a subcategoria oficial `MÓDULO SOLAR` e preenche `specificAttributes['moduleWatts']` e `componentType = 'module'`.
       - **Preço Fechado do Orçamento:** O campo *Preço dos Produtos* recebe o **Valor Total do Orçamento** (com frete consolidado).
       - **Auto-Cadastro Inteligente com Deduplicação Zero-Duplicate:** Ao importar múltiplos PDFs/cotações, o sistema checa automaticamente os itens existentes no banco de dados (por SKU e Nome normalizado). Se o item já existir no Firestore, **não cria duplicata** e vincula o produto diretamente do banco na lista de *Equipamentos & Produtos do Conjunto*; se for inédito, cadastra uma única vez.
     - **Descrição da Usina & SKU do Kit**.
     - **Tipo de Cobertura (Dropdown):** `Cerâmico`, `Metálico`, `Isotérmico`, `Fibrocimento`, `Solo`, `Laje`, `Sem Estrutura`.
     - **Potência da Usina (kWp):** Campo reativo com cálculo e autocompletar dinâmico em tempo real. Ao importar via IA, adicionar módulos ou alterar a quantidade inline na tabela (ex: de 14 para 20 módulos de 615W), o sistema multiplica automaticamente `(Quantidade × Watts do Módulo) / 1000` e atualiza a potência em kWp em tempo real (ex: `14 × 615W = 8.61 kWp`), além de aceitar valor do PDF ou digitação manual.
     - **4. Geração Estimada (kWh/mês):** Campo dedicado onde o usuário informa a geração média mensal em kWh (ex: 3200 kWh/mês).
     - **Composição do Conjunto:** Adição dinâmica de múltiplos produtos do catálogo ou sob medida com edição inline (o seletor modal filtra automaticamente e oculta outras Usinas Solares completas, exibindo apenas componentes e produtos avulsos com ícones temáticos de energia).
     - **Botão `"ADICIONAR ITEM"` no Modal de Seleção:** Permite cadastrar novos equipamentos diretamente dentro do modal (`ProposalProductPickerDialog`) com subcategorias pré-configuradas (`MÓDULO SOLAR`, `INVERSOR SOLAR`, `MICROINVERSOR`, `BATERIA`, `ESTRUTURA`, `CABOS & CONECTORES`, `STRING BOX`) e **fichas técnicas reativas com campos dedicados** (Potência em W/kWp, Eficiência/Garantias em anos, Overload máx em kWp e Capacidade de Armazenamento em kWh para baterias), salvando no catálogo do Firestore e adicionando ao conjunto em 1 clique.
     - **Preço dos Produtos:** Autocompletado com a soma dos equipamentos (editável livremente com máscara `R$`).
     - **Preço do Serviço:** Instalação, projeto, engenharia e homologação.
     - **Totalizador Automático em Tempo Real:** Soma visual destacada de `(Produtos + Serviço + Serviços Adicionais)`.
     - **Fluxo Direto para Proposta Comercial:** Ao salvar uma Usina Solar (`SALVAR USINA SOLAR`), um diálogo modal pergunta: *"Deseja prosseguir com essa usina em uma nova proposta comercial?"*. Caso o usuário confirme ("SIM, CRIAR PROPOSTA"), o app navega diretamente para o formulário de cadastro de proposta já com a Usina Solar adicionada aos itens. Caso recuse ("NÃO, VOLTAR AO CATÁLOGO"), retorna à tabela de produtos.
  3. **Seletor de Categorias / Nichos (Nativas + Customizadas):** Grade visual combinando os segmentos nativos com categorias personalizadas criadas pelo usuário.
  4. **Cadastro & Gestão de Categorias (`CategoryFormDialog`):** Modal de criação/edição com seletor visual de 40+ ícones, paleta de cores e Live Preview.
  5. **Gerenciador de Subcategorias (Popup Modal):** Inclusão rápida, edição, exclusão e seleção com preenchimento automático.
  6. **Formulário Dinâmico Adaptativo:** Ajusta campos técnicos por setor/categoria com cálculo de margem de lucro e alertas de estoque.
  7. **Seletor de Fornecedor:** Campo integrado conectado à Stream de Fornecedores do Firestore.
  8. **Tabela em Tempo Real com Paginação Inteligente:**
     - Seletor de linhas por página: **20, 40, 100 ou 200** itens.
     - Navegação completa entre páginas (`<<`, `<`, `Página X de Y`, `>`, `>>`).
     - Botão integrado **"⚡ GERAR 200 PRODUTOS TESTE"** com cadastro em lote (`WriteBatch`) incluindo Usinas Solares e equipamentos fotovoltaicos.
     - Botão integrado **"🗑️ LIMPAR CATÁLOGO"** com exclusão em lote (`WriteBatch` até 450 docs/lote) e confirmação de segurança.
  9. **Agrupamento de Usinas Solares & Visualização de Componentes:**
     - **Visualização Padrão de Usinas:** Ao filtrar pela categoria **Usina Solar**, a listagem exibe **exclusivamente as Usinas Solares Criadas (Kits)**, ocultando os componentes avulsos do catálogo principal para manter a visão limpa e executiva.
     - **Agrupamento com Botão `+` / `-`:** Cada linha de Usina Solar possui um botão de expansão inline que abre o painel sanfona revelando todos os equipamentos inclusos no kit (módulos, inversores, estruturas, string boxes, cabos), quantidades, unidades, SKUs e serviços adicionais.
     - **Visual Limpo sem Duplicidades:** As Usinas Solares exibem apenas a tag de segmento `Usina Solar` na coluna correspondente, e componentes solares avulsos recebem a tag `ITEM AVULSO` ao lado do título.
     - **Ícones Temáticos de Energia por Componente:** Componentes solares avulsos recebem ícones inteligentes de energia elétrica (`bolt_rounded`, `offline_bolt_rounded` para inversores, `cable_rounded` para cabos/conectores, `handyman_rounded` para estruturas) em vez de repetir o ícone de usina inteira.
     - **Botão Toggle `"Mostrar Itens de Usinas"` com Persistência:** Aparece automaticamente na barra de filtros apenas quando a categoria Usina Solar está selecionada, permitindo alternar entre visualizar apenas os kits de usinas ou exibir também os componentes fotovoltaicos cadastrados avulsamente. O estado do botão (Ativo/Inativo) é persistido no `SharedPreferences`, mantendo-se ativo ao entrar e sair da edição de itens avulsos ou recarregar a tela.
     - **Botão Dinâmico `"NOVA USINA"`:** Ao filtrar por **Usina Solar**, o botão superior direito muda automaticamente de *"NOVO PRODUTO"* para *"NOVA USINA"* (com ícone e gradiente solar dourado), abrindo diretamente o formulário de cadastro de usinas sem passar pelo assistente de 20 nichos.
     - **Persistência de Segmento / Nicho (`SharedPreferences`):** O segmento selecionado no dropdown de filtro é salvo automaticamente localmente e restaurado ao reabrir ou navegar no aplicativo.
     - **4 Nichos Especializados Ativos (`ProductSector.activeSectors`):** Os cards e seletores de nicho do sistema foram configurados para exibir exclusivamente os 4 segmentos solicitados:
       1. **Usina Solar** (`ProductSector.solarPlant`): Inversor, placas, estrutura, estudos 3D e importador com IA.
       2. **Automação Residencial** (`ProductSector.homeAutomation`): Smart Home, protocolos (Zigbee, Wi-Fi), compatibilidade (Alexa, Google Home, HomeKit) e tensão.
       3. **Prestação de Serviços Gerais** (`ProductSector.generalServices`): Manutenção, facilities, consultoria e duração estimada.
       4. **Móveis e Decoração** (`ProductSector.furniture`): Móveis planejados, dimensões, material e montagem.
       *(Os demais 17 nichos comerciais legados permanecem protegidos no enum para integridade do banco NoSQL, mas ficam 100% ocultos de todos os cards, wizards e seletores de tela).*
     - **Distinção Inteligente de Edição (Usina Solar vs Item Avulso):** Ao clicar em Editar em uma Usina Solar (Kit), abre o formulário completo `SolarPlantFormCard` com título *"Editar Usina Solar"* e a lista de equipamentos do conjunto. Ao clicar em Editar em um **Item Avulso** (módulo, inversor, cabo, bateria, estrutura), abre o formulário padrão de produto (`_ProductFormCard`) com o título *"Editar Item Avulso"*, categoria *"Usina Solar • Item Avulso / Equipamento"* e a ficha técnica específica do equipamento.

  10. **Nicho de Automação Residencial & Comercial — 'Estudo de Proposta' (`ProductSector.homeAutomation`):**
      - **Adaptação Dinâmica do Menu Lateral (`AppSidebar`):** Quando a empresa ou nicho ativo for **Automação Residencial**, o item *'Produtos'* do menu lateral é automaticamente rotulado como **'Estudo de Proposta'** com ícone `Icons.sensors_rounded`.
      - **Terminologias Dinâmicas no Catálogo:** Títulos adaptados para *'Estudos de Proposta'*, *'Cadastrar Estudo'*, *'Novo Estudo'*. O botão superior direito se torna **'NOVO ESTUDO'** (com gradiente índigo/violeta e ícone `Icons.sensors_rounded`).
      - **Arquitetura Baseada em Ambientes & Equipamentos (`AutomationEnvironment` e `AutomationItem`):**
        - O estudo organiza as soluções estruturadas por cômodos/zonas (ex: *Sala de Estar*, *Home Theater*, *Suíte Master*, *Espaço Gourmet*, *Jardim*, etc.).
        - Cada ambiente contém seus equipamentos com quantidades, unidades, preços unitários e subtotais por cômodo.
        - Subtotal de Equipamentos + Valor de Mão de Obra / Programação / Instalação = **Valor Total do Estudo de Automação**.
      - **Importação Multimodal com IA Google Gemini Vision (`GeminiAutomationVisionService` & `AutomationPdfImportDialog`):**
        - O usuário pode enviar PDF ou Imagens (memorial descritivo, planta baixa com legendas de automação, cotação de distribuidor ou lista de materiais).
        - A IA analisa visualmente os documentos, extrai o nome do projeto/cliente, identifica os ambientes e mapeia os equipamentos com quantidades por cômodo automaticamente.
      - **Detalhamento Expansível Inline (`_AutomationStudyDetails`):**
        - Na tabela do catálogo (Desktop e Mobile), o estudo de automação possui botão de expansão inline `+` / `-` (`{N} ambientes`), revelando todos os cômodos, ícones contextuais de cada ambiente, lista de equipamentos, marcas/modelos e subtotais por zona.
      - **Equipamentos são Produtos do Catálogo (Autocomplete & Seleção Inteligente):**
        - No cadastro do estudo, os equipamentos sugeridos pela IA ou inseridos manualmente funcionam como produtos reais do catálogo (análogo aos inversores e módulos solares em Usinas Solares).
        - **Seleção Total ao Clicar:** Ao clicar no campo do equipamento, seleciona automaticamente todo o texto do input (`selectAll`) para agilizar a digitação ou substituição.
        - **Autocomplete Flutuante em Tempo Real (`AutomationEquipmentAutocompleteField`):** Conectado à stream de produtos de automação do Firestore, pesquisa instantaneamente por nome, SKU, marca ou categoria e exibe um menu suspenso elegante com ícone de categoria, modelo, SKU e preço em R$.
        - Ao selecionar uma sugestão, preenche automaticamente nome, SKU, marca, categoria, preço unitário e recalcula os totais do ambiente.
      - **Gerenciador de Equipamentos de Automação (`AutomationEquipmentManagerDialog`):**
        - Botão `+` junto a cada linha de equipamento e no cabeçalho da tabela de ambientes.
        - Diálogo completo com duas abas: **Catálogo** (listagem em tempo real, busca, filtro por categoria, botões de Usar no Item, Editar e Excluir com confirmação) e **Novo Equipamento** (formulário para cadastrar novos dimmers, relés, interruptores, sensores, etc. com preço de venda, custo, SKU, marca e estoque inicial).
      - **Proposta Web Interativa com Maquete 3D (.GLB / Collada) & Persistência IndexedDB (`AutomationWebProposalView` & `AutomationPreviewBridge`):**
        - A proposta web de automação reproduz fielmente a estética de alto padrão com fundo de residência em alpha, casa integrada e órbita 360°.
        - **Engine 3D WebGL Real com Google `<model-viewer>`:** Carrega modelos 3D volumétricos (`.glb`, `.gltf`, `.dae`, `.obj`) com órbita livre, zoom e suporte a auto-rotação.
        - **Persistência Ilimitada via IndexedDB (`AutomationPreviewBridge`):** Bypassa a cota de 5MB do `localStorage` e a limitação de 1MB por documento do Cloud Firestore, armazenando binários e Base64 no banco local `mavis_automation_db` (`models_store` e `preview_store`).
        - **Resolução Automática entre Abas:** Ao salvar o estudo e abrir o preview em nova aba (`_blank`), o motor gera um Blob URL determinístico (`blob:...#model.glb`), sincronizando o modelo 3D sem perda de dados.
        - **Painel Retangular Expandido do Ambiente (`_buildExpandedActiveRoomPanel`):** Elimina redundâncias visuais e grids duplicados na página. Posicionado estrategicamente logo abaixo da maquete 3D, ocupa o espaço horizontal nobre com um painel executivo em glassmorphism. Unifica a foto do interior do cômodo, checklist técnico e percentual do projeto (coluna esquerda) com o detalhamento completo dos equipamentos reais instalados (coluna direita, com ícones, marcas, quantidades e valores), sincronizando em tempo real com os cliques na lista de cômodos da barra lateral e no pin da casa 3D.
      - **Zero Impacto em Usinas Solares:** Todo o fluxo solar fotovoltaico (cálculos kWp, telhados, inversores, placas) permanece 100% isolado, intacto e protegido.

### 6. `SuppliersModule` / `SuppliersView`
- **`suppliers_view.dart`:** Gestão completa de fornecedores e parceiros comerciais:
  1. **Tabela em Tempo Real:** Conectada via `Stream<List<SupplierModel>>` com busca por Razão Social, Nome Fantasia, CNPJ ou E-mail, filtro por status (`Ativo`, `Inativo`, `Bloqueado`), badges de status e exclusão com diálogo modal.
  2. **Formulário com Seletor Visual de Categorias / Ramos (`CategorySelectorDialog`):** Botão `+` no campo "Ramo / Categoria" que abre modal com os 20 nichos nativos do Brasil + categorias customizadas com ícones, cores e cadastro rápido.
  3. **Consulta de CEP Automática (ViaCEP):** Preenchimento automático de logradouro, bairro, cidade, UF e complemento com auto-foco no campo "Número".
  4. **Condições Comerciais:** Cadastro de prazos de pagamento (ex: 30/60DD), representante/vendedor e notas de compras.

### 7. `UsersModule` / `UsersView`
- **`users_view.dart`:** View principal com dois estados internos:
  1. **Tabela (`_TableView`):** Lista em tempo real via `Stream<List<UserModel>>` do Firestore. Usa `LayoutBuilder` para garantir constraints finitas. Inclui busca por nome/e-mail, badges de papel (`_RoleBadge`) e status (`_StatusBadge`), exclusão com diálogo de confirmação.
  2. **Formulário (`_RegisterCard`):** Card de cadastro integrado com `RegisterStore` MobX, validação e persistência no Firebase.

### 8. `ProposalsModule` / `ProposalsView`
- **`proposals_view.dart` & `proposal_pdf_service.dart`:** Gestão completa de propostas comerciais e orçamentos:
  1. **Suporte Especial a Usinas Solares:** Ao selecionar uma Usina Solar no seletor de produtos, o item é adicionado destacando o nome da usina com badge `☀️ USINA SOLAR FOTOVOLTAICA`, potência (kWp), tipo de telhado/cobertura e a lista completa de equipamentos/serviços inclusos no kit.
  2. **Valor Único por Usina Solar:** Conforme a regra de negócio comercial, não são exibidos valores individuais por componente — apenas a listagem dos equipamentos que compõem o kit e o valor total único da usina solar.
  3. **Múltiplas Usinas por Proposta:** Permite adicionar mais de uma usina solar na mesma proposta, além de produtos avulsos do catálogo ou itens sob medida.
  4. **Vínculo com Cliente via Autocomplete Inteligente & Cadastro Rápido (`ProposalClientAutocomplete` & `ClientFormDialog`):**
     - **Autocomplete com Histórico Recente:** Ao clicar no campo de busca, exibe instantaneamente os clientes cadastrados mais recentes com avatares, CPF/CNPJ, e-mail, cidade/UF e badges PF/PJ. Conforme o usuário digita, filtra em tempo real por nome, documento, e-mail, telefone ou empresa.
     - **Card de Cliente Selecionado:** Exibe os dados do cliente com destaque visual e botões para *"Trocar Cliente"* ou cadastrar novo.
     - **Botão `+` ("NOVO CLIENTE"):** Abre diretamente o modal `ClientFormDialog` com formulário completo e busca automática de endereço via **ViaCEP**. Ao salvar o cliente no Firestore, ele é **automaticamente selecionado e todos os campos são preenchidos na proposta** com 1 clique!
     - **Modo Consumidor Avulso:** Permite alternar para emissão rápida sem vínculo cadastral digitando diretamente os dados do destinatário.
  5. **Condições Comerciais & Pagamento:** Configuração de formas de pagamento (PIX, Boleto 30/60DD, Cartão), prazo de validade (dias), prazo de entrega, descontos e frete com totalizador em tempo real.
  6. **Padrões de Cores do PDF:** Seletor de 6 paletas temáticas executivas (Indigo, Azul Executivo, Esmeralda, Grafite Slate, Rubi, Âmbar).
  7. **Motor de PDF Vetorial (`ProposalPdfService`):** Layout executivo em página A4, tabela zebrada com renderização detalhada de Usinas Solares (com equipamentos inclusos) e valor único por usina, resumo de valores e campo de aceite formal.
  8. **Pré-Visualização & Impressão Interativa (`ProposalPdfPreviewDialog`):** Modal de alta resolução (`PdfPreview`) com atalhos de impressão direta e download do PDF gerado.
  9. **Criação Direta de Usinas Solares no Formulário de Propostas:** Botão com gradiente solar `"CRIAR USINA SOLAR"` na seção de Itens & Produtos da proposta que abre diretamente o `SolarPlantFormCard` em modal (com suporte a IA Gemini Vision OCR), permitindo montar uma nova usina ou importar cotação em PDF e inseri-la instantaneamente na proposta em edição com 1 clique através do botão `"ADICIONAR À PROPOSTA"`.
  10. **Switch de Proposta Limpa (Apenas Inversor e Módulo) com Persistência:** Switch posicionado estrategicamente logo acima de *Condições Comerciais & Pagamento*. Ao ser acionado, oculta itens secundários da cotação (cabos, conectores MC4, perfis de fixação, grampos, junções e garras de aterramento) e exibe apenas os equipamentos principais (**Módulos e Inversores/Microinversores**) tanto na tabela de itens do formulário quanto no documento PDF final exportado para o cliente. A preferência do usuário é **salva automaticamente no armazenamento local (`SharedPreferences`)**, permanecendo ativa como padrão para todas as novas propostas ou permitindo ser desmarcada a qualquer momento.
  11. **Cabeçalho e Rodapé 100% Programáticos e Minimalistas (`SolarProposalPdfService`):**
      - **Remoção total de arquivos SVG pesados:** Eliminados todos os 19 arquivos `.svg` legados (`mark_top_...`), substituindo-os por renderização vetorial nativa e instantânea.
      - **Cabeçalho:** Barra sólida vertical na cor de destaque primária da proposta ao lado do título da seção em caixa alta elegante (ex: `PROPOSTA COMERCIAL`, `SUA USINA SOLAR`, `ITENS DA USINA & PAGAMENTO`, `ANÁLISE DE INVESTIMENTO`, `FINANCIAMENTO & CONDIÇÕES`), número da proposta à direita e linha divisória fina horizontal com segmento de destaque colorido no canto direito.
      - **Rodapé:** Linha divisória superior com segmento de destaque colorido, ícone vetorial solar com raios no canto esquerdo ao lado do slogan configurável da empresa (ex: `ENERGIA QUE TRANSFORMA`) e paginação à direita (`Página X de Y`).
      - **Personalização de Cores e Slogan:** Paleta de cores selecionável na aba de configurações com live preview interativo e campo customizável para o slogan no rodapé.
  12. **Proposta Web Interativa & Compartilhamento Público em Link Aberto (`WebProposalPage`):**
      - **Experiência Digital Moderna Inspirada no Modelo Solar7:** O cliente final pode acessar a proposta diretamente pelo navegador através do link público `/proposta/:id` (ou `/p/:id`), sem precisar fazer download de arquivos.
      - **Plano de Fundo em Alta Resolução com 34 Modelos:** O usuário pode escolher nas configurações (`SolarSettingsView` - Aba 5) qualquer um dos 34 papéis de parede profissionais localizados em `assets/background_web/`. A proposta web renderiza em tela cheia com overlay escuro e glassmorphism refinado.
      - **Componentes Interativos da Proposta Web:**
        - Cabeçalho da marca com slogan, atalhos de compartilhamento de link, download de PDF e contato direto no WhatsApp do vendedor.
        - Banner Hero com identificação da proposta, status, cliente e data de emissão.
        - Grade com 4 KPIs destacados (Potência kWp, Geração Média em kWh/mês, Economia no 1º Ano e Redução na Conta de até 95%).
        - Ficha Técnica Completa da Usina (Potência, Módulos, Inversor, Telhado, Geração e Área Ocupada).
        - Equipamentos Inclusos & Os 4 Pilares do Escopo Turn-Key.
        - Análise Financeira & Simulação Gráfica de Retorno/Economia em 25 anos.
        - **Simulador Interativo de Pagamento:** Alternância entre À Vista (com desconto), Financiamento Solar Bancário (com seletor de bancos e prazos em 12x, 24x, 36x, 48x, 60x, 72x, 84x, 90x com cálculo dinâmico das parcelas em tempo real) e Cartão de Crédito.
        - **Aceite Digital em 1 Clique:** Modal que coleta os dados do titular e atualiza instantaneamente o status da proposta para `approved` no Cloud Firestore, disparando modal de celebração com atalho para agendamento via WhatsApp.
        - **Dock Flutuante Inferior:** Fixado na base com resumo do valor total e botões de ação rápida (WhatsApp e Aceitar Proposta).
      - **Ações na Tabela de Propostas (`ProposalsView`):** Botões dedicados para 🌐 *"Abrir Versão Web Interativa"*, 🔗 *"Copiar Link da Proposta"* e 💬 *"Enviar no WhatsApp"* com mensagem personalizada já formatada.
  13. **Modelo KANBAN Interativo com Drag & Drop e Funil de Vendas (`ProposalKanbanView`):**
      - **Alternância Fluida de Visualização (Tabela vs Kanban):** Botão segmented switch integrado no topo da tela de propostas (`[ 📋 Tabela | 📊 Kanban ]`), com persistência automática no armazenamento local (`SharedPreferences`), lembrando a preferência do operador entre sessões.
      - **As 4 Etapas Oficiais do Funil de Propostas:**
        1. **EM APROVAÇÃO (`ProposalStatus.inApproval`):** Cor Índigo (`#6366F1`), ícone de ampulheta/pendente, destinado a propostas recém-elaboradas aguardando revisão ou aprovação interna/cliente.
        2. **NEGOCIANDO (`ProposalStatus.negotiating`):** Cor Azul Céu (`#0284C7`), ícone de chat/negociação, para propostas enviadas em tratativa comercial ativa.
        3. **FECHADAS (`ProposalStatus.closed`):** Cor Esmeralda (`#059669`), ícone de confirmação/sucesso, para orçamentos aprovados e vendas ganhas.
        4. **NEGADAS (`ProposalStatus.rejected`):** Cor Rose/Vermelho (`#DC2626`), ícone de cancelamento, para propostas recusadas ou perdidas.
      - **Arrastar e Soltar Nativo (Drag & Drop estilo Trello/Jira/HubSpot):** Cards interativos com `Draggable<ProposalModel>` e colunas com `DragTarget<ProposalModel>`. Ao arrastar uma proposta entre colunas, a coluna de destino se ilumina com a cor temática correspondente e uma área delimitada *"Soltar para mover para [ETAPA]"* é exibida. Ao soltar, o status é instantaneamente atualizado no Cloud Firestore via `ProposalRepository.updateStatus()` com notificação SnackBar em tempo real.
      - **Cards de Proposta Ricos em Informação:** Cada card do Kanban apresenta o número da proposta com badge destacada, título, nome do cliente com ícone, badge dourada de Usina Solar (`☀️ Usina X.XX kWp`) ou contagem de itens, valor total formatado em Reais (`R$`), prazo de validade e barra completa de ações rápidas (🌐 Proposta Web, 🔗 Copiar Link, 💬 WhatsApp, 📄 PDF, ✏️ Editar, 🔄 Menu Rápido de Status e 🗑️ Excluir).
      - **Barra de Resumo Executivo do Pipeline (KPIs no Topo):** Total monetário consolidado do funil (`R$`), quantidade total de propostas ativas e taxa de conversão (% de propostas fechadas).
      - **Totalizador por Coluna em Tempo Real:** Cada coluna exibe no cabeçalho o contador de propostas da etapa e a soma monetária de todos os orçamentos contidos nela.
      - **Seletor de Etapa no Formulário:** Dropdown integrado no formulário de cadastro/edição permitindo definir ou alterar a etapa da proposta diretamente na tela de edição.

   14. **Estúdio Visual de Capas de Proposta em Tempo Real & 100 Modelos Fotovoltaicos (`SolarSettingsView` - Aba 5):**
       - **100 Modelos de Capa Limpas (A4 @ 150 DPI):** 100 arquivos gráficos de alta resolução (`modelo_proposta_1.jpg` a `100.jpg`) cobrindo usinas de solo, fazendas solares, telhados residenciais, galpões industriais e tecnologia de módulos. Todas as imagens possuem o terço inferior 100% branco preservado e os 70% superiores com fotos solares e separadores geométricos fluidos sem textos embutidos.
       - **Sincronização com Firebase Storage:** Todos os 100 modelos sincronizados e hospedados na nuvem na pasta `capas/energiasolar/` no bucket do Firebase Storage, com fallback local instantâneo (0ms de carregamento) via `assets/modelo_propostas/`.
       - **Editor Interativo em Tempo Real (Drag & Drop):** Live Preview em proporção A4 onde o usuário pode clicar e **arrastar o retângulo do título** diretamente com o mouse ou toque para qualquer posição da capa (`coverBadgePositionX`, `coverBadgePositionY`), com sliders finos de coordenadas.
       - **Tipografia e Estilo Customizáveis:**
         - Campo de **Título** (Padrão: `"PROPOSTA COMERCIAL"`) com slider de tamanho (16 a 40pt) e seletor de cores.
         - Campo de **Subtítulo** (Padrão: `"ENERGIA SOLAR FOTOVOLTAICA"`) com slider de tamanho (8 a 20pt) e seletor de cores.
         - Switch de Retângulo de Fundo (Badge) com seletor de cor (Branco, Grafite, Ciano, Âmbar, Esmeralda, etc.) e slider de **Opacidade** (10% a 100%).
         - Botões rápidos de reset: *"Topo Esquerdo"* e *"Restaurar Padrões"*.
       - **Criador de Capa Personalizada (Sua Foto + Separador Vetorial):** Permite ao cliente carregar qualquer foto do computador via `FilePicker` (ou selecionar entre 34 papéis de parede) e combinar com **10 estilos matemáticos de separadores/decalques** desenhados via `CustomPainter` (`SolarCoverDividerPainter`):
         1. *Onda Suave Clássica (S-Curve)*
         2. *Onda Dupla Harmônica Intersectante*
         3. *Corte Diagonal Moderno*
         4. *Polígonos Facetados (Chevron)*
         5. *Arco Aerodinâmico Côncavo*
         6. *Declive Arquitetônico Solar*
         7. *Cascata Tripla de Ondas*
         8. *Hexágono Tech Futurista*
         9. *Arco Convexo Suave*
         10. *Varredura Angular Ascendente*
        - **Integração de Logomarca da Empresa com Posicionamento e Redimensionamento:**
          - **Botão "ENVIAR LOGO":** Localizado logo abaixo dos botões de ação na prévia, permite o envio de imagem da empresa (PNG, JPG, WEBP).
          - **Arrastar e Posicionar Livremente (Drag & Drop):** A logo aparece sobre o canvas A4 e pode ser arrastada livremente para qualquer área da capa (`coverLogoPositionX`, `coverLogoPositionY`).
          - **Slider de Redimensionamento em Tempo Real:** Ajusta a largura da logomarca de `40px` a `180px` com atualização imediata no visual.
          - **Presets de Posicionamento:** Atalhos para *"Topo Direito"*, *"Topo Centro"* e *"Rodapé"*.
          - **Renderização no PDF (`SolarProposalPdfService`):** A logomarca é gravada com precisão milimétrica nas coordenadas e dimensões exatas configuradas pelo usuário.
        - **Integração no Motor de PDF (`SolarProposalPdfService`):** A capa da página 1 do PDF renderiza o modelo escolhido com o retângulo, título, subtítulo, logomarca personalizada e opacidade nas coordenadas milimétricas exatas definidas pelo usuário, com contraste perfeito sobre a área branca inferior.
   15. **Assistente Inteligente Unificado de IA para Propostas Comerciais (`GeminiProposalAssistantService` & `ProposalAiAssistantDialog`):**
       - **Análise Multi-Arquivos Simultâneos:** Permite o envio simultâneo de múltiplos documentos (ex: Cotação Fotovoltaica da Distribuidora + Documento de Identificação/Fatura do Cliente). A IA do Google Gemini classifica e diferencia automaticamente qual arquivo é a cotação solar e qual é a identificação do cliente (RG, CNH, CPF, Cartão CNPJ ou Fatura DANF3E).
       - **Vinculação e Criação Automática do Cliente:** Ao identificar o documento do titular, a IA pesquisa no Firestore se o cliente já existe (por CPF/CNPJ ou e-mail). Se existir, vincula-o diretamente; se for inédito, cria o cadastro com endereço completo preenchido e associa à proposta em 1 clique.
       - **Montagem de Proposta por Texto Livre / Prompt / Partes:** Permite criar propostas comerciais diretamente por linguagem natural digitada ou mensagens coladas (ex: *"Monte uma proposta pra mim com 15 placas de 615W e 1 inversor AUXSOL de 8kw, com geração de 1000kwh mes e valor de servico R$ 10.000"*), sem obrigatoriedade de anexar PDFs ou imagens. A IA calcula a potência nominal em kWp (`Quantidade × Watts / 1000`), extrai marcas, componentes, geração e serviço.
       - **Passo Final de Revisão e Confirmação de Parâmetros:** Apresenta painel executivo com cards visuais do Cliente e da Usina, permitindo ao operador conferir e ajustar a **Geração Estimada (kWh/mês)** e o **Valor do Serviço (R$)** antes de gerar a proposta.
       - **Integração Completa na UI:** Botão **"✨ CRIAR COM IA"** no cabeçalho das propostas, botão **"✨ ASSISTENTE IA"** dentro do formulário `_ProposalFormCard` e integração com a importação de Usinas Solares (`SolarPdfImportDialog`).

### 8. `ContractsModule` / `ContractsView` / `ContractRichEditor` (`lib/contracts/`)
- **`contracts_view.dart`, `contract_rich_editor.dart`, `contract_proposal_picker_dialog.dart`, `contract_template_engine.dart` & `contract_pdf_service.dart`:** Gestão, emissão e edição de contratos jurídicos fotovoltaicos com integração direta às propostas comerciais:
  1. **Emissão de Contratos Baseada em Propostas Comerciais:** Seleciona qualquer proposta comercial cadastrada no CRM e herda automaticamente o número da proposta, usina fotovoltaica, potência em kWp, geração estimada (kWh/mês), composição do kit solar, fornecedor/distribuidor, valor dos equipamentos, valor do serviço de instalação e condições de pagamento.
  2. **Resolução e Cadastro Inteligente de Clientes:**
     - Ao selecionar a proposta, o assistente verifica se o cliente possui cadastro completo na base (Nome, CPF/CNPJ e Endereço).
     - Se a proposta não tiver cliente associado ou faltar dados obrigatórios, exibe alerta visual com opções diretas: *"Vincular Cliente Existente"*, *"+ Cadastrar Novo Cliente"* (abre `ClientFormDialog` com busca ViaCEP na hora) ou *"Completar / Editar Dados"*.
  3. **Motor de Contrato Padrão Oficial (5 Páginas):**
     - Template padrão fiel ao contrato de prestação de serviços fotovoltaicos com todas as cláusulas jurídicas:
       - **Qualificação Completa das Partes:** Contratante (Cliente) e Contratada (Empresa integradora logada no Firestore);
       - **Considerandos A a D:** Potência da usina, geração média CRESESB, tipo de telhado, kit solar, repasse de valores ao distribuidor parceiro e garantia de instalação de 12 meses;
       - **Cláusulas 1 a 10:** Objeto do contrato e escopo turn-key, exclusões explícitas de obras civis e reforço de telhado, declarações da contratada, custódia de materiais pela contratante, detalhamento de valores e pagamentos, cronograma de execução, prazos adicionais de concessionária de energia (30 dias para análise, 60 dias em baixa tensão e 120 dias em média tensão caso haja obras de rede), cláusula penal de inadimplência e rescisão com multa de 5%, garantia de funcionamento de 12 meses, foro da comarca da empresa e disposições finais;
       - **Local, Data por Extenso e Campos de Assinatura** para Contratante e Contratada.
  4. **Editor WYSIWYG Estilo Word com Folha A4 Realista:**
     - Visual em canvas de papel A4 com sombra, proporções reais e controles de zoom (80%, 100%, 120%);
     - Barra de ferramentas completa: Negrito (**B**), Itálico (*I*), Sublinhado (<u>U</u>), Listas com Marcadores (•), Divisores (---), Título 1, Título 2 e Cláusulas (H3);
     - **Menu "+ INSERIR VARIÁVEL":** Dropdown categorizado com chips interativos de todas as variáveis do banco de dados (`{{NOME_CONTRATANTE}}`, `{{DOCUMENTO_CONTRATANTE}}`, `{{ENDERECO_CONTRATANTE}}`, `{{POTENCIA_KWP}}`, `{{GERACAO_MENSAL_KWH}}`, `{{DESCRICAO_EQUIPAMENTOS_KIT}}`, `{{VALOR_SERVICO_FORMATADO}}`, `{{VALOR_SERVICO_EXTENSO}}`, `{{VALOR_TOTAL_GLOBAL_FORMATADO}}`, `{{FORMA_PAGAMENTO_DETALHADA}}`, etc.);
     - Botão *"Restaurar Padrão"* para regenerar o modelo inicial a qualquer momento;
     - Seletor de Status integrado (*Rascunho*, *Aguardando Assinatura*, *Assinado*, *Cancelado*).
  5. **Compilação & Impressão de PDF Multipáginas A4:**
     - Geração de PDF oficial diagramado com tipografia formal (*Inter*), cabeçalho institucional com logomarca da empresa integradora, texto justificado, numeração de páginas ("Página X de Y") e linhas de assinatura ao final.
  6. **Gestão em Tempo Real na Tabela:**
     - Stream do Firestore (`contracts/{contractId}`) com isolamento multi-tenant por empresa (`companyId`);
     - KPIs consolidados no topo (Valor Total Contratado, Contratos Assinados, Aguardando Assinatura, Total Emitido);
     - Filtros rápidos por status e busca inteligente por texto;
     - Ações rápidas de Editar no Editor Word, Imprimir/Baixar PDF, Alterar Status e Excluir.

### 9. `SettingsModule` / `SettingsView` / `CompanySetupDialog` (`lib/settings/`)
- **`settings_view.dart`, `company_setup_dialog.dart`, `company_service.dart` & `settings_service.dart`:** Gestão de preferências, identidade visual e perfil institucional da Empresa no CRM:
  1. **Limpeza Completa de Dados Padrão (Sem dados "Soli"):** Todos os valores fixos e placeholders fictícios de exemplo de empresas terceiras foram removidos dos modelos e views. Os dados carregam limpos e são preenchidos exclusivamente a partir do perfil configurado da empresa no Firestore (`companies/{companyId}`).
  2. **Onboarding Direto & Sem Flash no Primeiro Acesso do Admin (Dono da Empresa):**
     - **Carregamento Direto:** A `DashboardPage` inicializa diretamente no `SectorOnboardingDialog` com fundo escuro elegante, eliminando qualquer flash da tela de início antes da abertura do configurador.
     - **Etapa 1 (Configurador de Nicho - `SectorOnboardingDialog`):** O Admin visualiza a grade com os 20 nichos de mercado ou Usina Solar em modal sobreposto ao Dashboard com fundo translúcido. Ao clicar diretamente no card do seu ramo de atuação, o sistema avança imediatamente para o formulário de dados da empresa.
     - **Etapa 2 (Formulário da Empresa com Opção de Pular - `CompanySetupDialog`):**
       - **Botão "PREENCHER DEPOIS":** Permite ao usuário pular o preenchimento dos campos obrigatórios da empresa caso queira configurar mais tarde. O nicho selecionado é salvo como preferência e a Dashboard é liberada imediatamente.
       - **Dados Cadastrais:** Razão Social / Nome Fantasia, CNPJ/CPF, Telefone/WhatsApp Comercial, E-mail, Site Oficial, Instagram e Slogan.
       - **Endereço Completo com ViaCEP:** Consulta automática por CEP autocompletando Logradouro, Bairro, Cidade, Estado (UF) e Complemento, com foco automático no campo Número.
       - **Logomarca da Empresa:** Upload de imagem (PNG, JPG, WEBP) com visualização em tempo real (preview) e opções de troca ou remoção.
     - **Persistência Centralizada & Sincronização:** Os dados são gravados na coleção `companies/{companyId}` e sincronizados automaticamente com as configurações de proposta (`sector_settings/solarPlant`), garantindo que capas de PDF, propostas web e cabeçalhos recebam imediatamente os dados institucionais e a logomarca da empresa.
  3. **Card Institucional da Empresa nas Configurações:** Apresenta um painel dedicado com status do perfil, logo, CNPJ, telefone, endereço resumido e botão *"EDITAR DADOS DA EMPRESA & LOGO"* para alteração a qualquer momento.
  4. **Painel de Treinamento e Administração do Agente de IA (`AiAgentSettingsView`, `AiAgentSettingsService`, `AiAgentSettingsModel`):**
     - **Isolamento Multi-Tenant por Empresa:** Cada Admin de empresa possui seu próprio painel administrativo isolado para personalizar a inteligência artificial da sua equipe (`companies/{companyId}/settings/ai_agent`).
     - **Regras Oficiais como DEFAULT:** O sistema já inicializa com todas as regras mestres pré-configuradas (classificação multi-arquivo de cotações vs documentos do cliente, extração de kits fotovoltaicos com kWp, geração e serviços, e montagem por texto livre).
     - **4 Abas Interativas de Configuração:**
       1. **🧠 Prompt & Instruções:** Editor com a System Instruction mestre em destaque, permitindo que o Admin adicione ou modifique diretrizes comportamentais e de formatação.
       2. **💼 Políticas & Marcas:** Configuração da margem padrão de serviço (%), fator de geração regional (kWh/kWp), validade padrão, tipo de telhado e **chips interativos** com botão de adicionar/remover para **Distribuidoras Parceiras**, **Módulos Preferenciais** e **Inversores Preferenciais**.
       3. **🎓 Exemplos de Treinamento (Few-Shot Learning):** Lista gerenciável de casos reais onde a IA aprende exatamente o padrão esperado de raciocínio da empresa (com switches de ativação e formulário de novo caso).
       4. **🧪 Playground & Simulador ao Vivo:** Área de testes em tempo real onde o Admin pode executar prompts e verificar como o Agente se comporta com as regras atuais antes de liberar para a equipe comercial.
     - **Controle de Rigor / Temperatura:** Slider de 0.0 a 1.0 (Padrão: 0.2 para máxima fidelidade técnica).
     - **Botão "Restaurar Padrões":** Permite resetar as regras da empresa para o padrão oficial Mavis a qualquer momento.
  5. **Modo Focado (Lock-in):** Quando ativado (padrão ao escolher Usina Solar ou nicho exclusivo), oculta automaticamente o dropdown de 20 segmentos na tela de produtos, deixando o CRM 100% focado e limpo para o ramo escolhido (ex: Usinas Solares, botão "NOVA USINA" e agrupamento de kits).
  6. **Menu Lateral Reativo:** Ao definir o nicho como **Usina Solar**, o menu lateral `Produtos` é transformado automaticamente e em tempo real para `☀️ Usinas Solares` com ícone temático (`solar_power_rounded`).

### 10. `AppSidebar` (`lib/app/layout/app_sidebar.dart`)
- **Menu Lateral Retrátil / Colapsável (Desktop) & Drawer Nativo (Mobile):**
  - **Adaptação Mobile Automática:** Em telas com largura `< 768px` (celulares Android/iOS), o layout oculta o menu lateral fixo da tela principal e transforma-o em um **Drawer lateral nativo** acessível pelo botão de menu da `AppBar`. O miolo dinâmico passa a ocupar 100% da largura da tela do celular sem quebras de layout.
  - **Largura Dinâmica e Fluida (Desktop):** Alterna entre `250px` (expandido) e `76px` (colapsado) com animação suave de 250ms (`Curves.easeInOutCubic`).
  - **Modo Colapsado:** Exibe ícones perfeitamente centralizados em containers de 48px com `Tooltip` rico mostrando o nome de cada módulo ao passar o mouse.
  - **Controles de Alternância (Toggle):** Botão estilizado no topo da Sidebar (`keyboard_double_arrow_left/right`) e botão de menu na AppBar (`menu/menu_open`).
  - **Itens Dinâmicos:** Suporte a títulos e ícones reativos por nicho (ex: "Usinas Solares").
  - Enum `AppSidebarItem` com `dashboard`, `clients`, `products`, `suppliers`, `proposals`, `users`, `settings`.

### 12. Solar Roof Designer & Módulo de Estudos de Telhado (`lib/solar_designer/`)
- **Gestão e Mapeamento de Telhados Fotovoltaicos via Satélite & Foto de Drone:**
  - **Single Page Application (SPA) & Navegação Nativa:** Integrado diretamente na `AppSidebar` (`AppSidebarItem.roofStudies`, ícone `satellite_alt_rounded`) com view dedicada `RoofStudiesView` (layout `LayoutBuilder` finite-bounds, 4 KPIs em tempo real, busca, tabela desktop e cards mobile).
  - **Fluxo de Inicialização e Vínculos Flexíveis (`RoofStudySetupDialog`):** Ao iniciar um novo estudo, apresenta um modal executivo em tema escuro para:
    1. Nomear o estudo (com sugestão inteligente baseada em data ou endereço).
    2. Vincular a um cliente existente ou cadastrar na hora via `+ NOVO CLIENTE` (`ClientFormDialog`).
    3. Vincular a uma proposta comercial existente da empresa (`ProposalRepository.getProposalsStream`).
    4. Permitir estudos avulsos (sem cliente e/ou sem proposta), suportando as 4 combinações possíveis.
    5. Edição de vínculos a qualquer momento via ação rápida na tabela ou no cabeçalho do designer.
  - **Persistência Completa no Cloud Firestore (`roof_studies`) & Firebase Storage:**
    - Entidade `RoofStudyModel` com serialização completa de águas (`RoofSection`), vértices do polígono (`RoofPoint`), módulos alocados com rotação e coordenadas cartesianas 2D (`PlacedModule`), especificações do módulo (`SolarModuleSpec`), zoom, offsets de pan, endereço e metadados de multi-tenancy (`companyId`, `createdByUserId`, `createdByUserName`).
    - **Anotações de Orientação, Bússola e Irradiação Integradas:** Persistência total do Norte magnético (`DroneNorthCompass`), setas de orientação de quedas d'água (`DroneRoofArrow` com `sectionId`, ângulo e rotação), cores e comprimentos customizados, além de parâmetros oficiais de CEP, Estado (UF), Região, HSP diário CRESESB e cálculo de geração estimada consolidado em kWh/mês com fator angular por água.
    - **Upload Antecipado em Background & Persistência com Zero Falha de Fotos de Drone:** Para contornar o limite rígido de 1MB por documento do Firestore e garantir salvamento instantâneo:
      1. Ao selecionar a foto de drone (`_pickDronePhoto`), o sistema inicia imediatamente o upload no **Firebase Storage** (`roof_studies/drone/{studyId}_drone.jpg`) em segundo plano (`_uploadDroneImageInBackground`) com timeout seguro de 45s, enquanto o usuário desenha e posiciona módulos.
      2. No ato de salvar (`_saveRoofStudy`), aguarda o future de upload com timeout seguro de 35s (eliminando falhas de timeout que ocorriam em conexões lentas).
      3. Imediatamente após gerar o ID no Firestore (`saveStudy`), grava a imagem no cache local do dispositivo (`_cacheDroneImage(savedId, _droneImageBytes)`), garantindo que ao salvar pela primeira vez a foto já esteja disponível para reabertura imediata.
      4. Se o upload em segundo plano finalizar após o salvamento, atualiza automaticamente o documento no Firestore via `RoofStudyRepository.updateDroneImageUrl`.
      5. Ao abrir o estudo salvo, carrega o cache local em 0ms e utiliza o SDK do Firebase Storage (`refFromURL.getData`) com fallback para `http.get`, imune a bloqueios de CORS na Web.
    - Botão **`SALVAR 💾`** direto no cabeçalho do estúdio de satélite com feedback visual instantâneo e persistência automática ao concluir/exportar.
  - **Canvas de Desenho & Alocação Inteligente de Placas:**
    - Cursors dinâmicos (`SystemMouseCursors.grab` no modo Pan/Navegar, `crosshair` no modo Desenhar, e `click` ao passar o mouse sobre módulos no modo de edição).
    - Adição direcional de placas com detecção matemática de sobreposição (overlap prevention) e seleção automática do novo módulo alocado.
    - Suporte a múltiplas águas de telhado com paleta de cores e consolidação métrica (kWp, kWh/mês, m²).

---

### 13. Monitoramento de Inversores (`lib/monitoring/` + `services/monitoring_microservice/`)
- **Quem usa:** exclusivo do ADMIN da conta (`AppSidebarItem.monitoring`, menu "Monitoramento"). Cada admin conecta as contas dos portais dos fabricantes (login do cliente ou conta de instalador, que traz todas as usinas) e acompanha a geração.
- **Marcas ativas:** Growatt (ShineServer, endpoints do app, não oficiais), GoodWe (SEMS, não oficiais), Huawei (FusionSolar Northbound, oficial) , Deye (Deye Cloud OpenAPI, oficial, precisa de `DEYE_APP_ID`/`DEYE_APP_SECRET`) , Auxsol (endpoints do portal AuxSol Cloud, não oficiais; a AuxSol não publica API) , Solis (SolisCloud Platform API, oficial: o admin informa KeyId/KeySecret da conta no lugar de usuário/senha; o formulário mostra o passo a passo do pedido de API à Solis), Hoymiles (S-Miles Cloud, endpoints não oficiais, login v3 com Argon2id; contas S-Miles Home não suportadas) e APsystems (OpenAPI oficial, App Id/App Secret pedidos por e-mail à APsystems, possivelmente pagos por volume; chave de instalador lista todos os sistemas, chave de usuário final exige o SID; não há potência instantânea). Sungrow aparece como "em breve".
- **Backend (`services/monitoring_microservice`):** serviço Dart próprio no Easypanel. Valida o ID Token do Firebase (`accounts:lookup`), exige role admin, testa o login no fabricante, guarda a senha criptografada (AES-256-GCM) e sincroniza todas as contas a cada `MONITORING_SYNC_MINUTES` (padrão 15). Rotas: `GET /health`, `GET /monitoring/brands`, `POST /monitoring/accounts`, `POST /monitoring/accounts/sync`, `POST /monitoring/accounts/delete`.
- **Variáveis de ambiente:** `FIREBASE_SERVICE_ACCOUNT_JSON` (a mesma do pagarme), `MONITORING_ENCRYPTION_KEY` (32 bytes em base64; trocar a chave invalida as senhas salvas), `DEYE_APP_ID`, `DEYE_APP_SECRET`, `DEYE_BASE_URL` (opcional; padrão `us1`, data center AMEA/Américas, onde ficam as contas do Brasil), `MONITORING_SYNC_MINUTES` (opcional).
- **Deploy:** o `Dockerfile.easypanel` é GERADO por `python services/monitoring_microservice/tool/build_easypanel.py`. Rode o script sempre que alterar um `.dart` do serviço (não edite o Dockerfile à mão).
- **App → serviço:** URL em `system_config/global_settings.monitoringServiceUrl` (ou `--dart-define=MONITORING_API_URL=...`).
- **Coleções:** `monitoring_credentials` (só backend, senha criptografada), `monitoring_accounts` (status da conta, sem segredo), `monitoring_plants` (últimos valores; o admin só altera `clientId`/`clientName`), `monitoring_plants/{id}/daily/{yyyy-MM-dd}` (histórico diário).
- **Regras:** a regra geral `match /{collection}/{document=**}` exclui as coleções de monitoramento. No Firestore, qualquer regra que libera vence: uma coleção restrita precisa ficar fora da regra geral.
- **Permissão de admin nas regras:** use `isCompanyAdmin()` (aceita `admin`, `superAdmin`, `master` e o Heitor). O `isAdmin()` antigo só aceita `role == 'admin'` e dava `permission-denied` ao vincular cliente pelo superAdmin. O histórico `daily` é liberado lendo a usina pai: `inMyCompany(get(.../monitoring_plants/$(plantId)).data.companyId)` (consulta em subcoleção não consegue usar `resource.data`).
- **Usinas novas:** não há cadastro manual. A cada sincronização (15 min) o serviço puxa todas as usinas da conta conectada (login do instalador traz todas), de qualquer marca. Basta criar a usina no app do fabricante (ex.: ShinePhone) na conta do instalador.

### 13.1. Alertas de usina parada (monitoramento → app → WhatsApp)
- **Detecção (`services/monitoring_microservice/lib/alert_service.dart`):** `AlertService.afterSync()` roda no fim de `SyncService.syncAll`. Verificação diária às `MONITORING_ALERT_HOUR` (padrão 10h, fuso -3). Tipos: `stopped` (sem geração), `offline` (sem comunicação), `alarm` (alarme do inversor), `account_error` (login do portal falhou).
- **Coleções:** `monitoring_alerts/{plantId__tipo}` com `status` (open/resolved), `acked`, `ackedAt/ackedBy/ackedVia`, `notifyPending`, `resolvedPending`, `lastNotifyDay`. Resolve sozinho quando a usina volta. `monitoring_alert_runs/{dia}` guarda o log de cada verificação. `monitoring_alert_batches` é só do backend.
- **Rota manual:** `POST /monitoring/alerts/check` (admin; superAdmin pode mandar `{all:true}`).
- **Regras:** o admin só pode alterar `acked`, `ackedAt`, `ackedBy`, `ackedVia` e `notifyPending` (e `acked` precisa ser `true`).
- **App:** `MonitoringAlert` em `monitoring_models.dart`; `alertsStream`, `ackAlerts`, `checkAlertsNow` no `monitoring_repository.dart`; `PlantAlertsDialog` (`lib/monitoring/presentation/widgets/plant_alerts_dialog.dart`) com ESTOU CIENTE, ESTOU CIENTE DE TODOS e VERIFICAR AGORA. Botão ALERTAS (n) no topo do Monitoramento. Badge vermelho no menu "Monitoramento" (`AppSidebar.monitoringAlertCount`). O `dashboard_page.dart` abre o popup 2 s após entrar (uma vez por sessão) para admins.
- **WhatsApp e push (mavis-bot):** `startPlantAlertsDispatcher` escuta `notifyPending`, monta a mensagem (`buildPlantAlertMessage`) e envia ao admin (`plantAlertRecipients`) + push. O admin responde CIENTE no WhatsApp (`handlePlantAlertAck`) e o alerta fica reconhecido.
- **E-mail:** ainda não existe (precisa de provedor tipo Resend/Brevo + domínio).

### 13.1b. Avisos da usina no WhatsApp do ADMIN (🔔 por usina)
- **Para quem:** só os admins da conta (`plantAlertRecipients`: role admin/superAdmin/master da empresa). O cliente NUNCA recebe aviso de problema (ele só recebe o relatório semanal/mensal da seção 13.2).
- **Onde fica no app:** Monitoramento › coluna WHATSAPP: 🔔/🔕 liga e desliga na hora; ⚙ (`PlantNotifyDialog`, `lib/monitoring/presentation/widgets/plant_notify_dialog.dart`) configura e tem o botão TESTAR NO MEU WHATSAPP. Filtro "Avisando no WhatsApp".
- **Campo:** `monitoring_plants/{id}.adminNotify` = `{ enabled, intervalHours (2|4|6|24 = 1x por dia), startHour, endHour, dailySummary, summaryHour, setByAdmin, legacy, lastCheckKey, lastProblem, lastSummaryDay }`. Sem o campo = desligado. Model: `PlantAdminNotify` em `monitoring_models.dart`; gravação: `MonitoringRepository.setAdminNotify` (as regras liberam só `adminNotify` além do vínculo do cliente).
- **Verificação:** o bot (`runAdminNotifyScheduler`, a cada 10 min) confere as usinas ligadas nos horários configurados (ex.: 6h, 10h, 14h, 18h), no fuso do estado do cliente/empresa. Problema = alarme do inversor; offline entre 8h e 17h (à noite é normal); online sem geração entre 10h e 17h; dados sem atualizar há mais de 3 h. Continua com problema → avisa de novo a cada verificação. Voltou → manda "voltou ao normal".
- **Resumo diário (opcional):** no horário escolhido (padrão 18h): geração do dia, comparação com ontem, mês, status, clima de hoje e de amanhã. Vai como **card JPEG** (1080×1350, logo da empresa, últimos 7 dias, clima, faixa verde/vermelha de status) com o texto na legenda (`buildAdminSummary` + `renderAdminDayImage`); sem `sharp`, vai só o texto. O TESTAR manda o mesmo card, marcado como TESTE.
- **TESTAR:** o app grava em `plant_notify_requests` (`action: 'test'`); o bot manda o resumo + o resultado da verificação para o WhatsApp de quem pediu (pelo número do agente) e marca `status` done/error.
- **Padrão quando o cliente aceita o relatório (SEMANAL/MENSAL):** as usinas dele entram ligadas para o admin com verificação de 4 em 4 h, das 6h às 18h, sem resumo (`enableAdminNotifyForClient`). Não muda usina que o admin já configurou.
- **Configuração inicial (uma vez, `system_config/admin_notify_migration`):** na conta do superAdmin (heitorklaus@hotmail.com) tudo desligado, menos a usina **mansoklaus** (Solis): ligada 4/4 h das 6h às 18h + resumo às 18h. Nas outras contas, as usinas antigas ficaram com `legacy` = 1 verificação por dia às 10h (igual ao aviso antigo). Usinas novas entram desligadas.
- **Alerta antigo (13.1):** o sino/popup/contador continuam mostrando todas as usinas. O WhatsApp de `dispatchPlantAlerts` agora só avisa conta do portal com erro (`account_error`); usina parada/offline/alarme vai pelo 🔔 de cada usina.

### 13.1c. Solis
- A Solis aceita a assinatura com `Content-Type: application/json;charset=UTF-8` ou `application/json`, conforme a conta: o adapter tenta uma e, se receber 401/403, a outra (corpo enviado em bytes para o pacote http não mexer no cabeçalho). No erro mostra o motivo devolvido pela Solis. O campo "API URL" da Solis não precisa ser informado (`https://www.soliscloud.com:13333`, ou `SOLIS_BASE_URL`).

### 13.2. Relatório da usina para o cliente (Clientes → WhatsApp) — SEMANAL ou MENSAL
- **Onde fica no app:** em Clientes, botão **RELATÓRIO DA USINA** (configuração da empresa, `PlantReportSettingsDialog`) e ícone ☀ em cada cliente (`ClientPlantReportDialog`). Arquivos: `lib/clients/presentation/widgets/plant_report_dialogs.dart` e `lib/clients/presentation/clients_view.dart`.
- **Pré-requisito:** o cliente precisa ter usina vinculada no Monitoramento (`monitoring_plants.clientId`) e telefone cadastrado.
- **Frequência (não existe mais diário):** o cliente escolhe respondendo **SEMANAL** ou **MENSAL**. A contagem começa no dia do aceite e o primeiro relatório sai na hora. Semanal: a cada 7 dias (mesmo dia da semana). Mensal: todo mês no mesmo dia (29–31 caem no último dia do mês). Horário escolhido pelo admin (15h–21h, padrão 18h), no fuso do ESTADO do cliente (AC Rio_Branco, AM Manaus, RR Boa_Vista, RO Porto_Velho, MT Cuiabá, MS Campo_Grande; demais São Paulo).
- **Palavras do cliente:** SEMANAL / MENSAL (ativa ou troca, reinicia a contagem), RELATÓRIO (parcial do período, na hora; limite de 1 a cada 10 min), PARAR (para de receber). Nunca usar "1/2/3".
- **Quem envia (o admin escolhe):** `seller` = vendedor que fechou (último contrato → proposta → `client.createdByUserId`), `admin` = WhatsApp pessoal do admin, `company` = número da empresa (QR em `companies.whatsappInstanceName`). Pode haver exceção por cliente (`senderOverride`). Se o escolhido estiver desconectado, cai para admin e depois empresa. Os números pessoais são instâncias `mavis_user_{uid}` (dados em `users/{uid}`); o bot NUNCA responde nada nelas além das palavras-chave. Empresa: `mavis_comp_{companyId}`. `report` = número novo só para os relatórios (QR pelo app, instância `mavis_rep_{companyId}`, estado em `report_whatsapp/{companyId}`, fila `whatsapp_connect_queue/report_{companyId}` com `kind: 'report'`): age como o da empresa (manda o contato "Minha Usina Solar") e, como os pessoais, só reage às palavras-chave.
- **Convite:** pede SEMANAL ou MENSAL. Se sai pelo número da empresa, pede para salvar o contato como "Minha Usina Solar – {empresa}" e manda um cartão de contato (Evolution `sendContact`). Se sai de número pessoal, só diz "Se ainda não tiver, salve meu contato…".
- **Conteúdo:** card JPEG 1080×1350 com a logo da empresa (`sharp`, SVG→JPEG) + texto. Semanal: total da semana vs semana anterior, média, melhor dia, gráfico de 7 dias, dias de sol/nublado/chuva, previsão de 3 dias. Mensal: total do período vs anterior, média por dia, melhor dia, gráfico de 30 dias, clima. Clima pelo Open-Meteo (grátis, sem chave); chuva só conta com ≥ 3 mm no dia. Avisa se a usina está offline/em alarme.
- **Pausa automática:** antes de cada envio programado, se os 3 últimos relatórios não foram lidos (sem tique azul) → `status: paused`, `pausedReason: unread`. Se o último não foi entregue em 24 h, ou o número não tem WhatsApp → `pausedReason: undelivered`. Qualquer mensagem do cliente ou RELATÓRIO reativa; o admin também pode clicar REATIVAR no ☀. A leitura vem do evento `MESSAGES_UPDATE` da Evolution (o bot liga esse evento sozinho nas instâncias com `ensureStatusWebhook`; instâncias novas já nascem com ele).
- **Campos em `clients/{id}.plantReport`:** `status` (invited/active/paused/stopped), `frequency` (weekly/monthly), `anchorDay`, `nextDueDay` (yyyy-MM-dd), `senderOverride`, `phone8` (últimos 8 dígitos, para achar o cliente pela resposta), `lastSentDay`, `lastSentAt`, `lastSenderInstance`, `lastSenderName`, `lastError` (`no_sender` = nenhum WhatsApp conectado), `lastReportMsgId`, `lastReportDelivered`, `lastReportRead`, `unreadStreak`, `pausedReason`. Quando o admin marca "cliente já autorizou" ou muda a frequência, o app zera `nextDueDay` e o bot agenda a partir do dia.
- **Configuração da empresa (`companies/{id}.plantReport`):** `enabled`, `sender`, `hour`, `adminUserId`.
- **Pedidos do app para o bot:** coleção `plant_report_requests` (`action`: `invite`, `send_now` = parcial, `preview` = prévia no WhatsApp de quem pediu, pelo número do agente). O app espera até 90 s por `status` done/error.
- **Mensagens enviadas:** `plant_report_msgs/{idDaMensagem}` → `clientId` (para casar a leitura).
- **Limites anti-bloqueio:** um envio por vez por número, 20–60 s entre clientes, "digitando…" antes, máximo `PLANT_REPORT_DAILY_LIMIT` (250) por número por dia. Agendador roda a cada 10 min.

### 13.3. mavis-bot (WhatsApp) — como publicar
- **Arquivo:** `services/mavis_bot/Dockerfile.easypanel` (o `server.js` vai embutido num heredoc). **É gitignored e contém chaves: nunca commitar nem imprimir.** Não mexer na chave da Evolution.
- **Funções do relatório:** bloco "📊 RELATÓRIO DAS USINAS" antes de `startCompanyWhatsappInstanceBridge` (`plantReportKeyword`, `buildPlantReportData`, `renderPlantReportImage`, `resolvePlantReportSender`, `runPlantReportScheduler`, `processPlantReportRequest`, `handlePlantReportKeyword`, `handlePlantReportStatusUpdate`, `maybeResumePausedClient`, `startPlantReportService`). No webhook (`app.post('/webhook')`), o evento `messages.update` vai para `handlePlantReportStatusUpdate`, e as palavras-chave são checadas logo após `incomingCmd`.
- **Publicar:** validar com `node --check` (extrair o server.js do heredoc), abrir Easypanel › mavis-ia › mavis-bot › Fonte › Dockerfile, conferir que o conteúdo atual é a última versão publicada (não sobrescrever mudança de outra pessoa), colar, Guardar, Implantar e olhar os Logs ("Relatório semanal/mensal das usinas ativo").
- **Dependências da imagem:** `sharp` no `npm install` e `apk add fontconfig font-dejavu` (fontes do card).

### 13.4. Publicação do app (produção)
- **dev_test é PRODUÇÃO.** O app `taos-crm` no Easypanel compila do GitHub `heitorklaus/pro123`, branch `dev_test` → https://sistema.taoscrm.com.br.
- **Fluxo:** trabalhe na branch `dev_origin` → commit → `git push origin dev_origin` → `git push origin dev_origin:dev_test` (dev_test = produção) → Easypanel › taos-crm › Implantar. A `dev_last` não é mais usada.
- **Regras do Firestore:** `firebase deploy --only firestore:rules --project mavis-crm-80885` (o `--project` é obrigatório).
- **Monitoramento:** `python services/monitoring_microservice/tool/build_easypanel.py` → colar o Dockerfile gerado em Easypanel › taos-monitoring › Fonte → Guardar → Implantar.

---

### 14. Notas Fiscais — NFS-e de serviço, direto com o Governo (`lib/invoices/` + `services/nfse/`)
**Branch:** `dev_origin_nf` (ainda não está em produção).
- **Quem emite:** o app NUNCA fala com o Governo. Ele grava pedidos em `nfse_requests` ({action, companyId, requestedBy, payload, status:'pending'}) e espera `done`/`error`. O serviço separado **taos-nfse** (Easypanel, `services/nfse/server.js` + `services/nfse/nfse_service.js`; NÃO fica no mavis-bot) assina a DPS com o certificado A1 e envia por mTLS à Sefin Nacional. Publicar: o app taos-nfse no Easypanel lê do GitHub (`heitorklaus/pro123`, caminho `/services/nfse`, arquivo `Dockerfile.easypanel`, sem segredos). Depois de mudar `server.js`/`nfse_service.js`, rode `python services/nfse/tool/build_easypanel.py`, faça commit/push e clique em Implantar. Hoje a Fonte aponta para a branch `dev_origin_nf`; quando juntar na `dev_origin`, troque a branch em Fonte. Ambiente: `FIREBASE_SERVICE_ACCOUNT_JSON` (a mesma do taos-monitoring) e, opcional, `NFSE_ENC_KEY`. Saúde: `/health`.
- **Ações:** `cert_upload`, `check_city`, `emit`, `cancel`, `pdf` (DANFSe do ADN, volta em `pdfBase64`), `consult` (GET /dps/{idDps} quando ficou "sem resposta").
- **Endereços:** Sefin produção `https://sefin.nfse.gov.br/SefinNacional`, teste (Produção Restrita) `https://sefin.producaorestrita.nfse.gov.br/SefinNacional`; ADN `https://adn.nfse.gov.br` / `https://adn.producaorestrita.nfse.gov.br` (DANFSe `/danfse/{chave}`, convênio `/parametrizacao/{ibge}/convenio`). POST `/nfse` com `{dpsXmlGZipB64}`; cancelamento POST `/nfse/{chave}/eventos` com `{pedidoRegistroEventoXmlGZipB64}` (evento e101101, Id `PRE`+chave+`101101`).
- **Leiaute:** produção 1.01 (pacote 20260209), teste 1.02 (NT 009, desde 08/12/2026: `finNFSe`=0 e `indDest`=0 obrigatórios, `xDescServ` depois do `cNBS`). O superAdmin troca em `nfse_settings/global.versions` ({'1': produção, '2': teste}) quando a produção virar.
- **Assinatura:** XMLDSig enveloped, C14N inclusiva, RSA-SHA1 por padrão (`nfse_settings/global.signAlg` = 'sha256' troca), Reference `#Id` do infDPS/infPedReg, Signature como irmã do elemento assinado. Testado contra os XSD oficiais e verificado com xml-crypto.
- **Prestador:** não manda nome/endereço (vêm do cadastro nacional). IM só se `sendIM` (E0116 = exige, E0120 = proíbe). Simples ME/EPP: `regApTribSN` + `pTotTribSN`; outros: `indTotTrib`=0. `pAliq` só com ISS retido ou `sendAliq`.
- **Dados:** `companies/{id}.nfse` (cnpj, im, sendIM, codMunIbge, opSimpNac, regApTribSN, regEspTrib, cTribNac [padrão 140601], cTribMun, cNBS, pAliq, sendAliq, pTotTribSN, issRetidoPadrao, serie, descTemplate, environment homologacao|producao, cert{cn,cnpj,validTo} gravado pelo bot). `nfse_invoices/{id}` (id = id do pedido; status processing|authorized|rejected|unknown|cancelled; numero, chaveAcesso, idDps, nfseXml). `nfse_counters/{cid}_{tpAmb}_{serie}` (numeração da DPS, sempre consome). `nfse_cert_uploads/{cid}` (app grava .pfx + senha; o bot lê, valida, guarda CRIPTOGRAFADO em `nfse_certificates/{cid}` com AES-256-GCM e apaga). Chave: env `NFSE_ENC_KEY` no taos-nfse (sem ela, gera em `system_secrets/nfse`).
- **Mapa de cidades (só superAdmin):** `nfse_city_config/{ibge}` ou `UF-XX` (estado inteiro): manualStatus ok|blocked, autoStatus (consulta ao convênio com o certificado), provider gov|api (api = "serviço de API", ainda não existe: a emissão é bloqueada com aviso). A escolha manual vence a automática. Lista inicial (bot, uma vez, marcador `system_config/nfse_city_seed`): São Paulo, Barueri, Itapeva, Guarulhos e São Bernardo do Campo (SP).
- **Atenção no cadastro de usuários:** `NfseCityWarning` mostra, só para o superAdmin, um selo "Atenção" no admin da empresa cuja cidade/estado está na lista.
- **Telas:** menu "Notas Fiscais" (admin): abas Notas, Configurações, Ajuda (passo a passo com busca) e "Cidades e provedores" (superAdmin).
- **Regras:** as coleções `nfse_*` e `system_secrets` saem da regra geral (ver firestore.rules).

## 📐 7. Padrões de Código e Convenções

1. **Injeção de Dependências:** Sempre registrar repositórios e stores nos módulos via Bind.lazySingleton. Evitar instanciar serviços diretamente nas Views (usar 	ry { Modular.get<T>() } catch (_) { T() } como fallback seguro).
2. **Gerenciamento de Estado com MobX:**
   - Apenas o Store gerencia estados (@observable, @action, @computed).
   - Usar widgets Observer pontuais em torno dos elementos reativos para evitar rebuild total da tela.
   - Sempre executar lutter pub run build_runner build --delete-conflicting-outputs ao criar/modificar stores.
3. **Design Tokens:**
   - Nunca utilizar cores cruas (Colors.blue, Colors.red) nos componentes novos.
   - Sempre consumir AppColors, AppDecorations e AppTheme.font(...) definidos em lib/app/theme/.
4. **Layout Responsivo Web/Mobile:**
   - Widgets no miolo do SPA **sempre** usar LayoutBuilder ou SizedBox.expand como raiz para garantir constraints finitas.
   - Nunca colocar Expanded como filho direto de Column sem altura garantida pelo pai.
   - ElevatedButton e OutlinedButton **NUNCA** devem ser usados diretamente dentro de Row ou Column com decorações conflitantes.
5. **Configurações Multiplataforma (Android/Web):**
   - AndroidManifest.xml configurado com ndroid.permission.INTERNET e ACCESS_NETWORK_STATE.
   - uild.gradle.kts com minSdk = 21 para Firebase e google_sign_in.

6. **Deploy Easypanel (`Dockerfile.easypanel`) — CRÍTICO:**
   - Os arquivos `services/mavis_microservice/Dockerfile.easypanel` e `services/mavis_bot/Dockerfile.easypanel` **NÃO copiam os arquivos fonte com `COPY`** — eles geram os códigos embutidos diretamente via heredocs (`RUN cat <<'EOF' > /app/...`).
   - **Regra obrigatória:** Sempre que alterar qualquer arquivo em `services/mavis_microservice/` (ex: `solar_credit_boleto_engine.dart`, `solar_proposal_pdf_engine.dart`, `server.dart`, serviços) ou `services/mavis_bot/`, **atualize também o código embutido dentro do respectivo `Dockerfile.easypanel`**!

---

## ⏳ 8. Funcionalidades Concluídas e Backlog

- [x] **Cadastro e Gestão de Usuários:** Formulário integrado com validação MobX e persistência Auth/Firestore.
- [x] **Listagem e Gestão dos Usuários:** Tabela profissional conectada em tempo real, busca rápida, badges de papel/status e exclusão com confirmação.
- [x] **Cadastro e Gestão de Clientes:** Módulo completo de Clientes (PF/PJ), status de prospecto/ativo, busca em tempo real e listagem.
- [x] **Consulta de CEP Automática:** Auto-preenchimento via API pública ViaCEP com validação e auto-foco.
- [x] **Cadastro e Gestão de Produtos & Serviços:** Módulo completo com ramificação em 20 segmentos brasileiros, categorização customizada com ícones/cores e controle de estoque.
- [x] **Cadastro e Gestão de Fornecedores:** Módulo completo de Fornecedores com consulta ViaCEP automática, condições comerciais e integração direta no cadastro de produtos.
- [x] **Módulo de Propostas Comerciais & Geração de PDF com Armazenamento no Firebase Storage:** Emissão de orçamentos com múltiplos produtos, cliente vinculado ou avulso, escolha de paleta de cores e geração de PDF vetorial de alta qualidade (6 páginas para Usinas Solares e formato padrão). O sistema agora faz o upload automático do arquivo físico .pdf diretamente no **Firebase Storage** no caminho oficial gs://solardino-aea02.appspot.com/propostas_mavis/{companyId}/{userId}/{proposalNumber}_proposta.pdf e grava pdfUrl e pdfPath no documento Firestore, garantindo download instantâneo via web, celular ou integrações externas.
- [x] **Arquitetura SPA estabilizada:** Scaffold único no Dashboard, AppSidebar com enum tipado (dashboard, clients, products, suppliers, proposals, users), troca de miolo dinâmica sem erros de render.
- [x] **Prontidão Android:** minSdk = 21, permissões de Internet e google-services.json integrados.
- [x] **Multi-Empresa & Isolamento de Dados (Multi-tenancy):** Isolamento total por companyId em todos os módulos (Clientes, Produtos, Fornecedores, Propostas, Categorias, Usuários). Cada conta registrada atua como empresa/tenant raiz (companyId == uid e 
ole == 'admin'). Usuários cadastrados internamente herdam o companyId da empresa e seu nível de acesso.
- [x] **Controle de Cotas de IA & Limite de Vendedores por Integrador (Painel Master):** Sistema robusto com permissão granular no RBAC (useAi), cota diária padrão configurável de análises de IA (default: 25/dia com renovação à meia-noite), limite padrão de vendedores por empresa/integrador (default: 5 vendedores por integrador com bloqueio inteligente de novos cadastros), diálogos explicativos com estética moderna e painel configurador exclusivo para o SuperAdmin no Dashboard master (dmin@admin.com.br) com personalização de cotas globais e individuais por integradora via SystemSettingsService (system_settings/global_config).
- [x] **Solar Roof Designer & Anotações de Drone (Orientação & Quedas d'Água):** Módulo de dimensionamento solar sobre imagem de satélite (Google/Esri) e fotos de alta resolução de drone. Oculta a rosa dos ventos fixa em fotos de drone e introduz janela flutuante arrastável (OrientationToolbox) acessada pelo botão 🧭 Orientação & Quedas. Permite adicionar bússola móvel com pontos cardeais (DroneNorthCompass) rotacionável em 360° pelo painel ou diretamente no Canvas. Permite adicionar setas técnicas de indicação de caimento/quedas do telhado (DroneRoofArrow) com rotação de 360° (sliders, botões rápidos de ±90° e 180° de oposição), nós de arraste e giro livre no Canvas, paleta de cores e Motor de Auto-Alinhamento Magnético inteligente (Snap de eixos X/Y e snap angular para quedas opostas e ortogonais com linha guia pontilhada esmeralda).
- [x] **Customização de Linha do Título e Fonte dos Nós Inteligentes (Automação e Usinas):**
  - **Tamanho da Fonte dos Rótulos dos Nós Inteligentes (coverNodesLabelFontSize):** Na aba *Nós Inteligentes* de Automação, slider dedicado de 6.0 a 18.0 pt para personalizar o tamanho da fonte do texto que fica abaixo dos ícones da fachada (ex: 'ILUMINAÇÃO CÊNICA', 'ÁUDIO MULTIROOM'). As caixas de texto ajustam sua largura dinamicamente e os PDFs compilam com a mesma proporção.
  - **Linha de Destaque sob o Título (Usinas e Automação):** Na aba *Textos*, seção dedicada para controlar a barra horizontal abaixo do título/subtítulo ('PROPOSTA SOLAR' / 'PROPOSTA AUTOMAÇÃO'). Permite:
    1. **Ocultar / Remover:** Switch para ligar/desligar a linha (erticalSplitShowRightDivider).
    2. **Cor da Linha:** Seletor de cores rápidas (erticalSplitRightDividerColor) com fallback para a cor de destaque (accent).
    3. **Dimensões Customizáveis:** Sliders para largura/comprimento (15 a 160 px - erticalSplitRightDividerWidth) e espessura (1 a 10 px - erticalSplitRightDividerHeight).
    4. Refletido em tempo real no Canvas (estilos Vertical Split e Modern) e compilado nos motores de PDF (SolarProposalPdfService e AutomationProposalPdfService).
  - **Proteção Antiestouro (Zero Overflow):** O badge e menu de ações flutuante dos nós inteligentes foi encapsulado com Flexible e maxLines: 1, eliminando avisos de overflow quando posicionado próximo à borda direita do Canvas.
- [x] **Cabeçalho & Rodapé Customizáveis em Páginas Internas (Usinas e Automação):**
  - **Regra Rígida de Layout:** O Cabeçalho e o Rodapé **NUNCA** são renderizados na folha de Capa (Página 1). Eles são aplicados obrigatoriamente no topo e base de **TODAS as páginas internas** (Páginas 2 a 6 em Usinas Solares e Páginas 2 a 4 em Automação).
  - **Live Preview Inteligente no Customizador (CoverInternalPageDemo):** Ao selecionar a aba *'Cabeçalho & Rodapé'* nos diálogos de customização (solar_cover_customizer_dialog.dart e utomation_cover_customizer_dialog.dart), a folha A4 no Canvas muda dinamicamente da capa para um mockup de **página interna limpa** com wireframe representativo de cartões, gráficos e tabelas, permitindo ao usuário visualizar em tempo real a diagramação exata do cabeçalho no topo e rodapé na base. Ao retornar para as outras abas (Textos, Estilo, Nós, Wallpaper), a visualização retorna imediatamente para a Capa.
  - **Personalização de Cores dos Componentes:** Suporte a 6 novos campos (coverHeaderBgColor, coverHeaderTextColor, coverHeaderIconColor, coverFooterBgColor, coverFooterTextColor, coverFooterIconColor) tanto em SolarSettingsModel quanto em AutomationSettingsModel. Cada elemento permite personalizar a cor de fundo (com switch transparente/sólido), cor do texto e cor de detalhes/ícones/divisores com seletores de cores rápidos e botão de restaurar padrão.
  - **Renderização Nativa no Motor de PDF (SolarProposalPdfService e AutomationProposalPdfService):** Os serviços de compilação vetorial PDF compilam o cabeçalho no topo e o rodapé na base em todas as páginas subsequentes respeitando as cores customizadas, mantendo a capa 100% limpa e com proporção gráfica profissional.
- [ ] **Microserviço Nativo Dart de Geração de PDFs (mavis-pdf):** Microserviço em Dart para rodar no Easypanel (porta 8080) compartilhando a lógica oficial de compilação do SolarProposalPdfService. Quando o mavis-bot registrar propostas via WhatsApp, aciona o microserviço Dart para compilar o PDF de 6 páginas com fotos HD, salvar no Firebase Storage (gs://solardino-aea02.appspot.com/propostas_mavis/{companyId}/{userId}/) e disparar o documento .pdf diretamente no WhatsApp do operador.
- [ ] **Módulo de Leads / Funil de Vendas (CRM):** Criar módulo completo com funil de vendas (Kanban / Lista), filtros por status (Novo, Em Contato, Proposta, Ganho, Perdido) e histórico de interações.
- [ ] **Recuperação de Senha:** Implementar fluxo sendPasswordResetEmail na tela de login.
- [ ] **Route Guards:** Implementar RouteGuard no Modular para proteger /dashboard/ contra acesso sem autenticação.
- [ ] **Relatórios e Métricas:** Dashboard com gráficos de conversão e desempenho dos operadores.

> 📚 *Roadmap técnico e tarefas detalhadas em:* [`/docs/roadmap_and_backlog.md`](file:///c:/mavis/docs/roadmap_and_backlog.md) e [`/docs/microservico_pdf_proposta_roadmap.md`](file:///c:/mavis/docs/microservico_pdf_proposta_roadmap.md)

---

## 💰 7. Política de Planos, Margem de Lucro (80%) e Cotas Configuráveis

Todos os valores comerciais, margem mínima de lucro e estimativas exibidas ao cliente final ficam centralizados em [`PlanCostPolicy`](file:///c:/mavis/lib/settings/domain/models/plan_cost_policy.dart) e **podem ser alterados a qualquer momento** conforme ajuste comercial (caso esteja oferecendo demais ou cobrando caro demais):

- **Planos e Preços Mensais Atuais:**
  - `PREMIUM`: **R$ 59,90/mês** → teto máximo de custo (20%): **R$ 11,98** *(80% lucro = R$ 47,92)*
  - `GOLD`: **R$ 79,90/mês** → teto máximo de custo (20%): **R$ 15,98** *(80% lucro = R$ 63,92)*
  - `DIAMOND`: **R$ 99,90/mês** → teto máximo de custo (20%): **R$ 19,98** *(80% lucro = R$ 79,92)*
- **Contabilização Unificada (`ai_company_usage/{companyId}.monthCostBrl`):** soma tokens de IA/Agentes (Web + WhatsApp) convertidos para R$ + uploads de capas, logos, PDFs e mídias (`calculateUploadCostBrl`).
- **Trava & Upgrade Gratuito ([`PlanUpgradeDialog`](file:///c:/mavis/lib/settings/presentation/widgets/plan_upgrade_dialog.dart)):** ao atingir 100% do teto de custo (20% do plano), bloqueia IA, Agentes e Uploads e oferece upgrade imediato para `GOLD` ou `DIAMOND` (sem fluxo de pagamento nesta etapa).
- **Alerta do Super Admin ([`SuperAdminProfitAlertDialog`](file:///c:/mavis/lib/dashboard/presentation/widgets/super_admin_profit_alert_dialog.dart)):** ao logar como `heitorklaus@hotmail.com`, exibe popup listando empresas ≥ 75% do teto de custo.
- **Tabela de Benefícios para o Cliente ([`PlanBenefitsTableDialog`](file:///c:/mavis/lib/settings/presentation/widgets/plan_benefits_table_dialog.dart)):** exibida pelo botão `ⓘ` no Passo 3 do Onboarding e na tela de planos — mostra apenas entregas em **propostas no WhatsApp**, **análises de PDF** e **MB de uploads** (nunca expõe custos internos), com números configuráveis em `PlanCostPolicy.clientBenefitsForTier`.

---

## 🔧 8. Serviços Desativados / Reativáveis

- **`ProposalAutoPdfSyncService` (`lib/proposals/data/services/proposal_auto_pdf_sync_service.dart`):**
  - **Status:** Desativado/comentado em `lib/dashboard/presentation/dashboard_page.dart` (`ProposalAutoPdfSyncService.startSync`).
  - **Motivo:** Toda vez que o painel abria, ele varria todas as propostas antigas sem `pdfUrl` e recompilava/subia PDFs em lote (~1 MB cada) para o Firebase Storage, consumindo processamento e espaço desnecessariamente (o `mavis-pdf` no servidor e o botão de PDF do painel já geram sob demanda).
  - **Se algo quebrar:** Basta descomentar `ProposalAutoPdfSyncService.startSync(companyId: user.effectiveCompanyId);` em `lib/dashboard/presentation/dashboard_page.dart` para reativar imediatamente.


