# 🧾 Planejamento de Integração Fiscal (NF-e & NFS-e) — TAOS CRM

> Documento de referência para futura implementação de emissão de Notas Fiscais em **todos os estados do Brasil (26 estados + DF)** e municípios dentro do ecossistema **TAOS CRM**.

---

## 1. Preciso assinar algum serviço externo?

### Para testar e desenvolver (Homologação)
- **Não precisa pagar nada.** Gateways como **Nuvem Fiscal** e **Focus NFe** oferecem ambiente gratuito de **Homologação** (testes sem valor fiscal) para integrar e validar todo o fluxo.

### Para emitir notas reais (Produção)
Você tem **2 caminhos possíveis**:

1. **Usar um Gateway / API Fiscal (Recomendado):**
   - Exemplos: **Nuvem Fiscal**, **Focus NFe**, **PlugNotas (TecnoSpeed)**, **eNotas**.
   - **Precisa assinar um plano** (normalmente cobrado por volume de notas ou por CNPJ ativo; custo pode ser embutido nos planos do TAOS CRM).
   - **Por que vale a pena:**
     - Uma **única integração REST** já cobre **todos os 27 ambientes da SEFAZ (NF-e)** e **centenas/milhares de prefeituras (NFS-e)**.
     - O gateway cuida das atualizações obrigatórias da Receita Federal (Notas Técnicas), contingência (`SVC-AN` / `SVC-RS`), geração de **DANFE (PDF)** e armazenamento/assinatura com **Certificado A1**.

2. **Integração Direta na SEFAZ (Sem intermediário / Sem mensalidade de API):**
   - Tecnicamente possível para **NF-e (Produtos)** usando bibliotecas open-source no backend (ex: `sped-nfe` em PHP ou bibliotecas Node/Python com assinatura XMLDSig + mTLS).
   - **Desvantagens:** exige manter URLs e regras de **todos os estados**, tratar mudanças constantes de layout da Receita Federal/SEFAZ e contingências manualmente; além disso, para **NFS-e (Serviços)** cada prefeitura tem um padrão diferente, tornando a manutenção manual muito cara.

---

## 2. Tipos de Notas Fiscais Aplicáveis ao TAOS CRM (Energia Solar & Serviços)

- **NF-e (Modelo 55 — Nota Fiscal Eletrônica de Produtos):**
  - Para venda de kits fotovoltaicos, inversores, módulos solares, estruturas e equipamentos.
  - Âmbito **estadual** (SEFAZ de cada UF), com layout XML padronizado nacionalmente.
- **NFS-e (Nota Fiscal de Serviços Eletrônica):**
  - Para serviços de instalação, projeto de engenharia, homologação na distribuidora, manutenção e O&M.
  - Âmbito **municipal** (prefeituras / Padrão Nacional NFS-e).

---

## 3. Arquitetura Recomendada no TAOS CRM

Aproveitando a estrutura atual (Flutter Web/Android/iOS + Cloud Firestore + Microsserviço em container, como o do Pagar.me):

### A. Microsserviço Fiscal (Backend)
Endpoints seguros (nunca expor API Keys fiscais no app Flutter):
- `POST /fiscal/companies/:companyId/certificate` — Envio e validação do **Certificado Digital A1 (`.pfx`)** + senha para o gateway.
- `POST /fiscal/nfe` — Emissão de NF-e (a partir de proposta/contrato ou avulsa).
- `POST /fiscal/nfse` — Emissão de NFS-e (serviços).
- `GET /fiscal/invoices/:id/status` — Consulta de autorização / rejeição SEFAZ.
- `GET /fiscal/invoices/:id/pdf` — Download do **DANFE (PDF)**.
- `GET /fiscal/invoices/:id/xml` — Download do **XML autorizado**.
- `POST /fiscal/invoices/:id/cancel` — Cancelamento dentro do prazo legal.
- `POST /fiscal/invoices/:id/cce` — Carta de Correção Eletrônica (CC-e).
- `POST /fiscal/webhook` — Webhook para atualizar automaticamente o status da nota no Firestore.

### B. Dados Necessários no Firestore (Multi-tenant)
1. **Empresa Emissora (`companies/{companyId}` — aba Dados Fiscais):**
   - CNPJ, Razão Social e Nome Fantasia
   - **Inscrição Estadual (IE)** (obrigatória para NF-e) e **Inscrição Municipal (IM)** (para NFS-e)
   - **Regime Tributário** (`Simples Nacional` / `Lucro Presumido` / `Lucro Real` / `MEI`)
   - Série e próxima numeração de NF-e / NFS-e
   - Status do Certificado Digital A1 (validade e vínculo no gateway)
   - Ambiente ativo (`homologacao` ou `producao`)

2. **Produtos (`products/{productId}` — campos fiscais):**
   - **NCM** (8 dígitos)
   - **CFOP** padrão (ex: `5102` venda interna, `6102` venda interestadual)
   - **CSOSN** (Simples Nacional, ex: `102`, `500`) ou **CST** (Regime Normal)
   - **Origem da mercadoria** (`0` Nacional, `1`/`2` Importada, etc.)
   - **Unidade comercial** (`UN`, `KIT`, `PC`, `M`, etc.) e **CEST** (quando aplicável)

3. **Clientes (`clients/{clientId}`):**
   - CPF ou CNPJ válido
   - Inscrição Estadual (quando PJ contribuinte) ou indicador de não contribuinte
   - Endereço completo com **Código IBGE do Município** (7 dígitos — pode ser preenchido automaticamente pelo **ViaCEP**, que já retorna o campo `ibge`)

4. **Nova Coleção `fiscal_invoices/{invoiceId}`:**
   - `companyId`, `proposalId` / `contractId`, `clientId`, `createdByUserId`
   - `type` (`nfe` | `nfse`), `environment` (`homologacao` | `producao`)
   - `status` (`processing` | `authorized` | `rejected` | `cancelled`)
   - `number`, `series`, `accessKey` (chave de 44 dígitos), `protocol`
   - `rejectionReason` (mensagem amigável da SEFAZ/Prefeitura em caso de erro)
   - `pdfUrl`, `xmlUrl`, `totalValue`, `issuedAt`, `createdAt`

### C. Interface no TAOS CRM (Web & App)
- **Configurações da Empresa:** nova aba **Fiscal / Certificado A1** para upload do `.pfx`, senha, IE/IM, regime tributário e toggle *Homologação / Produção*.
- **Propostas & Contratos:** botão **"Emitir NF-e / NFS-e"** em propostas ganhas/contratos, pré-preenchendo cliente, itens, valores e impostos padrão.
- **Módulo / Aba Notas Fiscais (ou dentro de Financeiro):**
  - Listagem em tempo real com status colorido (`Autorizada`, `Processando`, `Rejeitada`, `Cancelada`).
  - Ações rápidas: visualizar/baixar **DANFE (PDF)**, baixar **XML**, enviar por WhatsApp/E-mail, emitir **CC-e** ou **Cancelar**.

---

## 4. Pré-requisitos para Colocar no Ar

### Para começar em Homologação (Testes)
- [ ] Escolher o gateway fiscal (ex: **Nuvem Fiscal** ou **Focus NFe**).
- [ ] Criar conta gratuita e gerar a **API Key de Homologação**.
- [ ] Definir se cada empresa cliente sobe seu próprio Certificado A1 (multi-tenant).

### Para Produção (Notas Reais)
- [ ] Empresa emissora com **Certificado Digital A1 (`.pfx`)** válido.
- [ ] Empresa credenciada para emitir NF-e na **SEFAZ do seu estado** (e/ou na Prefeitura para NFS-e).
- [ ] Plano ativo no gateway fiscal escolhido.

---

## 5. Como retomar este trabalho no futuro
Quando for implementar, basta pedir ao agente:
> *"Leia o arquivo `FISCAL.md` e vamos iniciar a integração fiscal com o gateway [Nuvem Fiscal / Focus NFe]."*
