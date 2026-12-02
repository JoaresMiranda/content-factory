# Plano de migrations — evolução multi-channel

**Estado atualizado em 2026-12-02:** as migrations `20261202113000_scope_sources_to_channels.sql` e `20261202120000_multichannel_memberships_and_channel_lifecycle.sql` foram preparadas localmente. Ainda não foram aplicadas nem testadas em PostgreSQL. Este plano continua sendo gate obrigatório antes de staging/produção.

O plano é incremental e mantém IDs e histórico sempre que possível. Aplicar primeiro em cópia de staging representativa do banco remoto. A ordem exata e scripts SQL exigem aprovação posterior e revisão contra o schema remoto atual.

## Fase 0 — inventário e backup

- Comparar schema remoto, versões de migrations aplicadas, grants, policies, funções, triggers, Auth providers e buckets com o repositório.
- Fazer snapshot/backup recuperável e registrar contagens por workspace, canal, entidade, vínculos e arquivos.
- Identificar usuários/UIDs/e-mails verificados, roles legados, fontes compartilhadas, jobs abertos, sessões OAuth e paths de Storage.
- Aprovar explicitamente quem será master e a política para hashes de senha existentes.

## Fase 1 — estruturas aditivas

- Criar enum/tipos de papel/status revisados, `workspace_setup`, `channel_members`, `user_invitations`, `invitation_channels` e log de auditoria, com índices, unicidade e RLS inicialmente fechada.
- Adicionar e-mail verificado/status ao perfil sem aceitar valores de autorização do cliente.
- Adicionar colunas de canal aos dados descendentes onde necessário, inicialmente nullable; criar índices e constraints compostas `NOT VALID` quando suportado.
- Não remover `workspace_members`, colunas, políticas ou dados legados nesta fase.

## Fase 2 — backfill e reconciliação

- Criar estado de setup e master somente após escolha confirmada pelo proprietário.
- Materializar acesso legado em `channel_members` para cada canal que o membro podia acessar no momento da migração; não conceder acesso automático a canais futuros.
- O modelo alvo tem dois tipos: master e padrão. Nunca promover usuários legados automaticamente a master. Os memberships existentes são copiados somente para canais já existentes e passam ao papel padrão, que administra os canais atribuídos; revisar essa mudança de capacidade antes do cutover.
- Para cada fonte utilizada em canais diferentes, criar cópias preservando origem e metadados, gerar mapa por canal e remapear `source_categories` e `topic_sources`.
- Preencher `channel_id` dos descendentes a partir de relações confiáveis; colocar inconsistências em relatório de reconciliação e não adivinhar canal.
- Mapear arquivos e vínculos cross-channel; manter objetos antigos até conferência de hashes e referências.

## Fase 3 — integridade e validação

- Criar chaves únicas necessárias para FKs compostas e validar mesmas relações de canal em todos os pais/filhos.
- Validar constraints, detectar órfãos, referências cruzadas, grants duplicados e registros sem canal.
- Comparar contagens, UUIDs e hashes de arquivos antes/depois. Corrigir exceções via plano auditável; nenhuma linha ambígua é descartada automaticamente.

## Fase 4 — cutover coordenado de autorização

- Implantar funções auxiliares privadas para master, papel de canal e acesso ao canal, com `search_path` fixo, privilégios mínimos e testes negativos.
- Atualizar todas as policies RLS, RPCs e grants. Remover policies workspace-wide na mesma janela; elas se combinam por OR e anulam isolamento se permanecerem.
- Atualizar Storage, URLs assinadas, callbacks OAuth, cron, worker e rotas para validar canal antes de usar service role.
- Deploy da aplicação compatível com as novas estruturas/contexto; ativar Google-only somente após validar o fluxo end-to-end.

## Fase 5 — estabilização e limpeza

- Rodar verificação com usuário sem convite, usuário padrão de um canal, usuário padrão de canais múltiplos e master. Confirmar que usuário padrão não cria canais nem convites e não alcança canais não atribuídos.
- Monitorar erros de autorização, filas paradas, integridade de mídia e reconciliação. Ter rollback documentado e testado.
- Depois do período de observação, remover colunas, policies e tabelas legadas apenas se nenhum código, job ou dado depender delas.

## Controles de rollback

Usar etapas compatíveis e reversíveis: manter os dados legados, não apagar credenciais/objetos no mesmo deploy do cutover e registrar mappings. Definir previamente condição de rollback, dono da decisão e procedimento para voltar aplicação e policies sem ampliar acesso inadvertidamente. Snapshot não substitui teste de restauração.

## Referências

- [Auditoria arquitetural](architecture-audit.md)
- [Arquitetura multi-channel](multi-channel-architecture.md)
- [Modelo de segurança e RLS](security-model.md)
