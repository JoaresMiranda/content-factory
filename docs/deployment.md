# Configuração de implantação — arquitetura alvo

**Estado:** orientação operacional para código multi-channel preparado localmente. As migrations ainda não foram aplicadas a nenhum banco.

## Supabase Auth com Google

Configurar Google como provider no projeto Supabase Auth, com OAuth Client ID/Secret do fluxo de login e callback Supabase mostrado pelo painel do projeto. Configurar URLs de retorno permitidas para os ambientes web e domínio de produção. O callback de login do produto é distinto de `/api/oauth/youtube/callback` e do callback de outras integrações sociais. Solicitar somente scopes de identidade e validar o domínio/URLs autorizados.

No Supabase Auth > URL Configuration, usar como Site URL o domínio de produção estável (por exemplo, `https://content-factory-teal.vercel.app`) e adicionar `https://content-factory-teal.vercel.app/auth/callback` à lista Redirect URLs. Adicionar `http://localhost:3000/auth/callback` somente para desenvolvimento local. No Vercel, definir `NEXT_PUBLIC_SITE_URL` com a mesma origem na Production e fazer novo deploy. O callback `/auth/callback` é da aplicação; o callback OAuth mostrado nas configurações do provider Google é a URL Supabase `/auth/v1/callback`.

Antes de desligar senha em produção, validar em staging login, callback PKCE, renovação de sessão, logout, convite, e-mail Google verificado, conta existente e recuperação do master. Confirmar procedimento suportado para credenciais antigas sem alterar diretamente o schema interno de Auth.

## Segredos e ambientes

Manter segredos de login Google e integrações sociais no ambiente server-side do provedor e no Supabase conforme o fluxo usado. Chaves `service_role`, client secrets, segredo de bootstrap e chaves de criptografia nunca recebem prefixo `NEXT_PUBLIC_`. `NEXT_PUBLIC_SITE_URL` é uma origem pública, mas precisa coincidir com o domínio de produção fixo. Separar credenciais e URLs de development, preview, staging e production; não copiar tokens de canal entre ambientes.

Variáveis novas de bootstrap, se aprovadas, devem ter nome documentado no `.env.example` apenas como chave/descrição, nunca com valor. Rotacionar/inutilizar segredo após concluir o primeiro setup. Callback YouTube continua usando sua própria configuração e escopos.

## Sequência de deploy

1. Conferir schema remoto, redirects e providers.
2. Aplicar migrations aprovadas em staging e testar restore/backfill/RLS.
3. Configurar variáveis e URLs do ambiente de preview/staging.
4. Fazer deploy compatível e validar login, convites, canal, APIs, Storage, worker e crons.
5. Executar cutover de produção na janela definida, com snapshot, monitoramento e rollback disponíveis.
6. Confirmar que redirects de produção não apontam para preview e que callback YouTube segue separado.

Não aplicar as migrations de produção nem executar cutover neste trabalho. Primeiro validar em banco local ou staging com backup restaurável e confirmar que as policies remotas correspondem ao histórico versionado. A validação das migrations em banco ainda está pendente.

## Referências

- [Autenticação e autorização](authentication-and-authorization.md)
- [Configuração inicial e master](initial-setup.md)
- [Plano de migrations](migration-plan.md)
- [Documentação de deploy atual](sprint-08.md)
