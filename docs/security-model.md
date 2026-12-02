# Modelo de segurança e RLS — proposta

**Estado:** modelo implementado em código e migrations locais pendentes de validação no banco. As regras descrevem a configuração esperada após aplicar as migrations; produção ainda não mudou.

## Princípios

1. Negar por padrão: sessão autenticada não implica acesso ao workspace nem a qualquer canal.
2. Master tem privilégio workspace; demais papéis são limitados ao canal explicitamente atribuído.
3. Checar autorização no banco (RLS/RPC) e na camada de servidor. UI não é barreira de segurança.
4. Service role ignora RLS; qualquer fluxo que a use exige validação própria e payloads não confiáveis não definem escopo.
5. Proteger segredos e campos de autorização contra leitura/escrita pelo browser.

## Matriz de acesso proposta

| Recurso | Master | Usuário padrão atribuído | Sem membership |
| --- | --- | --- | --- |
| Setup e gestão global do workspace | administrar | sem acesso | negar |
| Criar/remover canais | administrar | sem acesso | negar |
| Dados do canal atribuído | administrar todos | administrar o canal | negar |
| Criar usuários e atribuir canais | administrar | sem acesso | negar |
| Alterar canais, revogar convite ou remover acesso | administrar | sem acesso | negar |
| Segredos OAuth e sessões de upload | via fluxo de servidor validado | via fluxo validado e escopado | negar |

Formalizar permissões de cada transição de estado durante a implementação. RLS não substitui regras de negócio de aprovação/publicação.

## RLS e integridade

Helpers em schema não exposto devem usar `SECURITY DEFINER` somente se necessário, `search_path` fixo, `EXECUTE` restrito e sem recursão de policy. Funções avaliam `auth.uid()` e consultam membership ativo. Para linhas com canal, exigir workspace consistente e membership no `channel_id`; políticas de escrita validam também papel e estado.

Revisar cada tabela pública, view, função RPC, sequence, bucket e policy existente. Remover policies workspace-wide antigas durante o cutover: em PostgreSQL, policies permissivas são combinadas com OR. Aplicar RLS a tabelas novas, revisar `FORCE ROW LEVEL SECURITY` quando adequado e grants explícitos mínimos.

Dados de `profiles`: leitura própria e campos de perfil editáveis somente; e-mail verificado, status, papel e convites controlados pelo servidor. `workspace_setup`/convites/logs ficam restritos. Segredos de conta social e sessões permanecem sem grant para `authenticated`, com acesso de servidor apenas após autorização.

## Storage, worker e operações privilegiadas

O caminho de Storage deve incluir workspace e canal. Policies de `storage.objects` validam a associação do usuário ao canal e o registro `media_assets`; não basta validar o primeiro segmento workspace. URLs assinadas são temporárias, emitidas após checagem no servidor e nunca persistidas em cache compartilhado sem chave de usuário/canal.

Worker, cron, OAuth callback e administração podem precisar de service role. Antes de qualquer leitura/mutação privilegiada, o servidor autentica o usuário ou valida que se trata de tarefa interna confiável, obtém o canal do registro no banco, confirma relações e registra ações sensíveis. Não confiar em `workspace_id`, `channel_id`, URL de objeto ou role recebidos do browser/queue.

## Verificações obrigatórias antes do cutover

- Testes negativos cross-channel em SELECT, INSERT, UPDATE, DELETE, RPC e Storage.
- Revogação de membership efetiva em nova solicitação, sem depender de esconder controles.
- Nenhuma policy `USING (true)` nem policy antiga por workspace que amplie acesso.
- Usuário Auth sem convite não alcança dados; usuário padrão de canal A não alcança B nem pode criar usuários/canais.
- Auditoria de todas as funções `SECURITY DEFINER`, grants e endpoints que usam service role.

## Gerenciamento de usuários

As ações da tela `/users` são exclusivas do master. A transferência de master atualiza a linha única de `workspace_setup` dentro de transação serializada e registra o novo master e canais mantidos pelo master anterior. A remoção suspende os memberships no workspace e revoga convites pendentes, sem excluir a identidade Auth global. As RPCs `update_workspace_user_channels`, `transfer_workspace_master`, `remove_workspace_user` e `revoke_workspace_invitation` exigem `service_role`, validam o master ativo no próprio banco e gravam `audit_logs`.

## Referências

- [Auditoria arquitetural](architecture-audit.md)
- [Autenticação e autorização](authentication-and-authorization.md)
- [Plano de migrations](migration-plan.md)
