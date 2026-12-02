# Acompanhamento — arquitetura multi-channel

**Estado geral:** implementação local em andamento; não pronta para produção.  
**Escopo:** arquitetura Google-only, setup do master, convites com canais autorizados, isolamento por canal e ciclo de vida de canal. Nenhuma migration foi aplicada a Supabase remoto; nenhum deploy ou cutover foi feito.

## Etapas

| Etapa | Estado | Evidência e bloqueios |
| --- | --- | --- |
| 1. Preparação e inventário | Concluída localmente | `docs/migration-inventory.md`; schema remoto, usuários reais e backup não foram consultados. |
| 2. Modelo de dados | Implementado em migration, não executado | Novas tabelas de setup, convites, memberships e auditoria; canalização de fontes; constraints compostas. |
| 3. Migração de dados | Preparada, não validada | Backfill de memberships por canal e cópia lógica de fontes. Precisa rodar e conferir contagens/exceções em banco descartável. |
| 4. Login Google e master | Código preparado | Login/callback, allowlist `BOOTSTRAP_MASTER_EMAIL` e RPC de bootstrap. Provider Google e valores de deploy dependem da configuração do proprietário. |
| 5. Usuários e canais | Parcialmente implementada | Seleção de canal, convite com hash e tela de gestão. Falta validar ponta a ponta no Supabase. |
| 6. Ciclo de vida dos canais | Código/migration preparados | Arquivar, restaurar, bloquear exclusão com atividade e listar arquivados. Faltam testes SQL e integração visual. |
| 7. Segurança e RLS | Preparada, não validada | Policies e triggers por canal estão na migration; RLS real, RPCs e concorrência requerem PostgreSQL/Supabase ativo. |
| 8. Módulos e worker | Parcialmente adaptados | Dashboard, produções, fontes, pesquisa, mídia, configurações e worker receberam escopo por canal; auditoria restante de todas as queries/RPCs é necessária. |
| 9. Testes e validação | Aplicação passou; banco pendente | Typecheck, lint, testes existentes e build passaram. Sem testes novos de RLS/ciclo de vida porque não há banco local ativo. |
| 10. Documentação | Atualizada parcialmente | Banco, autenticação, deploy, inventário, arquitetura e rollback registram estado e riscos. |

## Migrations locais criadas

- `supabase/migrations/20261202113000_scope_sources_to_channels.sql`: adiciona `channel_id` a fontes e vínculos; duplica fontes por canal e mantém órfãs para revisão.
- `supabase/migrations/20261202120000_multichannel_memberships_and_channel_lifecycle.sql`: setup/master, convite, memberships, auditoria, status de canal, integridade, RLS/Storage, bloqueios de escrita arquivada e RPCs de ciclo de vida e autorização.

## Alterações de aplicação

- Login Google-only na interface, callback Supabase e gate de identidade Google.
- Bootstrap inicial protegido por e-mail configurado em servidor e service role.
- Seleção explícita do canal e seletor no shell.
- Convites de uso único com token aleatório; somente o hash é armazenado; a identidade Google precisa corresponder ao e-mail.
- Dashboard e listagens de produção com filtro de canal.
- Página de canais arquivados e remoção centralizada por RPC com bloqueio por integração/histórico.
- Worker verifica estado ativo antes de renderizar/publicar e armazena render em prefixo workspace/canal.

## Verificações executadas

- `npm run typecheck`: passou nos sete workspaces.
- `npm run lint`: passou nos sete workspaces.
- `npm test`: passou: shared 12 testes, integrations 7 testes e video-engine 1 teste (20 no total).
- `npm run build`: passou; Next.js gerou as rotas, incluindo `/invite`, `/users` e `/channels/archived`; worker compilou.
- Supabase local não validado: o comando `docker info` falhou porque o daemon não está ativo; Supabase CLI não está disponível neste checkout.
- Não executado: migrations remotas, leitura de schema remoto, alteração de Auth provider, deploy, cron/worker de produção ou cutover.

## Pendências e gates

1. Iniciar Docker e instalar/configurar Supabase CLI; criar banco local descartável e aplicar todas as migrations do zero.
2. Corrigir qualquer erro SQL e adicionar testes reais de políticas, isolamento entre dois canais, arquivamento/restauração, exclusão bloqueada, convite, concorrência, Storage e worker.
3. Conferir todas as Server Actions, APIs, RPCs, crons e consultas de cada módulo para garantir canal e status ativo.
4. Confirmar no Supabase remoto o conjunto de policies e grants; a migration aborta diante de policy desconhecida.
5. Confirmar backup restaurável, e-mail master, provider Google/redirects e credenciais por ambiente.
6. Só após aprovação operacional: staging, validação de restore, rollout coordenado e eventual cutover.

`docs/rollback-plan.md` registra as salvaguardas. Não aplicar as migrations a produção com o estado atual.
