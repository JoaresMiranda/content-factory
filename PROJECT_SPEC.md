# PROJECT SPECIFICATION — CONTENT FACTORY

## 1. CONTEXTO DO PROJETO

Desenvolver uma aplicação web genérica chamada Content Factory, destinada à pesquisa, criação, produção, revisão, publicação e análise de conteúdo audiovisual para redes sociais.

O Content Factory não deve possuir nome, nicho, idioma, plataforma, identidade visual, fontes ou credenciais de um canal codificados como padrão global. Cada workspace poderá administrar vários canais independentes, configurados por seus usuários autorizados.

**Objetivo:** oferecer uma plataforma extensível de produção audiovisual, com automação assistida por IA e aprovação humana nos pontos editoriais e de publicação definidos para o produto.

O contexto do canal deverá determinar os dados, configurações, integrações, conteúdo e permissões aplicados em cada operação.

## 2. STACK OBRIGATÓRIA

Frontend:

- Next.js com App Router.
- React.
- TypeScript.
- Tailwind CSS.
- Componentes reutilizáveis.

Backend:

- Next.js Route Handlers.
- Server Actions quando apropriado.
- Zod para validação.
- Serviços organizados por domínio.

Infraestrutura:

- Vercel para aplicação web.
- Supabase PostgreSQL.
- Supabase Auth.
- Supabase Storage.
- Supabase Queues.
- Supabase CLI.

Inteligência artificial:

- OpenAI API para pesquisa assistida, classificação e roteiros.
- ElevenLabs para narração.

Processamento:

- Node.js.
- FFmpeg.
- Docker.
- Worker independente.

Distribuição:

- YouTube Data API.
- TikTok Content Posting API.

Organização:

- Monorepo.
- npm workspaces.
- Turborepo.

## 3. ARQUITETURA

Separar a aplicação em:

1. apps/web: interface e backend HTTP.
2. apps/worker: processamento assíncrono e renderização.
3. packages/shared: tipos, schemas e constantes.
4. packages/database: clientes e tipos do Supabase.
5. packages/ai: serviços de inteligência artificial.
6. packages/integrations: integrações externas.
7. packages/video-engine: motor de renderização.

A Vercel não deverá executar renderizações pesadas.

O Worker deverá consumir tarefas das filas do Supabase, executar FFmpeg e armazenar os arquivos finalizados no Supabase Storage.

Utilizar processamento idempotente, controle de tentativas e logs estruturados.

## 4. MÓDULOS FUNCIONAIS

### 4.1. Dashboard

Apresentar:

- Pautas encontradas.
- Pautas aguardando aprovação.
- Roteiros aprovados.
- Vídeos em produção.
- Vídeos aguardando aprovação.
- Publicações realizadas.
- Visualizações.
- Retenção.
- Custos de produção.

### 4.2. Pesquisa de curiosidades

Criar um módulo que permita:

- Executar pesquisas manualmente.
- Executar pesquisas agendadas.
- Consultar fontes previamente cadastradas.
- Identificar curiosidades relevantes.
- Classificar temas com IA.
- Identificar duplicidades.
- Registrar fontes e evidências.
- Aprovar ou rejeitar pautas.

Categorias editoriais e fontes deverão ser configuradas por canal. Não inserir categorias, fontes ou outros dados de um nicho como seeds globais ou requisito da aplicação.

A IA deverá apresentar justificativa e evidências para suas avaliações.

Não considerar uma informação verdadeira apenas por sua repetição em diferentes sites.

### 4.3. Roteirização

Gerar roteiros em português brasileiro.

Cada roteiro deverá conter:

- Título.
- Gancho inicial.
- Desenvolvimento.
- Conclusão.
- CTA.
- Duração estimada.
- Cenas.
- Narração por cena.
- Descrição visual por cena.
- Termos para pesquisa de imagens.
- Referências factuais.

Utilizar saída estruturada em JSON e validação com Zod.

Permitir edição manual, versionamento e aprovação.

### 4.4. Biblioteca de mídia

Permitir:

- Pesquisar imagens e vídeos.
- Importar arquivos.
- Armazenar no Supabase Storage.
- Vincular mídia às cenas.
- Registrar origem.
- Registrar licença.
- Registrar autoria e atribuição.
- Substituir assets.

Não utilizar materiais sem autorização ou licença adequada.

### 4.5. Narração

Integrar ElevenLabs.

Permitir:

- Gerar narração.
- Selecionar voz.
- Configurar velocidade.
- Armazenar arquivos.
- Reproduzir prévias.
- Regenerar áudio.

### 4.6. Renderização

Desenvolver motor próprio com FFmpeg.

Configuração inicial:

- Formato vertical 9:16.
- Resolução 1080x1920.
- 30 FPS.
- MP4.
- H.264.
- AAC.
- Legendas embutidas.
- Identidade visual do canal.

Permitir:

- Montagem de cenas.
- Sincronização de narração.
- Inserção de legendas.
- Transições.
- Trilha sonora licenciada.
- Logo e identidade visual.
- Geração de thumbnail.

O motor deverá utilizar templates configuráveis.

### 4.7. Aprovação

Nenhuma pauta, roteiro ou vídeo deverá ser publicado sem aprovação humana no MVP.

O usuário deverá visualizar o material e aprovar, rejeitar ou solicitar ajustes.

### 4.8. Publicação

Implementar integração OAuth com YouTube.

Permitir:

- Upload de vídeos.
- Configuração de título.
- Descrição.
- Hashtags.
- Agendamento.
- Registro do ID externo.
- Registro da URL.
- Tratamento de falhas.

Preparar integração TikTok utilizando Content Posting API, respeitando permissões e requisitos de aprovação da aplicação.

Não simular publicações reais.

### 4.9. Analytics

Coletar métricas disponibilizadas pelas APIs:

- Visualizações.
- Curtidas.
- Comentários.
- Compartilhamentos.
- Tempo médio assistido.
- Percentual assistido.
- Inscritos conquistados, quando disponível.

Armazenar snapshots históricos.

### 4.10. Controle financeiro

Registrar custos estimados de:

- OpenAI.
- ElevenLabs.
- Pesquisa.
- Materiais visuais.
- Renderização.
- Armazenamento.

Apresentar custo estimado por vídeo e por canal.

## 5. BANCO DE DADOS

Utilizar Supabase PostgreSQL.

Entidades principais:

- channels
- profiles
- workspaces
- workspace_members
- channel_members
- user_invitations
- invitation_channels
- workspace_setup
- platform_accounts
- sources
- topics
- topic_sources
- scripts
- script_scenes
- media_assets
- production_jobs
- videos
- publications
- video_metrics
- automation_logs

Criar migrations SQL versionadas.

Utilizar UUID, timestamps, índices, constraints e relacionamentos adequados.

Habilitar RLS em todas as tabelas expostas.

Implementar autorização por workspace, canal e papel. A associação ao workspace, por si só, não concede acesso aos dados editoriais de todos os canais. Não utilizar políticas genéricas que permitam acesso indiscriminado a todos os usuários autenticados.

O papel master é global dentro do workspace. Os demais papéis são atribuídos por canal e podem variar para o mesmo usuário em canais diferentes. Toda operação deve validar o canal ativo no backend e no banco; não confiar em `channel_id` enviado pelo frontend sem verificar a associação e o papel.

Armazenar arquivos no Supabase Storage, mantendo apenas referências e metadados no PostgreSQL.

Credenciais OAuth deverão ser armazenadas em ambiente seguro, criptografadas e nunca expostas no frontend.

## 6. FILAS

Criar três filas:

- research_jobs
- render_jobs
- publish_jobs

Utilizar Supabase Queues.

Implementar:

- Reserva de mensagens.
- Controle de visibilidade.
- Idempotência.
- Tentativas limitadas.
- Backoff exponencial.
- Registro de erros.
- Recuperação de tarefas interrompidas.
- Monitoramento do Worker.

## 7. INTERFACE

Criar interface administrativa moderna, responsiva e intuitiva.

Identidade visual da aplicação:

- Estética SaaS.
- Layout limpo.
- Navegação lateral.
- Cards informativos.
- Tabelas funcionais.
- Estados de carregamento.
- Mensagens de erro.
- Feedback de sucesso.
- Componentes reutilizáveis.

Menu:

1. Dashboard.
2. Pesquisa.
3. Pautas.
4. Roteiros.
5. Produções.
6. Publicações.
7. Analytics.
8. Biblioteca de mídia.
9. Configurações.

A identidade visual de cada canal deverá ser configurável separadamente da identidade do Content Factory e dos demais canais.

Disponibilizar seletor de canal na navegação principal. O usuário deve ver somente canais autorizados e o canal ativo deve permanecer evidente em todos os módulos. O master também terá uma área global para administrar o workspace, canais, usuários e permissões.

## 8. SEGURANÇA

- Não expor chaves privadas.
- Utilizar variáveis de ambiente.
- Utilizar Supabase Auth com Google OAuth como único método de autenticação. Não oferecer login local por senha, não solicitar senha do usuário e não armazenar senha ou hash de senha em tabelas da aplicação.
- Exigir autorização/invitação explícita após autenticação Google; autenticação válida não concede acesso a workspaces ou canais.
- Separar o OAuth do Google para login do OAuth de YouTube e de outras plataformas sociais. Credenciais, callbacks, scopes, finalidade e armazenamento de tokens são independentes.
- Criar o master inicial por bootstrap atômico e protegido, com apenas um master por workspace; não permitir reivindicação pública baseada somente em ser o primeiro usuário a acessar.
- Ao iniciar uma instalação nova, solicitar ao responsável o endereço Gmail verificado que será o usuário master inicial. Configurar esse endereço somente em variável de ambiente server-side (`BOOTSTRAP_MASTER_EMAIL`), exigir autenticação Google pela mesma conta e nunca gravar o endereço pessoal em documentação, código versionado, logs ou dados de exemplo.
- Validar dados com Zod.
- Implementar autenticação.
- Implementar autorização.
- Aplicar autorização por canal em Server Actions, Route Handlers, RLS, Storage e tarefas do worker.
- Proteger endpoints internos.
- Validar chamadas Cron.
- Registrar operações.
- Proteger tokens OAuth.
- Implementar tratamento de erros.
- Não registrar segredos nos logs.

## 9. CRITÉRIOS DE QUALIDADE

Todo código deverá:

- Utilizar TypeScript.
- Seguir princípios de separação de responsabilidades.
- Possuir tipagem adequada.
- Evitar duplicação.
- Utilizar serviços reutilizáveis.
- Possuir tratamento de erros.
- Possuir testes para regras críticas.
- Possuir documentação.
- Manter compatibilidade entre os pacotes do monorepo.

Não implementar funcionalidades apenas visualmente.

Botões e formulários deverão estar conectados às funcionalidades reais.

Quando uma integração externa não estiver configurada, apresentar claramente o estado de configuração pendente.

## 10. ESTRATÉGIA DE DESENVOLVIMENTO

Desenvolver em sprints:

SPRINT 01:
Fundação, monorepo, Supabase, autenticação e dashboard.

SPRINT 02:
Cadastro do canal, fontes e gerenciamento de pautas.

SPRINT 03:
Pesquisa automatizada, classificação e aprovação.

SPRINT 04:
Geração, edição e aprovação de roteiros.

SPRINT 05:
ElevenLabs, biblioteca de mídia e preparação dos assets.

SPRINT 06:
Worker, FFmpeg, renderização e aprovação de vídeos.

SPRINT 07:
Integração YouTube e preparação TikTok.

SPRINT 08:
Analytics, testes e deploy.

## 11. REGRAS PARA O CODEX

Antes de começar:

1. Analise este documento.
2. Verifique se existe código no repositório.
3. Identifique dependências e configurações existentes.
4. Apresente o plano de implementação.
5. Identifique eventuais inconsistências técnicas.

Durante o desenvolvimento:

1. Trabalhe uma sprint por vez.
2. Não sobrescreva arquivos sem analisar seu conteúdo.
3. Crie migrations versionadas.
4. Atualize a documentação.
5. Execute lint.
6. Execute typecheck.
7. Execute testes.
8. Corrija erros antes de avançar.
9. Não invente credenciais ou integrações.
10. Não considere uma tarefa concluída sem validar seu funcionamento.

Ao terminar cada sprint, apresentar:

- Arquivos criados.
- Arquivos alterados.
- Funcionalidades implementadas.
- Testes executados.
- Resultado dos testes.
- Configurações pendentes.
- Próximas atividades.

## 12. PRIMEIRA SOLICITAÇÃO

Esta seção registra o escopo histórico da Sprint 01, já concluída. Não reiniciar o projeto nem tratar a instrução abaixo como a próxima tarefa.

Comece exclusivamente pela SPRINT 01.

Entregue:

- Estrutura completa do monorepo.
- Configuração npm workspaces e Turborepo.
- Aplicação Next.js.
- TypeScript.
- Tailwind CSS.
- Integração inicial Supabase.
- Configuração de autenticação.
- Migrations iniciais.
- Estrutura de layout administrativo.
- Dashboard inicial.
- Arquivo .env.example.
- README com instruções de instalação e execução.

Não implemente ainda pesquisa, geração de roteiros ou renderização.

Primeiro garanta uma fundação consistente, executável e testada.

Após concluir, aguarde a validação antes de iniciar a SPRINT 02.

## 13. EVOLUÇÃO ARQUITETURAL PÓS-SPRINT 08

As Sprints 01–08 já existem no repositório. A mudança arquitetural descrita em `ARCHITECTURE_CHANGE_REQUEST.md` será uma evolução incremental, sem recriar o monorepo ou remover módulos existentes. Os detalhes auditados, modelo proposto, impactos e plano de migrations estão em:

- [Auditoria e proposta arquitetural](docs/architecture-audit.md)
- [Autenticação e autorização](docs/authentication-and-authorization.md)
- [Arquitetura multi-channel](docs/multi-channel-architecture.md)
- [Configuração inicial e master](docs/initial-setup.md)
- [Plano de migrations e preservação de dados](docs/migration-plan.md)
- [Modelo de segurança e RLS](docs/security-model.md)
- [Configuração de implantação](docs/deployment.md)

O diagnóstico e o plano de migrations foram documentados em `docs/architecture-audit.md`, `docs/migration-plan.md` e `IMPLEMENTATION_MULTI_CHANNEL.md`. A implementação local da evolução arquitetural está em andamento, com migrations aditivas ainda não aplicadas. A autorização de implementação não inclui deploy, cutover ou operação destrutiva em produção. Consulte `IMPLEMENTATION_PROGRESS.md` para o estado verificável, testes executados e gates operacionais.

## Gerenciamento do ciclo de vida dos canais

O Content Factory deverá permitir o gerenciamento do ciclo de vida dos canais, contemplando as operações de exclusão, arquivamento e restauração.

### Canais ativos

Canais ativos aparecem na listagem principal e podem utilizar normalmente as funcionalidades da plataforma, conforme as permissões do usuário.

### Exclusão de canais

A exclusão somente será permitida quando:

- O canal não possuir nenhuma conta externa conectada.
- O canal não possuir nenhuma atividade ou histórico registrado.

Caso qualquer uma dessas condições não seja atendida, a exclusão deverá ser bloqueada e o sistema deverá orientar o usuário a arquivar o canal.

### Arquivamento

Canais que possuam integrações ou atividades anteriores poderão ser arquivados.

O arquivamento deverá preservar integralmente os dados e históricos, incluindo pautas, roteiros, mídias, vídeos, publicações, métricas e registros de execução.

### Canais arquivados

Deverá existir uma área específica denominada "Canais arquivados", permitindo:

- Consultar os canais arquivados.
- Visualizar seus dados e históricos em modo somente leitura.
- Consultar publicações e métricas anteriores.
- Restaurar um canal, mediante permissão administrativa.

Canais arquivados não poderão receber novas pautas, roteiros, mídias, produções, renderizações ou publicações.

### Restauração

Um canal restaurado deverá retornar à listagem de canais ativos, após validação de suas configurações, permissões e integrações.

### Experiência do usuário

A interface deverá informar claramente quando um canal não puder ser excluído, apresentar o motivo e oferecer o arquivamento como alternativa.
