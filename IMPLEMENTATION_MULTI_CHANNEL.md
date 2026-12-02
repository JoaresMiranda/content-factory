# IMPLEMENTATION PLAN — CONTENT FACTORY

## Migração para autenticação Google, arquitetura multi-channel e autorização por canal

**Tipo:** Implementação arquitetural completa  
**Prioridade:** Crítica  
**Status:** Autorizada para implementação  
**Projeto:** Content Factory

---

# 1. CONTEXTO E OBJETIVO

O Content Factory já possui as sprints funcionais implementadas.

Foi realizada uma auditoria arquitetural que identificou problemas na autenticação, no controle de permissões e no isolamento dos dados entre canais.

O objetivo desta implementação é corrigir integralmente esses pontos, transformando o Content Factory em uma plataforma genérica, multiusuário e multicanal.

O sistema deverá permitir que:

1. O acesso seja realizado exclusivamente por Google OAuth.
2. Uma instalação possua um usuário master responsável pela administração global.
3. O master possa criar e administrar múltiplos canais.
4. Cada canal possua seus próprios dados, configurações e integrações.
5. Usuários possam receber acesso a um ou vários canais.
6. Cada usuário tenha um papel específico em cada canal.
7. Nenhum usuário consiga consultar ou modificar dados de canais aos quais não possui acesso.
8. Os módulos existentes continuem funcionando após a migração.

## Documentos de referência

Leia integralmente:

- `PROJECT_SPEC.md`
- `ARCHITECTURE_CHANGE_REQUEST.md`
- `IMPLEMENTATION_MULTI_CHANNEL.md`
- Documentação técnica existente.
- Migrations existentes.
- README e documentação de implantação.

Considere o diagnóstico arquitetural fornecido como referência obrigatória.

Não recrie o projeto do zero.

Não descarte funcionalidades existentes.

Não substitua decisões arquiteturais válidas sem justificativa técnica.

---

# 2. PRINCÍPIOS OBRIGATÓRIOS

Toda a implementação deverá respeitar estes princípios:

- Google OAuth como único método de autenticação da aplicação.
- Supabase Auth como provedor de identidade.
- Usuário global, com permissões específicas por canal.
- Master com administração global.
- Dados editoriais isolados por canal.
- RLS como camada efetiva de autorização.
- Validação de permissões no backend.
- Nenhuma confiança exclusiva no frontend.
- Nenhuma política RLS genérica e permissiva.
- Preservação dos dados existentes.
- Migrations versionadas e reversíveis sempre que possível.
- Operações administrativas registradas em auditoria.
- Credenciais protegidas e nunca expostas ao cliente.

O projeto deverá continuar utilizando a stack já estabelecida.

Não introduzir tecnologias novas sem necessidade comprovada.

---

# 3. ETAPA 1 — PREPARAÇÃO E INVENTÁRIO

Antes de alterar o sistema:

## 3.1. Inspecionar a aplicação

Identifique:

- Estrutura do monorepo.
- Aplicação Next.js.
- Worker.
- Pacotes compartilhados.
- Serviços de autenticação.
- Middleware e proxy.
- APIs.
- Server Actions.
- RPCs.
- Cron jobs.
- Integrações externas.
- Testes existentes.

## 3.2. Inspecionar o banco

Identifique:

- Tabelas.
- Colunas.
- Chaves estrangeiras.
- Índices.
- Constraints.
- Triggers.
- Functions.
- Policies RLS.
- Grants.
- Views.
- Materialized views.
- Relacionamentos com workspace e channel.
- Funções SECURITY DEFINER.

Não considere que a estrutura local representa necessariamente o banco remoto.

Compare migrations locais e schema remoto, quando houver acesso autorizado.

## 3.3. Inspecionar usuários

Identifique:

- Usuários cadastrados no Supabase Auth.
- Usuários em profiles.
- Associações em workspace_members.
- Canais existentes.
- Relação entre usuários, workspaces e canais.
- Identidades Google já vinculadas.
- Credenciais legadas de e-mail e senha.

Não exiba tokens, senhas, secrets ou dados sensíveis nos relatórios.

## 3.4. Backup

Antes de migrations ou transformações:

- Criar backup lógico do banco, conforme os recursos disponíveis.
- Registrar a versão atual do schema.
- Preservar referências dos arquivos do Storage.
- Registrar os relacionamentos entre usuários, canais e conteúdos.
- Criar procedimento de recuperação.

Se não houver acesso para criar backup remoto, interromper operações destrutivas e documentar a necessidade de execução pelo administrador.

Não executar operações destrutivas sem backup confirmado.

## 3.5. Entrega da etapa

Criar:

`docs/migration-inventory.md`

Registrar:

- Estado atual.
- Estruturas existentes.
- Dependências.
- Problemas identificados.
- Dados que serão migrados.
- Riscos.
- Estratégia de preservação.

---

# 4. ETAPA 2 — NOVO MODELO DE DADOS

Implementar o modelo multi-channel utilizando as tabelas existentes sempre que possível.

Não criar tabelas duplicadas.

## 4.1. Profiles

Manter a identidade global do usuário vinculada a `auth.users.id`.

Campos esperados:

- id.
- full_name.
- email.
- avatar_url.
- status.
- created_at.
- updated_at.

Não adicionar campos para senha ou hash de senha.

O perfil não deve ser utilizado como fonte independente de autenticação.

## 4.2. Workspaces

Preservar o conceito de workspace como unidade organizacional da instalação.

Caso a arquitetura existente suporte múltiplos workspaces, preservar essa capacidade.

A autorização deverá respeitar simultaneamente o workspace e o canal.

## 4.3. Channels

Manter ou adaptar a tabela existente.

Cada canal deverá possuir:

- id.
- workspace_id.
- name.
- slug.
- description.
- niche.
- language.
- country.
- timezone.
- status.
- visual_identity.
- created_at.
- updated_at.

Remover qualquer dependência obrigatória do canal Mergulho Curioso.

Não criar automaticamente canais específicos por nicho.

## 4.4. Workspace Members

Preservar a tabela para representar o relacionamento do usuário com o workspace.

Ajustar seus papéis para refletir a administração organizacional, sem utilizá-la como autorização suficiente para acessar todos os canais.

A associação ao workspace não deverá conceder acesso automático a todos os canais.

## 4.5. Channel Members

Criar a tabela `channel_members`.

Campos esperados:

- id.
- channel_id.
- user_id.
- role.
- status.
- invited_by.
- invited_at.
- accepted_at.
- created_at.
- updated_at.

Papéis iniciais:

- channel_admin.
- editor.
- viewer.

O papel master deverá ser global e não depender da associação a um canal.

Criar:

- Foreign keys.
- Índices.
- Constraint de unicidade para channel_id e user_id.
- Validação dos papéis permitidos.
- Integridade entre workspace, usuário e canal.

## 4.6. Convites

Criar estrutura de convites, se ainda não existir.

Campos sugeridos:

- id.
- workspace_id.
- email.
- invited_by.
- status.
- token_hash.
- expires_at.
- accepted_at.
- created_at.

Criar associação com os canais e papéis concedidos no convite.

O token de convite deverá ser aleatório, armazenado apenas em formato protegido (hash), possuir validade e não poderá ser reutilizado após aceito ou revogado.

A aceitação deverá validar o e-mail da identidade Google autenticada.

## 4.7. Configuração inicial

Criar estrutura para registrar o estado de bootstrap.

Campos sugeridos:

- id.
- workspace_id.
- setup_completed.
- master_user_id.
- completed_at.
- created_at.
- updated_at.

Garantir atomicidade e unicidade da criação do primeiro master.

Se a instalação já possui workspace, preservar essa estrutura.

## 4.8. Auditoria

Criar ou adaptar `automation_logs` ou estrutura equivalente para registrar operações administrativas.

Registrar:

- usuário executor.
- ação.
- recurso.
- identificador do recurso.
- data.
- contexto.
- resultado.

Não armazenar tokens, segredos ou credenciais nos logs.

---

# 5. ETAPA 3 — MIGRAÇÃO DOS DADOS EXISTENTES

Esta etapa é crítica.

A aplicação já possui canais, usuários, pautas, roteiros, mídias e publicações.

A migração deverá preservar os identificadores e históricos sempre que possível.

## 5.1. Usuários existentes

Não escolher automaticamente o master.

Criar mecanismo de configuração explícita do master inicial.

Utilizar uma variável de ambiente protegida, por exemplo:

`BOOTSTRAP_MASTER_EMAIL`

O valor deverá ser definido pelo proprietário da instalação no ambiente seguro.

O Codex deverá implementar o mecanismo, mas não inventar ou escolher o e-mail do administrador.

Validar que o e-mail informado corresponde a uma identidade Google autenticada e autorizada.

## 5.2. Acessos legados

Converter as associações existentes em workspace_members para memberships nos canais correspondentes.

Como o modelo anterior concedia acesso por workspace, será necessário identificar quais canais pertencem a cada workspace.

Para cada usuário:

- Identificar seus workspaces.
- Identificar os canais existentes nesses workspaces.
- Criar memberships para os canais correspondentes.
- Preservar os papéis quando houver equivalência.
- Registrar a origem da migração.

Não criar memberships duplicados.

Não conceder acesso a canais que não pertençam ao workspace autorizado.

## 5.3. Fontes compartilhadas

Atualmente, sources pode ser compartilhada no workspace.

Migrar para escopo por canal.

Quando uma fonte for utilizada por mais de um canal:

- Criar uma cópia lógica para cada canal.
- Preservar URL, nome, metadados e configurações.
- Remapear topic_sources ou relacionamentos equivalentes.
- Preservar o histórico de coleta quando tecnicamente possível.

Não duplicar desnecessariamente arquivos físicos.

## 5.4. Dados editoriais

Verificar:

- topics.
- topic_sources.
- scripts.
- script_scenes.
- media_assets.
- production_jobs.
- videos.
- publications.
- video_metrics.
- integrações.
- configurações.
- históricos.

Garantir que todos os registros tenham um channel_id consistente.

Quando a relação puder ser inferida por uma entidade pai, realizar a migração usando essa relação.

Quando não for possível identificar o canal com segurança:

- Não atribuir aleatoriamente.
- Registrar a inconsistência.
- Criar relatório para resolução administrativa.

## 5.5. Relacionamentos entre canais

Adicionar constraints ou validações para impedir referências cruzadas.

Exemplos:

- Um roteiro deve pertencer ao mesmo canal da pauta de origem.
- Uma cena deve pertencer ao roteiro correspondente.
- Uma publicação deve pertencer ao mesmo canal do vídeo.
- Um asset privado deve respeitar o escopo do canal.
- Uma fonte utilizada por uma pauta deve pertencer ao canal correspondente.

Utilizar chaves compostas, constraints ou validações transacionais conforme apropriado.

---

# 6. ETAPA 4 — AUTENTICAÇÃO GOOGLE E MASTER

## 6.1. Google OAuth

Substituir o fluxo de autenticação atual.

Remover:

- signInWithPassword.
- Formulários de senha.
- Cadastro local de senha.
- Recuperação de senha local.
- Fluxos de autenticação por senha na aplicação.

Implementar:

- Supabase Auth com Google OAuth.
- signInWithOAuth.
- Callback seguro.
- Validação de sessão.
- Logout.
- Tratamento de erros.
- Proteção de rotas.
- Redirecionamentos seguros.

O login do Content Factory deverá ser independente do OAuth do YouTube e TikTok.

Não reutilizar tokens sociais como identidade de login da aplicação.

## 6.2. Credenciais legadas

A remoção do login por senha da interface não significa necessariamente que credenciais antigas tenham sido removidas do Supabase Auth.

Implementar uma estratégia explícita de migração.

O sistema deverá:

- Impedir novos cadastros por senha.
- Impedir autenticação por senha na aplicação.
- Identificar usuários com credenciais legadas.
- Permitir vinculação segura da identidade Google ao usuário existente.
- Preservar IDs e relacionamentos quando possível.

Não excluir usuários existentes nem apagar credenciais automaticamente.

Se a exigência operacional for eliminar também os hashes de senha já armazenados no Supabase Auth, documentar um procedimento específico de migração de identidades e seus impactos.

Não executar exclusões ou recriações automáticas de usuários sem validação.

## 6.3. Bootstrap do master

Implementar o assistente inicial.

Fluxo:

1. Identificar instalação sem master.
2. Apresentar configuração inicial.
3. Solicitar nome e e-mail Google do responsável.
4. Iniciar autenticação Google.
5. Validar identidade.
6. Conferir BOOTSTRAP_MASTER_EMAIL.
7. Executar operação atômica de criação do master.
8. Registrar setup_completed.
9. Redirecionar ao painel global.

O bootstrap deverá:

- Ser executado no servidor ou em função segura.
- Ser protegido contra concorrência.
- Ser executado apenas uma vez.
- Não permitir autoelevação de privilégios.
- Não depender de informações fornecidas livremente pelo frontend.

Após o bootstrap, somente o master poderá administrar usuários e canais globalmente.

---

# 7. ETAPA 5 — ADMINISTRAÇÃO GLOBAL E DOS CANAIS

## 7.1. Painel global

Criar ou adaptar o painel de administração global.

Funcionalidades:

- Visualizar canais.
- Criar canais.
- Editar canais.
- Ativar e desativar canais.
- Gerenciar usuários.
- Convidar usuários.
- Definir canais de acesso.
- Definir papéis por canal.
- Remover acessos.
- Consultar histórico administrativo.

## 7.2. Gestão de usuários

Criar formulário de cadastro com:

- Nome.
- E-mail.
- Seleção múltipla de canais.
- Papel por canal.
- Status do convite.

Um usuário poderá receber diferentes papéis em canais diferentes.

O sistema deverá permitir editar as associações posteriormente.

A remoção de acesso deverá invalidar o acesso ao canal imediatamente, respeitando a sessão atual e as verificações de autorização.

## 7.3. Seletor de canais

Após login:

- Um canal disponível: direcionar para ele.
- Mais de um canal disponível: exibir seletor.
- Nenhum canal disponível: informar ausência de acesso.
- Master: disponibilizar administração global e acesso aos canais.

Não selecionar automaticamente o primeiro canal sem considerar a autorização.

O canal ativo deverá estar explícito na interface.

A troca de canal deverá atualizar o contexto das consultas, rotas, caches e componentes.

---

# 8. ETAPA 6 — SEGURANÇA E AUTORIZAÇÃO

Esta etapa deverá ser tratada como requisito crítico.

## 8.1. Policies RLS

Revisar todas as tabelas privadas.

Substituir as políticas baseadas somente em workspace por políticas que validem:

- Usuário autenticado.
- Workspace correto.
- Membership ativo no canal ou papel master.
- Papel adequado à operação.

Não utilizar políticas permissivas como:

`USING (true)`

Não presumir que adicionar uma nova policy restritiva neutralizará policies antigas.

No PostgreSQL, policies permissivas podem ser combinadas por OR. Portanto, identificar e remover ou substituir explicitamente as policies antigas que ampliem o acesso.

## 8.2. Matriz de autorização

Implementar e documentar uma matriz centralizada.

| Recurso                        | Master | Channel Admin | Editor                  | Viewer |
| ------------------------------ | ------ | ------------- | ----------------------- | ------ |
| Administração global           | Sim    | Não           | Não                     | Não    |
| Criar canais                   | Sim    | Não           | Não                     | Não    |
| Gerenciar usuários globalmente | Sim    | Não           | Não                     | Não    |
| Configurar canal autorizado    | Sim    | Sim           | Não                     | Não    |
| Consultar pautas               | Sim    | Sim           | Sim                     | Sim    |
| Criar e editar pautas          | Sim    | Sim           | Sim                     | Não    |
| Gerenciar roteiros             | Sim    | Sim           | Sim                     | Não    |
| Gerenciar mídias               | Sim    | Sim           | Sim                     | Não    |
| Gerenciar publicações          | Sim    | Sim           | Conforme regra do canal | Não    |
| Consultar analytics            | Sim    | Sim           | Conforme configuração   | Sim    |

O papel master terá acesso global no workspace.

O Channel Admin terá acesso administrativo somente aos canais aos quais está associado.

O Editor não poderá administrar usuários, canais ou configurações globais.

O Viewer terá acesso de leitura.

Se o projeto já possuir permissões mais granulares, preservá-las quando forem compatíveis com essa matriz.

## 8.3. RPCs e SECURITY DEFINER

Revisar todas as funções.

Para cada função:

- Identificar seu propósito.
- Verificar o contexto do usuário.
- Validar membership.
- Validar papel.
- Validar channel_id.
- Revisar search_path.
- Revisar EXECUTE grants.
- Evitar escalonamento de privilégios.

Funções administrativas deverão possuir controle explícito de autorização.

## 8.4. Storage

Revisar buckets:

- media-originals.
- voiceovers.
- video-renders.
- thumbnails.

Garantir que os caminhos e políticas permitam acesso apenas aos usuários autorizados.

Utilizar estrutura consistente de armazenamento por workspace e canal.

Não considerar o nome do arquivo ou o caminho informado pelo frontend como prova de autorização.

Validar o relacionamento do arquivo com media_assets e channel_id.

Não tornar buckets privados públicos para contornar problemas de acesso.

## 8.5. Service role

Inspecionar todo uso da service role.

Ela poderá ser utilizada por operações confiáveis do servidor e worker, mas não deverá substituir a autorização de negócio.

Cada job deverá:

- Identificar o canal de origem.
- Validar o recurso solicitado.
- Validar a autorização no momento da criação do job.
- Registrar o contexto de execução.
- Impedir acesso cruzado entre canais.

Nunca expor a service role ao frontend.

## 8.6. Cache e sessões

Revisar:

- Cache do Next.js.
- Cache de consultas.
- Revalidação.
- Cookies.
- Contexto de canal.
- Dados serializados.
- Rotas dinâmicas.

Não compartilhar resultados entre usuários ou canais por cache incorretamente configurado.

Após remoção de membership, impedir novas operações e consultas ao canal.

---

# 9. ETAPA 7 — ADEQUAÇÃO DE TODOS OS MÓDULOS

Todos os módulos existentes deverão operar dentro do contexto do canal.

Revisar individualmente:

## Dashboard

- Métricas apenas do canal selecionado.
- Contadores e indicadores isolados.

## Pesquisa

- Fontes específicas do canal.
- Histórico de execução isolado.
- Jobs identificados pelo channel_id.

## Pautas

- Listagem por canal.
- Filtros por canal.
- Aprovação restrita.
- Relacionamentos validados.

## Roteiros

- Roteiros vinculados ao canal.
- Referência à pauta do mesmo canal.
- Controle de acesso.

## Biblioteca de mídia

- Assets vinculados ao canal.
- Storage isolado.
- Metadados protegidos.

## Produções

- Jobs vinculados ao canal.
- Worker respeitando channel_id.
- Logs isolados.

## Publicações

- Contas sociais vinculadas ao canal.
- Tokens específicos da conta.
- Publicação no canal correto.
- Histórico independente.

## Analytics

- Métricas separadas.
- Consultas restritas.
- Dashboards sem mistura de dados.

## Configurações

- Configurações editoriais por canal.
- Integrações específicas.
- Identidade visual independente.

Não basta filtrar a interface.

Cada endpoint, consulta, mutation, job e operação deverá validar o escopo do canal.

---

# 10. ETAPA 8 — CUTOVER CONTROLADO

O cutover deverá ocorrer somente após as etapas anteriores estarem implementadas e testadas.

Sequência:

1. Confirmar backup.
2. Confirmar migrations aplicadas em staging.
3. Validar usuários e memberships migrados.
4. Validar fontes duplicadas e referências remapeadas.
5. Validar integridade dos dados.
6. Validar policies RLS.
7. Validar Storage.
8. Validar RPCs e funções.
9. Validar aplicação web.
10. Validar worker e crons.
11. Executar testes de isolamento.
12. Ativar autenticação Google como único fluxo.
13. Remover policies legadas permissivas.
14. Ativar o novo modelo de autorização.
15. Executar testes de regressão.
16. Confirmar operação completa.

Não remover estruturas antigas antes da confirmação da nova arquitetura.

Caso o ambiente de produção não esteja disponível, preparar o procedimento e deixar documentado o comando exato para o responsável executar.

Não simular um cutover que não ocorreu.

---

# 11. ETAPA 9 — TESTES OBRIGATÓRIOS

Implementar testes automatizados para os seguintes cenários.

## 11.1. Autenticação

- Login Google.
- Callback Google.
- Logout.
- Sessão expirada.
- Usuário não autorizado.
- Convite expirado.
- Convite revogado.
- E-mail autenticado diferente do e-mail convidado.
- Usuário com identidade Google vinculada a cadastro legado.

## 11.2. Master

- Criação do primeiro master.
- Tentativa de bootstrap concorrente.
- Tentativa de bootstrap após configuração.
- Tentativa de autoelevação.
- Master acessando canais distintos.
- Master administrando usuários.

## 11.3. Membership

- Usuário com um canal.
- Usuário com vários canais.
- Usuário com papéis diferentes.
- Usuário removido do canal.
- Usuário desativado.
- Channel Admin tentando acessar canal não autorizado.

## 11.4. Isolamento

Criar pelo menos dois canais de teste, com dados distintos.

Criar usuários com acessos diferentes.

Testar:

- Consulta direta.
- Inserção.
- Atualização.
- Exclusão.
- RPC.
- Storage.
- API.
- Worker.
- Cron.
- Analytics.
- Relacionamentos entre entidades.

Tentar acessar dados de outro canal manipulando IDs e parâmetros da requisição.

Todas as tentativas não autorizadas deverão falhar.

## 11.5. Regressão

Testar os fluxos principais que já existiam antes da migração.

Não considerar o projeto concluído se o novo modelo de autorização quebrar funcionalidades anteriores.

---

# 12. ETAPA 10 — DOCUMENTAÇÃO E ENTREGA

Atualizar:

- PROJECT_SPEC.md.
- README.md.
- Documentação da arquitetura.
- Documentação de banco.
- Documentação de autenticação.
- Documentação de permissões.
- Documentação de implantação.
- Documentação do worker.
- Documentação de Storage.

Criar ou atualizar:

- docs/multi-channel-architecture.md.
- docs/authentication-and-authorization.md.
- docs/initial-setup.md.
- docs/migration-plan.md.
- docs/security-model.md.
- docs/rollback-plan.md.

Atualizar `.env.example` com as novas variáveis, sem incluir valores secretos.

Documentar:

- Configuração Google OAuth.
- Configuração Supabase.
- Configuração BOOTSTRAP_MASTER_EMAIL.
- Criação do primeiro master.
- Cadastro de canais.
- Convite de usuários.
- Associação de usuários a canais.
- Implantação das migrations.
- Procedimento de rollback.

---

# 13. CRITÉRIOS FINAIS DE ACEITE

A implementação será considerada concluída somente quando:

1. O login por Google estiver funcionando.
2. O login por senha estiver desabilitado na aplicação.
3. Não houver armazenamento de senha em profiles ou tabelas próprias.
4. A estratégia para credenciais legadas estiver documentada e aplicada conforme o escopo aprovado.
5. O bootstrap criar somente um master.
6. O master conseguir administrar a plataforma.
7. O sistema permitir múltiplos canais independentes.
8. Os usuários puderem receber acesso a vários canais.
9. Os papéis forem aplicados individualmente por canal.
10. O usuário não conseguir consultar dados de canais não autorizados.
11. As policies RLS antigas permissivas tiverem sido removidas.
12. RPCs, Storage e worker respeitarem o isolamento.
13. Os módulos existentes estiverem adaptados.
14. Os dados antigos estiverem preservados.
15. Testes de segurança e regressão estiverem aprovados.
16. Documentação estiver atualizada.

---

# 14. REGRAS DE EXECUÇÃO PARA O CODEX

Execute todas as etapas deste plano.

Não pare após elaborar um diagnóstico.

Não solicite aprovação entre etapas técnicas reversíveis que já estejam autorizadas por este documento.

Entretanto, existem operações que exigem intervenção ou configuração do proprietário:

- Definição do e-mail do master inicial.
- Disponibilização de credenciais Google OAuth.
- Acesso ao projeto Supabase remoto.
- Confirmação de backup remoto.
- Aprovação de operações destrutivas ou de difícil reversão.
- Cutover de produção, quando não houver autorização operacional explícita.

Quando uma dessas condições impedir a continuidade, implemente tudo o que puder em ambiente local ou staging, documente a pendência e solicite apenas a informação ou autorização necessária.

Não invente credenciais, e-mails, IDs ou configurações.

Não exponha secrets.

Não apague dados para facilitar a migração.

Não utilize mocks como substitutos de integrações reais.

Não declare uma etapa concluída sem executar os testes correspondentes.

Ao concluir, apresentar relatório final contendo:

1. Etapas concluídas.
2. Arquivos criados e modificados.
3. Migrations criadas.
4. Alterações no banco.
5. Alterações nas policies RLS.
6. Alterações na autenticação.
7. Alterações no Storage.
8. Alterações no worker.
9. Testes executados.
10. Resultados dos testes.
11. Pendências operacionais.
12. Riscos remanescentes.
13. Procedimento de implantação.
14. Procedimento de rollback.

**Objetivo final: entregar o Content Factory funcionando como uma plataforma genérica, segura, multiusuário e multicanal, preservando as funcionalidades já desenvolvidas.**

## Etapa adicional — Implementação do ciclo de vida dos canais

### 1. Banco de dados e migrations

- Adicionar status `active` e `archived` à entidade `channels`.
- Adicionar campos de auditoria de arquivamento.
- Criar migrations compatíveis com os registros existentes.
- Revisar chaves estrangeiras e regras de exclusão em cascata.
- Mapear todas as entidades que possuem relacionamento direto ou indireto com canais.

### 2. Serviço centralizado de exclusão

Implementar uma função ou serviço centralizado responsável pela exclusão segura de canais.

Requisitos:

- Verificar integrações externas.
- Verificar atividades e histórico.
- Validar relacionamentos e dependências.
- Executar validação e exclusão na mesma transação.
- Impedir condições de concorrência.
- Registrar auditoria.
- Retornar mensagens específicas quando a exclusão for bloqueada.

É proibido permitir que componentes, páginas, APIs ou outros módulos executem `DELETE` diretamente na tabela `channels`.

### 3. Arquivamento

Implementar serviço para:

- Arquivar canal.
- Registrar usuário, data e motivo.
- Bloquear novas operações.
- Cancelar ou interromper jobs pendentes com segurança.
- Preservar dados históricos.

### 4. Área de canais arquivados

Implementar:

- Listagem independente de canais arquivados.
- Identificação visual do status.
- Acesso ao histórico em modo somente leitura.
- Ação de restauração para usuários autorizados.

### 5. Adequação dos módulos

Revisar e adaptar todos os módulos para respeitar o status do canal:

- Dashboard.
- Fontes.
- Pesquisa.
- Pautas.
- Roteiros.
- Narração.
- Biblioteca de mídia.
- Produção e renderização.
- Publicação.
- Analytics.
- APIs e RPCs.
- Worker e crons.
- Storage.

Nenhum módulo poderá iniciar novas operações para canais arquivados.

### 6. Segurança

Garantir que:

- RLS bloqueie operações incompatíveis com o status.
- APIs e Server Actions validem o status.
- RPCs não permitam contornar as regras.
- Worker e crons rejeitem jobs de canais arquivados.
- A exclusão não possa ser executada fora do serviço centralizado.

### 7. Testes obrigatórios

Implementar testes automatizados para:

- Exclusão de canal vazio e sem integrações.
- Bloqueio de exclusão com integração.
- Bloqueio de exclusão com qualquer atividade.
- Arquivamento de canal com histórico.
- Consulta de histórico arquivado.
- Bloqueio de novas operações.
- Restauração.
- Permissões de Master, administrador, editor e viewer.
- Tentativa de exclusão direta.
- Concorrência entre exclusão e criação de atividade.
- Concorrência entre exclusão e conexão de conta externa.
- Integridade de dados compartilhados.
- RLS, Storage, APIs, worker e crons.

### 8. Critérios de conclusão

A etapa somente poderá ser considerada concluída quando:

- As regras estiverem aplicadas no banco e backend.
- A interface estiver implementada.
- Os dados existentes estiverem preservados.
- Os testes automatizados estiverem passando.
- Não houver caminho alternativo para contornar a validação centralizada.
- A documentação técnica e operacional estiver atualizada.
