# Auditoria arquitetural — evolução pós-Sprint 08

**Estado:** diagnóstico e proposta documental; nenhuma alteração no código da aplicação ou no banco foi executada.

## Escopo e método

Foram lidos integralmente `PROJECT_SPEC.md`, `ARCHITECTURE_CHANGE_REQUEST.md`, `README.md`, os documentos de banco e Sprints 02–08, e os READMEs dos workspaces `ai`, `integrations`, `video-engine` e `worker`. Também foram inspecionados os clientes Supabase, autenticação, contexto de conteúdo, componentes de navegação, módulos de domínio e todas as migrations versionadas em `supabase/migrations`.

O diagnóstico descreve o código e as migrations versionadas no repositório. Não houve consulta direta ao schema remoto do Supabase, teste de sessão com usuários reais, execução de testes, alteração de código ou execução de migrations. Antes da implementação, o schema remoto e a configuração Supabase Auth devem ser comparados com o histórico local.

## 1. Diagnóstico da autenticação atual

- `apps/web/src/lib/auth/actions.ts` valida e-mail/senha e chama `supabase.auth.signInWithPassword`. A tela `/login` tem campos de senha; não há login Google da aplicação.
- A senha não é guardada em `profiles`, mas o provider de senha do Supabase Auth mantém credencial/hash em `auth.users`. Portanto, trocar somente a tela não atende ao requisito de login exclusivamente Google nem remove credenciais antigas.
- `proxy.ts` valida a sessão com `auth.getUser()` e redireciona toda rota sem sessão para `/login`. O proxy não verifica convite, status do perfil, membership ou canal.
- A migration inicial cria um trigger `on_auth_user_created` que cria `profiles` a partir de `raw_user_meta_data.full_name`. Não há convite, vínculo obrigatório a identidade Google, bootstrap do master nem seed transacional de workspace/membership.
- O OAuth YouTube/TikTok existente é independente e já usa `state`, cookie e callbacks próprios. Ele não autentica usuários no Content Factory e deve continuar separado do novo login Google.

## 2. Diagnóstico do modelo de usuários e permissões

- `profiles` contém apenas `id`, `display_name` e `created_at`; e-mail, avatar e status não são projetados na tabela.
- `workspace_members` é a única relação de usuário autorizado. Seu enum é `owner | admin | editor | viewer`; não existe `master`, convite pendente nem associação por canal.
- `getContentContext()` em `apps/web/src/lib/domains/content.ts` escolhe a primeira associação ordenada por `created_at` (`limit(1)`). A aplicação não permite selecionar workspace e usa um único `role` de workspace para todos os módulos.
- A UI oculta/mostra ações com base nesse papel global. As policies e RPCs também verificam papel de workspace, não papel de canal.
- O cadastro público não existe na interface, mas isso não substitui uma lista de autorização: qualquer sessão Auth que tenha membership ativo pode usar os dados abrangidos por esse workspace.
- O primeiro usuário/workspace atual foi provisionado fora das migrations. Não há procedure repetível ou atômica de setup.

## 3. Diagnóstico da estrutura multi-channel

- O banco já comporta vários `channels` por workspace e diversos registros têm `channel_id`; isso é uma base reaproveitável, não uma arquitetura de acesso independente.
- Não há `channel_members`, seletor persistente de canal ou contexto de canal no `ContentContext`. `/channels` lista todos os canais do workspace; diversos módulos consultam registros por `workspace_id` e mostram ou filtram canais na própria tela.
- `AdminShell` e `Sidebar` exibem um nome de canal fixo. O `PROJECT_SPEC.md`, a migration de categorias iniciais e valores padrão de localidade também são específicos do primeiro canal.
- `sources` é workspace-scoped, sem `channel_id`; `source_categories` e `topic_sources` validam apenas que os itens pertencem ao mesmo workspace. Assim, fontes e vínculos podem ser compartilhados entre canais do mesmo workspace.
- Várias tabelas descendentes não carregam `channel_id`; relacionamentos compostos conferem workspace, mas nem sempre garantem que pai e filho sejam do mesmo canal. Há pontos específicos a revisar em scripts, cenas, mídia, produções, publicações e métricas.
- O caminho de Storage começa pelo UUID do workspace; as policies verificam membership/role de workspace, não o canal.

## 4. Tabelas e relacionamentos a modificar

| Estrutura | Situação atual | Evolução proposta |
| --- | --- | --- |
| `profiles` | Perfil mínimo vinculado a `auth.users`. | Acrescentar e-mail normalizado/verificado, nome, avatar e status; sincronizar campos de identidade a partir do Auth e impedir autoedição de atributos de autorização. Nunca incluir senha/hash. |
| `workspaces` | Sem estado de setup ou master explícito. | Manter como tenant; acrescentar vínculo/estado administrativo via `workspace_setup` e master único. |
| `workspace_members` | Papel global para todos os dados do workspace. | Preservar durante a transição; limitar o escopo global ao master e encerrar as permissões operacionais globais após migração. |
| `channels` | Genérica em formato, mas com defaults e seeds específicos; administração por papel workspace. | Manter IDs/dados; remover seeds/defaults editoriais e exigir master ou channel admin para gestão do canal. |
| `channel_members` (nova) | Inexistente. | Associar usuário a canal com papel, status, convite, autor e datas; unicidade `(channel_id,user_id)`. |
| `user_invitations`, `invitation_channels` (novas) | Inexistentes. | Guardar e-mail alvo, expiração/estado e canais/papéis aprovados antes do primeiro acesso. |
| `workspace_setup` (nova) | Inexistente. | Estado de bootstrap, master, timestamps e trava/idempotência por workspace. |
| `sources` | Workspace-scoped e sem `channel_id`. | Escopar por canal; fontes legadas usadas em mais de um canal devem ser copiadas por canal e os vínculos remapeados, sem compartilhar implicitamente. |
| `source_categories`, `topic_sources` | FKs garantem apenas workspace. | Adicionar escopo/canal e FKs compostas que impeçam vínculo entre canais. |
| `script_versions`, `script_generation_runs`, `script_scenes`, `scene_media_assets` | Sem `channel_id` próprio; dependem de pais e/ou FKs de workspace. | Adicionar canal diretamente para RLS simples ou provar por FKs/policies de relação que todos os pais pertencem ao mesmo canal. Preferência: coluna + constraints compostas, sem remover as referências atuais. |
| `platform_account_secrets`, `publication_upload_sessions` | Sem canal próprio; channel derivável da conta/publicação. | Manter acesso restrito a service role e reforçar o vínculo composto até o canal. |
| `categories`, `topics`, `research_runs`, `scripts`, `media_assets`, `production_jobs`, `videos`, `platform_accounts`, `publications`, `video_metrics` | Já têm `channel_id`, mas várias policies ainda usam somente `workspace_id`. | Manter IDs e channel IDs; trocar policies e garantir consistência de canal em todos os FKs, RPCs e queries. |
| `audit_logs` (nova, se necessário) | A especificação cita `automation_logs`, mas nenhuma migration cria essa tabela. | Registrar convites, alterações de papel/acesso, setup e administração. Definir escopo workspace/canal e retenção antes da implementação. |

`profiles`, `workspaces` e relações de membership devem continuar separadas de conteúdo. Só duplicar `channel_id` em entidades descendentes quando houver constraint composta correspondente; coluna repetida sem FK não garante isolamento.

## 5. Policies RLS a criar ou corrigir

As migrations habilitam RLS nas tabelas de negócio, e as policies não usam `USING (true)`. O problema não é uma regra anônima irrestrita: é que a unidade de autorização atual é o workspace. Um membro comum consegue ler os dados de todos os canais desse workspace por meio de policies como `private.is_workspace_member(workspace_id)`.

Criar funções privadas com `search_path` fixo e checagens explícitas, por exemplo `is_workspace_master(workspace_id)`, `has_channel_role(channel_id, roles)` e `can_access_channel(channel_id)`. Corrigir policies de:

- `channels`: leitura por master ou membro do canal; escrita por master e channel admin daquele canal, com criação de canal restrita ao master.
- `categories`, `sources`, `source_categories`, `topics`, `topic_sources`, `research_runs`: leitura e administração pelo usuário padrão somente no canal atribuído; validar que todo vínculo relacionado pertence ao mesmo canal.
- `scripts`, `script_versions`, `script_generation_runs`, `script_scenes`: leitura/escrita conforme canal e estado da entidade; manter RPCs transacionais, mas substituir checagem de workspace-role por canal-role.
- `media_assets`, `scene_media_assets` e `storage.objects`: políticas por canal, ação e papel; rever caminho de Storage para conter workspace e canal e validar contra o registro do asset.
- `production_jobs`, `videos`, `publications`, `video_metrics`: leitura e administração pelo usuário padrão no canal atribuído; operações continuam sujeitas às transições editoriais e FKs/constraints bloqueiam referências cruzadas.
- `platform_accounts`: apenas membros do canal autorizado podem ler metadados. `platform_account_secrets` e `publication_upload_sessions` permanecem sem grants para `authenticated`; operações de servidor devem verificar autorização/identidade antes de usar service role.
- `workspace_members`, `workspace_setup`, convites e logs: acesso global restrito ao master. Somente o master cria usuários e atribui um ou mais canais; usuário padrão não administra usuários.
- `profiles`: usuário consulta/edita apenas campos próprios de perfil; master recebe apenas os campos administrativos necessários. E-mail verificado e papel não podem ser definidos pelo browser.

Revisar grants e cada função `SECURITY DEFINER`. Como policies PostgreSQL permissivas são combinadas por OR, policies antigas workspace-wide precisam ser removidas na mesma etapa de cutover; adicionar policies channel-scoped sem removê-las não isola os canais.

## 6. Impactos nos módulos existentes

- **Login/Proxy:** substituir `signInWithPassword` por `signInWithOAuth({ provider: 'google' })`, completar callback PKCE/cookies, validar invitation/status e manter logout/sessão. O callback OAuth precisa ser acessível antes da rota protegida normal.
- **Administração:** criar wizard master, painel global, gestão de canais, usuários/convites e atribuições por canal.
- **Navegação/contexto:** substituir `getContentContext()` por contexto autenticado + workspace + canal selecionado + papel daquele canal; incluir seletor que não seja fonte de autorização.
- **Dashboard, Pesquisa, Fontes, Pautas, Roteiros, Mídia, Produções, Publicações, Analytics e Configurações:** filtros atuais por `workspace_id` devem passar a usar canal; formulários/options só podem listar recursos do canal ativo.
- **Ações, APIs e RPCs:** revalidar ID do canal e membership em toda mutação, incluindo IDs recebidos em FormData, URL ou OAuth `state`.
- **Cron e Worker:** são processos confiáveis com service role e podem percorrer canais, mas devem carregar o canal do registro confiável, conferir relações e nunca tratar `workspace_id` do payload como autorização suficiente.
- **Storage e filas:** novo prefixo por canal e RLS para operações do cliente; payloads devem apontar para job/publication cuja relação de canal é revalidada pelo worker.
- **Configuração por canal:** OAuth social, fontes, categorias e identidade visual permanecem associadas a canal. Login Google usa outro provider/callback/credenciais.

## 7. Estratégia de preservação de dados

1. Fazer backup/snapshot e exportar contagens por workspace/canal antes de qualquer migration remota.
2. Preservar UUIDs de workspaces, canais, profiles, pautas, roteiros, mídias, jobs, publicações e snapshots.
3. Vincular identidade Google verificada ao `auth.users.id` existente sempre que o Supabase suportar o linking sem trocar UID; não associar contas só por texto de e-mail sem confirmação verificável.
4. Selecionar o master com aprovação explícita do proprietário. Nenhum usuário é promovido automaticamente por ser `owner`, primeiro usuário ou mais antigo.
5. Converter os `workspace_members` legados em grants por canal para os canais que eles já podiam acessar; essa concessão inicial deve preservar o acesso atual, mas não se propagar a canais criados posteriormente.
6. Duplicar fonte legada por canal quando usada em mais de um canal; guardar mapa `old_source_id/channel_id -> new_source_id` durante a migração e remapear `source_categories` e `topic_sources`. Fontes sem referência precisam de decisão explícita ou ficam visíveis apenas ao master até serem atribuídas.
7. Manter ciphertext de tokens OAuth e sessões sem descriptografar/recriptografar se a chave não mudar. Preservar IDs de conta e publicação; login Google não é reconexão de YouTube.
8. Preservar arquivos e paths existentes; usar caminho legado temporário ou mover arquivos com tabela de mapeamento e verificação de hash antes de apagar origem.
9. Validar totais, órfãos, duplicações, FKs, métricas e acesso com dois usuários/dois canais antes de declarar o cutover concluído.

## 8. Plano conceitual de migrations

O plano detalhado está em [Plano de migrations](migration-plan.md). Após a auditoria, foram criadas duas migrations locais aditivas para fontes, setup, memberships, RLS, Storage e ciclo de vida. Elas não foram executadas em banco algum. O inventário remoto/backup continua pendente e as migrations precisam ser testadas do zero em banco descartável antes de staging.

## 9. Ordem recomendada de implementação

1. Confirmar schema remoto, configuração do Auth, usuários existentes, canais, memberships, fontes compartilhadas, paths e RLS efetivamente implantados.
2. Aprovar identidade/credencial do master inicial e abordagem para remover credenciais de senha existentes sem perder UIDs.
3. Aprovar o modelo `workspace_setup`, `channel_members`, convites e papéis.
4. Preparar migrations aditivas, backfill auditável, constraints e testes negativos em ambiente de staging.
5. Implementar bootstrap + Google login + callback e authorization gate.
6. Implementar administração de usuários/canais e contexto/seletor de canal.
7. Atualizar RLS, RPCs, Storage, jobs e cada módulo; fazer cutover sem policies antigas permissivas por workspace.
8. Validar migração, sessões, revogação imediata, isolamento e operações de worker/crons; atualizar documentação/deploy.

O trabalho deve ocorrer em uma nova sprint, após aprovação explícita do relatório e do plano de migrations. As Sprints 01–08 não serão refeitas.

## 10. Riscos técnicos e de segurança

- **Hash legado:** desativar login por senha não remove necessariamente hashes existentes no schema Auth. O método suportado de limpeza precisa ser provado em staging; não editar tabelas internas de Auth diretamente. Se não houver remoção suportada preservando UID, será necessário plano de reidentificação e remapeamento de FKs, ou a decisão explícita de que o requisito significa apenas não aceitar mais senhas.
- **Bootstrap público:** primeira visita aberta pode permitir takeover; exige allowlist de e-mail ou segredo de uso único server-side, transação/lock e estado fechado após conclusão.
- **Policies antigas:** qualquer policy permissiva workspace-wide sobrevivente pode anular as novas regras por canal devido à combinação OR do PostgreSQL.
- **Service role:** worker, crons e callbacks usam credencial que bypassa RLS; autorização deve ocorrer antes da operação privilegiada e o worker deve derivar relações do banco.
- **Dados compartilhados:** fontes e vínculos atuais não possuem ownership de canal; duplicação/reconciliação exige mapa, evitando associar silenciosamente ao canal errado.
- **Relações cross-channel:** constraints apenas por workspace deixam montagens inválidas possíveis mesmo com IDs de canais diferentes; revisar cada FK, função SQL e ligação de asset.
- **Storage/cache:** paths por workspace, URLs assinadas e caches sem canal podem vazar dados após o novo modelo; rever paths, TTL, revalidação e chaves de cache.
- **OAuths independentes:** reutilizar client/scopes do YouTube no login aumenta permissões desnecessárias e pode confundir callbacks/tokens.
- **Migração de identidade:** e-mails duplicados, não verificados ou contas já associadas ao Google podem gerar colisões ou perda de autoria/histórico.
- **Lockout operacional:** revogação errada do master pode bloquear todo o workspace; exigir transferência confirmada, auditoria e recuperação por operador autenticado.

## Resultado da auditoria

O banco e os módulos têm uma base multi-workspace e vários registros já carregam `channel_id`, mas a autorização e o contexto da aplicação continuam workspace-wide. A arquitetura atual não atende a isolamento de canais, login Google-only, convites pré-autorizados ou setup master. O plano recomendado é incremental: manter IDs e módulos, adicionar membership/convites/bootstrap, backfill revisado, reforçar integridade e fazer cutover de todas as policies e fluxos no mesmo ciclo aprovado.
