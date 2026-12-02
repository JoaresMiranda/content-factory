# Autenticação e autorização — arquitetura proposta

**Estado:** código preparado localmente; as migrations não foram aplicadas e a configuração do provider Google não foi verificada no Supabase remoto.

## Identidade e login

O Content Factory usará Supabase Auth com Google como único método de login interativo. A sessão identifica a pessoa; autorização vem de dados próprios do Content Factory (`profiles`, setup e memberships), nunca de metadados enviados livremente pelo navegador. O callback do login deve validar `state`/PKCE, trocar o código pela sessão e carregar a autorização antes de liberar telas protegidas.

O OAuth usado para autenticar no produto é separado das conexões YouTube/TikTok. O login deve pedir somente os scopes de identidade necessários (`openid`, `email`, `profile`); as integrações de canal mantêm seus próprios client IDs, scopes, tokens, callbacks e controles de reconexão. Não reutilizar refresh token ou credenciais do YouTube como sessão do Content Factory.

Não existe campo de senha no perfil da aplicação. O provider de senha deve deixar de aceitar novos logins quando o fluxo Google for validado. Isso não equivale a apagar hashes legados em `auth.users`; validar em staging qual procedimento suportado pelo Supabase preserva os UIDs. Não alterar tabelas internas de Auth diretamente.

## Modelo de autorização

- `workspace` é o tenant e contém os canais.
- `master` administra o workspace, cria canais e distribui convites/acessos. Deve existir exatamente um master ativo por workspace, com transferência explícita e auditada.
- `channel_members` concede a cada usuário acesso somente aos canais atribuídos.
- `channel_admin` administra usuários e configuração dos próprios canais; não pode criar/promover master nem acessar outros canais.
- `editor` executa operações editoriais autorizadas no canal.
- `viewer` lê dados permitidos do canal.
- Usuário autenticado sem convite aceito, perfil ativo e membership do canal não acessa dados daquele canal.

Os papéis são validados no servidor e no banco. O código local adiciona o contexto do canal e restringe convites ao conjunto de canais autorizados. A migration troca as políticas e inclui bloqueios para operações em canais arquivados. A validação de RLS e RPC ainda depende de um banco local/ambiente de staging; não trate essa camada como verificada até o teste real.

## Convites

O convite contém e-mail normalizado, expiração, estado e as atribuições de canal/papel aprovadas. No primeiro login Google, comparar o e-mail verificado da identidade com o convite, consumir o convite atomicamente e criar os memberships previstos. Conta sem convite não vira membro por existir no Supabase Auth. Para convite por link/e-mail, preferir fluxo Google mais registro próprio de convite; não usar uma API que force criação de senha sem validar o comportamento desejado.

O fluxo local gera token aleatório, armazena somente SHA-256 e consome o convite por RPC de service role após login Google verificado. Convites aceitos são de uso único e expiram em sete dias. O comportamento ainda requer teste integrado em staging, inclusive revogação e identidade conflitante.

## Contexto de requisição

O contexto autenticado deve resolver `user_id`, workspace autorizado, canal selecionado e papel nesse canal. Seleção de canal no cliente nunca autoriza: o servidor confere membership para cada solicitação e IDs relacionados. Queries, caches e opções de formulário sempre incluem canal. A lista de canais disponíveis é derivada do membership; master pode consultar todos os canais do workspace.

## Referências

- [Auditoria arquitetural](architecture-audit.md)
- [Modelo de segurança e RLS](security-model.md)
- [Configuração inicial e master](initial-setup.md)
- [Plano de migrations](migration-plan.md)
- Supabase: [Login Google](https://supabase.com/docs/guides/auth/social-login/auth-google)
