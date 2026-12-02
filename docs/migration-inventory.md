# Inventário para a implementação multi-channel

**Atualizado em:** 2026-12-02  
**Ambiente auditado:** checkout local e migrations versionadas. O schema remoto não foi consultado; nenhum backup remoto foi confirmado e nenhum comando de escrita remota foi executado.

## Estado do repositório

- Monorepo npm workspaces/Turborepo; Next.js App Router em `apps/web`, processo Node/Docker em `apps/worker` e pacotes compartilhados `ai`, `database`, `integrations`, `shared` e `video-engine`.
- Aplicação usa Supabase SSR/browser clients. Pacotes Supabase já instalados; nenhuma dependência adicional é necessária para começar o modelo de dados.
- Migrations locais existentes: fundação workspace/channel e ajustes das Sprints 02–08 em `supabase/migrations`. As migrations incluem RPCs, policies, filas PGMQ, Storage e integração OAuth social.
- Testes existentes em `packages/shared`, `packages/integrations` e `packages/video-engine`; não foram encontrados testes de autorização/integração da aplicação web ou RLS.

## Autenticação e administração atuais

- A implementação local agora usa login Google em `/login`, callback PKCE do Supabase e proxy que exige identidade Google nas rotas protegidas.
- `getContentContext()` resolve canais visíveis, master, membership e seleção em cookie HTTP-only.
- Foram adicionados bootstrap inicial, convites Google com hash de token, tela de seleção e tela de usuários.
- A tela de usuários também oferece edição de canais, transferência auditada do Master, revogação de convites e remoção de acesso por workspace. As RPCs correspondentes estão na migration `20261202160000_workspace_user_management.sql` e precisam ser aplicadas no Supabase antes do deploy que usa esses controles.
- Não confundir o código local com o serviço remoto: as migrations estão pendentes e o provider Google/variáveis de produção ainda não foram conferidos.

## Entidades e políticas atuais

As migrations criam `workspaces`, `profiles`, `workspace_members`, `channels`, `categories`, `sources`, `source_categories`, `topics`, `topic_sources`, `research_runs`, `scripts`, `script_versions`, `script_generation_runs`, `script_scenes`, `media_assets`, `scene_media_assets`, `production_jobs`, `videos`, `platform_accounts`, `platform_account_secrets`, `publications`, `publication_upload_sessions` e `video_metrics`. PGMQ contém `research_jobs`, `render_jobs` e `publish_jobs`. `automation_logs` é mencionado na especificação, mas não foi encontrado nas migrations examinadas.

RLS está configurado nas tabelas de negócio, porém políticas de leitura e algumas escritas autorizam membros pelo workspace inteiro. Helpers existentes são `private.is_workspace_member` e `private.has_workspace_role`. Há funções `SECURITY DEFINER` para geração/aprovação de roteiro, voz, produção/publicação e desconexão social. Segredos OAuth e sessões de upload têm grants restritos a service role. Storage está privado, mas o prefixo e policies atuais usam workspace, não canal.

## Escopo por canal e dependências

`channel_id` direto existe em canais (PK), categorias, pautas, pesquisas, scripts, assets, jobs, vídeos, contas sociais, publicações e métricas. Fontes não têm canal próprio. `source_categories` e `topic_sources` não impõem que os dois lados sejam do mesmo canal. Versões, cenas, runs de geração, ligações de mídia, tokens e sessões dependem de pais; constraints atuais nem sempre garantem igualdade do canal entre pais e filhos.

Pontos de entrada a adaptar incluem páginas e Server Actions de todos os módulos, Route Handlers em `apps/web/src/app/api`, endpoints cron, `apps/worker/src/index.ts`, RPCs das migrations e policies de `storage.objects`. Filtragem somente de interface não é suficiente.

## Dados remotos e preservação

Não foram consultados usuários de `auth.users`, memberships, dados reais, identidades Google, credenciais legadas, contagens ou arquivos do Storage remoto. Não foi exposto nem impresso conteúdo de `.env.local`. As migrations ainda não foram executadas localmente: o daemon Docker está indisponível e Supabase CLI não está instalada. Antes do cutover, o operador deve confirmar schema/policies remotas, snapshot restaurável, redirects OAuth, e-mail permitido para `BOOTSTRAP_MASTER_EMAIL` e credenciais existentes.

Preservação proposta: IDs e histórico ficam; canais legados inativos são marcados como arquivados com motivo de migração e sem inventar ator; memberships legadas são copiadas para grants de canal limitados aos canais existentes; nenhum master é selecionado automaticamente; fontes usadas em vários canais são copiadas logicamente com remapeamento de vínculos; fontes sem associação inferível ficam sem canal para revisão, sem descarte ou atribuição arbitrária; Storage e ciphertexts não são removidos.

## Riscos e rollback

- Policies permissivas antigas combinadas por OR anulam novas policies restritas; o cutover precisa trocar todas as policies afetadas em conjunto.
- O modelo aprovado passa a ter apenas master e usuário padrão (administrador dos canais atribuídos). O backfill não promove ninguém a master; memberships antigos, inclusive roles legadas de leitura, passam a ser usuários padrão nos canais existentes. Isso amplia capacidade de escrita para antigos viewers e exige validar a lista de usuários/canais antes do cutover.
- Constraints cross-channel podem expor dados inconsistentes preexistentes; devem ser adicionadas após relatório de exceções e validação.
- O bootstrap só será confiável com e-mail configurado no servidor e identidade Google verificada.
- O worker e rotas administrativas usam service role e exigem validação de canal explícita.
- Rollback: manter tabelas e vínculos legados, fazer deploy aditivo inicialmente, guardar mapeamentos e snapshot, reverter aplicação antes de retirar colunas/policies. Não executar cutover/remoção definitiva sem backup confirmado e autorização operacional.

## Validações necessárias antes de produção

1. Comparar schema remoto e histórico de migrations aplicadas.
2. Gerar backup e confirmar teste de restauração.
3. Resolver relatório de fontes/relacionamentos sem canal inequívoco.
4. Definir e-mail do master e credenciais Google por ambiente.
5. Executar testes de RLS, APIs, Storage, worker e ciclo de vida em staging com dois canais e usuários distintos.
