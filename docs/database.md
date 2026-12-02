# Banco de dados — estrutura do Content Factory

> **Estado:** as migrations multi-channel até `20261202150000` foram aplicadas ao Supabase remoto e alinhadas localmente conforme o histórico operacional abaixo. A migration de administração de usuários `20261202160000_workspace_user_management.sql` é nova e ainda precisa ser aplicada antes de publicar os controles correspondentes.

O schema Supabase permanece multi-workspace. As migrations existentes criam as estruturas abaixo com `workspace_id`, RLS, UUIDs e timestamps:

- `categories`: categorias editoriais pertencentes a canal e workspace.
- `sources`: fontes manuais, com enum `source_type`, URL única no workspace e acesso opcional.
- `source_categories`: vínculo N:N entre fontes e categorias.
- `topics`: pautas com canal, categoria opcional, contexto, referência, status, notas e dados de decisão.
- `topic_sources`: vínculo N:N entre pautas e fontes.

O modelo alvo separa autorização por canal via `channel_members`, identifica um master por `workspace_setup`, armazena convites com hash de token e audita operações administrativas. Fontes passam a ser canalizadas; relações compostas reforçam que pai e filho pertençam ao mesmo canal. A execução local do backfill ainda aguarda PostgreSQL/Supabase disponível.

Chaves estrangeiras compostas impedem vincular canais, categorias, fontes ou pautas de workspaces diferentes; a categoria de uma pauta também precisa pertencer ao canal selecionado. Índices cobrem workspace/status, canal/categoria, fontes ativas e pesquisa textual por título. O campo `updated_at` é atualizado por trigger.

## Autorização

O modelo alvo possui dois tipos de usuário: master e padrão. Master cria canais e usuários, escolhe os canais atribuídos e administra todos os canais. Usuário padrão recebe `channel_admin` somente nos canais concedidos e administra esses canais, sem criar canais ou usuários. Uma conta autenticada sem vínculo não acessa dados. As policies channel-scoped substituem as regras workspace-wide durante o cutover autorizado; até então, o banco remoto continua com a autorização antiga descrita no histórico das migrations seguintes.

## Estados da pauta

`draft` (Rascunho), `pending_approval` (Aguardando aprovação), `approved`, `rejected` e `archived`. Aprovação/rejeição só ocorre enquanto a pauta aguarda aprovação. Decisões registram `decision_by` e `decision_at`; rejeição também exige `rejection_reason`. Arquivamento solicita confirmação na interface.

## Migration

`supabase/migrations/20261124192316_sprint_02_channel_sources_topics.sql` ampliou `channels`, criou estruturas, triggers, índices e policies, e inseriu as oito categorias iniciais do canal de slug `mergulho-curioso` de forma idempotente. `supabase/migrations/20261125175050_sprint_02_restrict_channel_management_to_admins.sql` alinhou a policy anterior de canais à regra de owner/admin. Ambas foram aplicadas e conferidas com `list_migrations`.

A migration `supabase/migrations/20261125180142_sprint_03_research.sql` cria `research_runs` com RLS por workspace, leitura para membros e escrita de owner/admin/editor. Também acrescenta score editorial, justificativa, evidências e referência à execução de pesquisa em `topics`. O vínculo composto impede cruzar workspaces. A migration foi aplicada ao projeto remoto; `packages/database/src/types.ts` foi regenerado a partir do schema resultante.

A migration `supabase/migrations/20261125183809_sprint_04_scripts.sql` cria `scripts`, `script_versions`, `script_scenes` e `script_generation_runs`, com vínculos compostos de workspace e políticas de leitura para membros. Escritas são executadas por RPCs autorizadas por role e workspace; clientes autenticados não recebem grant de escrita direta nestas tabelas. `begin_script_generation` bloqueia execuções simultâneas por pauta; `create_script_version` cria de forma atômica a versão imutável e suas cenas; `decide_script_version` controla transições e grava a decisão editorial.

A migration `supabase/migrations/20261125185157_sprint_05_media_and_voice.sql` adiciona `media_assets` com canal, tipo, caminho de Storage, MIME, tamanho e metadados obrigatórios de origem, licença e autoria. `scene_media_assets` permite um asset visual substituível por cena, com chave estrangeira composta de workspace. O bucket `content-factory-media` é privado, limita uploads a 50 MB e restringe MIME a imagens, vídeo e áudio MP3. Policies de `storage.objects` limitam leitura a membros e gravação a owner/admin/editor pelo primeiro segmento UUID do caminho. As cenas passam a guardar a voz, velocidade entre 0,7 e 1,2 e referência ao áudio gerado.

A migration `supabase/migrations/20261125185304_sprint_05_voice_generation_rpc.sql` adiciona uma reserva de geração por cena e três RPCs restritas a authenticated. Só cenas de versões aprovadas podem iniciar síntese; a conclusão valida workspace, canal, autoria da reserva e tipo do asset. As cenas seguem sem grants de escrita direta, preservando conteúdo imutável do roteiro. Tipos TypeScript foram regenerados depois das migrations remotas.

A migration `supabase/migrations/20261125191828_sprint_06_video_production.sql` instala PGMQ e cria `research_jobs`, `render_jobs` e `publish_jobs`. Nesta sprint só `render_jobs` tem consumidor. `production_jobs` controla a fila, tentativas (até três) e erros; `videos` registra o arquivo privado 1080×1920 e o estado de aprovação. RLS permite leitura apenas a membros do workspace e não há escrita direta por authenticated.

`start_video_production` exige owner/admin/editor, roteiro aprovado e versão mais recente, e verifica áudio e visual em cada cena antes de enfileirar. Os RPCs de claim, heartbeat, conclusão e falha são concedidos somente a `service_role`; a fila não é exposta à API do browser. `decide_video` registra aprovação, rejeição ou solicitação de ajustes, exigindo motivo nas duas últimas opções. Aprovar não publica o vídeo.

Os renders e miniaturas usam o bucket privado `content-factory-media`, sob `<workspace UUID>/renders/<job UUID>/`. As policies de Storage existentes restringem acesso ao workspace. Os links de reprodução são assinados por uma hora; o MP4 precisa respeitar o limite de 50 MB.

As migrations `20261125193709_sprint_07_youtube_publications.sql` e `20261125194410_sprint_07_publication_sessions.sql` adicionam `platform_accounts`, `platform_account_secrets`, `publications` e `publication_upload_sessions`. Metadados e publicações usam RLS por workspace. As tabelas de tokens e sessões também têm RLS, mas não concedem grants a `authenticated`; somente `service_role` lê ou altera os ciphertexts.

`start_youtube_publication` aceita vídeos aprovados e contas conectadas do mesmo canal/workspace, e envia uma mensagem idempotente à PGMQ. Os RPCs de upload, sessão e retentativa ficam restritos a `service_role`. `disconnect_platform_account` valida owner/admin/editor, remove os tokens locais e registra a desconexão. As migrations foram conferidas no Supabase e os tipos foram regenerados.

As migrations `20261125212622_sprint_08_analytics.sql` e `20261125212917_sprint_08_analytics_fk_indexes.sql` criam `video_metrics`, snapshots diários dos números por publicação. RLS e escrita seguem o modelo legado até o cutover coordenado descrito pelas migrations multi-channel abaixo.

## Evolução multi-channel aplicada

`20261202113000_scope_sources_to_channels.sql` duplica fontes compartilhadas por canal e remapeia referências; fontes sem relação que permita inferir o canal permanecem sem canal, preservadas para revisão pelo master.

`20261202120000_multichannel_memberships_and_channel_lifecycle.sql` cria estado de setup/master, `channel_members`, convites, auditoria, estados active/archived, constraints compostas, políticas RLS/Storage, triggers de bloqueio e RPCs de arquivar/restaurar/excluir canal vazio. Também altera RPCs de geração/produção para validar o papel do canal. As policies legadas são removidas somente quando o conjunto esperado é identificado; policy desconhecida faz a migration abortar.

`20261202130000_grant_service_role_multichannel_access.sql` concede ao `service_role` as permissões SQL explícitas usadas pelos fluxos server-side de setup, convites e auditoria. `20261202140000_grant_service_role_bootstrap_writes.sql` permite somente a leitura/criação do workspace inicial e a atualização dos campos de nome do perfil pelo servidor. `20261202150000_grant_service_role_profile_lookup.sql` libera apenas a coluna `profiles.id` ao serviço para filtrar essa atualização; demais dados do perfil continuam sem SELECT para `service_role`. `anon` não recebe acesso a `workspace_setup`; a leitura por `authenticated` continua restrita pela policy `workspace_setup_read_master`.

`20261202160000_workspace_user_management.sql` adiciona RPCs server-only para atualizar canais de usuários padrão, transferir o Master, suspender o acesso ao workspace e revogar convites. A transferência mantém exatamente um Master e registra a operação em `audit_logs`. A remoção é limitada ao workspace: suspende memberships e preserva a identidade Auth e o histórico. A migration libera ao `service_role` somente as colunas de perfil e memberships necessárias para a listagem administrativa. Esta migration ainda não foi aplicada ao banco remoto.

Não execute `db reset` em produção. O Supabase CLI está instalado e autenticado. A URL de Session Pooler Supabase (IPv4) é necessária para acessar o banco nesta rede.

O histórico remoto registra a migration de scripts como `20261125183809`. O schema remoto contém as tabelas, funções e policies públicas esperadas dessa migration; o arquivo local foi renomeado para alinhar com a versão registrada no Supabase, sem reaplicar ou alterar schema remoto.

Validação local em 2026-12-02: `supabase db reset` aplicou as 18 migrations existentes em um banco limpo; a primeira execução encontrou uma referência a `user_invitations` antes da criação da tabela. A função `accept_user_invitation` foi movida para depois das tabelas que utiliza, e a reaplicação local passou. A consulta remota confirmou `service_role` com SELECT em `workspace_setup` e `anon` sem SELECT. Lint, typecheck, testes existentes e build do monorepo passaram antes das migrations corretivas subsequentes.

Aplicação remota em 2026-12-02: as migrations multi-channel e `20261202130000` estão aplicadas e alinhadas. Os logs do Postgres identificaram `permission denied for table profiles`; a causa era a ausência de SELECT da coluna usada no filtro PostgREST. `20261202140000` concede criação do workspace e UPDATE limitado do nome; `20261202150000` libera SELECT apenas em `profiles.id`. O histórico do Supabase CLI confirmou as 20 migrations locais/remotas alinhadas. A consulta de privilégios confirmou que `service_role` lê `profiles.id` mas não `profiles.email`, e `anon` não lê `profiles.id`. O bootstrap foi concluído em produção; uma consulta read-only confirmou setup marcado como concluído e membership owner para o master. A tela de produção avançou para a seleção de canais.

O tratamento de erros de bootstrap no código foi atualizado para informar qual etapa falhou, em vez de afirmar incorretamente que as migrations multi-channel estão indisponíveis. Essa mudança está no workspace e requer commit/deploy para aparecer caso uma falha futura ocorra.

Veja [plano de rollback](rollback-plan.md) para diagnóstico e recuperação de produção.
