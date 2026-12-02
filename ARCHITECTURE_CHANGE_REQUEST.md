# ARCHITECTURE CHANGE REQUEST

## Content Factory — Autenticação, Multi-Channel e Controle de Acesso

**Tipo:** Revisão arquitetural e evolução do sistema  
**Prioridade:** Alta  
**Aplicação:** Todas as funcionalidades existentes e futuras

---

# 1. Objetivo

Evoluir o Content Factory para uma plataforma genérica de gerenciamento e automação de múltiplos canais de conteúdo.

A aplicação não deverá estar vinculada a um canal específico. Cada canal deverá possuir administração, dados, configurações e permissões independentes.

A revisão contempla quatro necessidades principais:

1. Autenticação exclusiva por Google OAuth.
2. Estrutura genérica para gerenciamento de múltiplos canais.
3. Controle de acesso dos usuários por canal.
4. Assistente de configuração inicial para criação do primeiro usuário master.

O Codex deverá analisar a implementação existente antes de realizar alterações, preservar funcionalidades que já estejam corretas e evitar recriar estruturas desnecessariamente.

# 2. Autenticação — Google OAuth

## 2.1. Requisito obrigatório

O login deverá ocorrer exclusivamente por autenticação com conta Google.

Utilizar Supabase Auth com o provedor Google OAuth.

Não deverá existir:

- Cadastro de senha local.
- Campo de senha no formulário de login.
- Armazenamento de senhas na tabela profiles.
- Recuperação de senha local.
- Autenticação própria baseada em e-mail e senha.

A autenticação deverá ser delegada ao Google por meio do Supabase Auth.

## 2.2. Fluxo de autenticação

1. Usuário acessa a aplicação.
2. Sistema apresenta a opção "Entrar com Google".
3. Usuário é redirecionado para autenticação Google.
4. Após autorização, o Google retorna a autenticação ao Supabase.
5. Supabase valida a identidade e estabelece a sessão.
6. Aplicação verifica se o usuário está cadastrado e autorizado no Content Factory.
7. Usuário é direcionado para a área correspondente ao seu nível de permissão.

Se o usuário conseguir autenticar no Google, mas não possuir convite ou autorização na plataforma, não deverá receber acesso aos dados internos.

## 2.3. Configuração técnica

- Ativar Google como provedor no Supabase Auth.
- Configurar Client ID e Client Secret no ambiente seguro.
- Configurar URLs de callback e redirecionamento.
- Implementar tratamento de sessão.
- Proteger rotas privadas.
- Implementar logout.
- Implementar renovação e validação de sessão.
- Restringir a criação de usuários ao fluxo autorizado da plataforma.

Não utilizar credenciais privadas no frontend.

A autenticação Google não substitui as regras de autorização do sistema.

# 3. Arquitetura genérica e multi-channel

## 3.1. Conceito

O Content Factory deverá funcionar como uma plataforma independente de nicho, segmento ou canal.

O sistema deverá permitir que um administrador crie diferentes canais e configure cada um individualmente.

Exemplos de canais que poderão ser cadastrados futuramente:

- Vida marinha.
- Curiosidades científicas.
- Como as coisas são fabricadas.
- Tecnologia.
- História.
- Finanças.

Esses exemplos são apenas ilustrativos. Não deverão ser cadastrados automaticamente.

O canal Mergulho Curioso não deverá ser considerado o canal padrão ou obrigatório do sistema.

## 3.2. Administração independente

Cada canal deverá possuir seus próprios:

- Dados cadastrais.
- Identidade visual.
- Nicho e categorias editoriais.
- Fontes de pesquisa.
- Pautas.
- Roteiros.
- Biblioteca de mídia.
- Produções.
- Publicações.
- Contas e integrações de plataformas.
- Agendamentos.
- Métricas e analytics.
- Configurações editoriais.
- Histórico de atividades.

Não poderá haver compartilhamento automático de dados editoriais entre canais.

Um usuário que tenha acesso a dois canais poderá alternar entre eles, mas os dados deverão permanecer isolados.

## 3.3. Contexto do canal

Após autenticação, o sistema deverá verificar os canais aos quais o usuário possui acesso.

Comportamento esperado:

- Um canal autorizado: poderá direcionar o usuário diretamente para esse canal.
- Mais de um canal autorizado: deverá apresentar um seletor de canais.
- Nenhum canal autorizado: apresentar mensagem de acesso indisponível.
- Usuário master: poderá acessar todos os canais e a administração global.

A aplicação deverá apresentar claramente o canal atualmente selecionado.

O canal ativo deverá ser utilizado como contexto para todas as operações dos módulos editoriais.

Não confiar exclusivamente em um channel_id enviado pelo frontend. Toda operação deverá validar a associação e a permissão do usuário no backend e no banco de dados.

# 4. Usuários e permissões

## 4.1. Conceito de usuário global

O usuário deverá possuir uma identidade global na plataforma, vinculada ao Supabase Auth.

As permissões de acesso aos canais deverão ser controladas separadamente.

Um mesmo usuário poderá:

- Ter acesso somente a um canal.
- Ter acesso a vários canais.
- Ter papéis diferentes em canais diferentes.
- Ser administrador global da plataforma, quando possuir o papel master.

## 4.2. Cadastro de usuários

O cadastro de usuários deverá ser realizado pela administração da plataforma.

O formulário deverá solicitar:

- Nome.
- E-mail Google.
- Canais aos quais terá acesso.
- Papel/permissão em cada canal.
- Status do convite.

A seleção de canais deverá permitir múltiplas escolhas.

Cada canal selecionado deverá permitir definir um papel específico para aquele usuário.

Exemplo:

| Canal                    | Permissão     |
| ------------------------ | ------------- |
| Mergulho Curioso         | Editor        |
| Curiosidades Científicas | Administrador |
| Tecnologia               | Visualizador  |

O usuário deverá receber um convite ou instrução de acesso e realizar seu primeiro login utilizando a conta Google correspondente ao e-mail autorizado.

O sistema não deverá conceder acesso apenas porque o usuário conseguiu autenticar com uma conta Google.

O e-mail autenticado deverá ser validado contra o convite ou cadastro autorizado.

## 4.3. Papéis de acesso

Implementar inicialmente os seguintes papéis:

**Master**

- Administração global.
- Acesso a todos os canais.
- Criação e edição de canais.
- Cadastro e gerenciamento de usuários.
- Atribuição de permissões.
- Configurações globais.
- Visualização de dados de todos os canais.

**Channel Admin**

- Administração completa dos canais aos quais foi associado.
- Configuração do canal.
- Gerenciamento de usuários e permissões daquele canal, respeitando as regras globais.
- Gerenciamento das integrações e configurações do canal.

**Editor**

- Gerenciamento de pautas.
- Edição e aprovação de roteiros conforme configuração.
- Gerenciamento de mídias e produções.
- Operações editoriais autorizadas.

**Viewer**

- Acesso somente para consulta.
- Visualização de pautas, roteiros, produções e métricas autorizadas.
- Sem permissão para criar, editar, excluir ou publicar.

As permissões deverão ser verificadas no backend e no banco de dados, não apenas pela exibição ou ocultação de botões.

O sistema deverá permitir evolução futura para permissões mais granulares.

# 5. Usuário master e configuração inicial

## 5.1. Primeiro acesso

Quando o Content Factory for iniciado em uma instalação sem configuração, deverá apresentar um assistente de configuração inicial.

Esse assistente deverá solicitar os dados do primeiro usuário administrador.

O primeiro usuário autorizado será criado como MASTER.

O fluxo deverá ser:

1. Usuário acessa a aplicação pela primeira vez.
2. Sistema identifica que a instalação ainda não possui master.
3. Sistema apresenta a tela de configuração inicial.
4. Usuário informa nome e e-mail Google.
5. Usuário autentica sua identidade por Google OAuth.
6. Sistema valida se a instalação continua sem master.
7. Sistema cria o perfil e atribui o papel master.
8. Sistema registra a conclusão da configuração inicial.
9. Usuário é direcionado ao painel administrativo global.

A criação do master deverá ser atômica e protegida contra concorrência.

Não permitir que duas pessoas se tornem master simultaneamente durante o primeiro acesso.

A operação de bootstrap deverá ocorrer em contexto seguro no servidor ou por função controlada no banco de dados.

Não criar uma rota pública que permita a qualquer usuário promover a própria conta para master após a inicialização.

## 5.2. Configurações posteriores

Após a criação do master, o assistente inicial não deverá mais ser exibido.

O cadastro de novos usuários deverá ocorrer exclusivamente pela administração autorizada.

A criação de outros usuários master deverá ser uma operação restrita ao próprio master, com registro de auditoria.

## 5.3. Instalação já existente

Como o sistema já possui funcionalidades implementadas, criar uma estratégia de migração.

Não executar automaticamente o fluxo de primeiro acesso em uma instalação que já possui usuários e dados.

Deverá existir um procedimento seguro para:

- Identificar usuários existentes.
- Associar identidades ao Google OAuth.
- Definir o primeiro master.
- Preservar os canais e seus dados.
- Criar as associações de usuários aos canais.
- Validar as permissões após a migração.

Não conceder papel master automaticamente a todos os usuários existentes.

# 6. Modelo de dados e relacionamentos

Antes de criar migrations, analisar as estruturas existentes.

Preservar tabelas e relacionamentos válidos, adaptando-os quando necessário.

Modelo conceitual esperado:

## 6.1. profiles

Representa os dados complementares do usuário autenticado.

Campos sugeridos:

- id: UUID, relacionado a auth.users.id.
- full_name.
- email.
- avatar_url.
- status.
- created_at.
- updated_at.

Não armazenar senha, hash de senha ou credenciais Google nessa tabela.

## 6.2. workspaces

Representa a instalação ou organização que utiliza o Content Factory, caso essa estrutura já esteja presente.

Deve permitir separar ambientes ou organizações no futuro.

## 6.3. channels

Representa cada canal administrado na plataforma.

Campos sugeridos:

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

Não criar canal obrigatório por seed.

## 6.4. workspace_members

Representa a associação de usuários à organização/workspace, quando aplicável.

Deverá permitir identificar os administradores globais e os usuários autorizados na organização.

## 6.5. channel_members

Representa a associação de usuários aos canais.

Campos sugeridos:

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

Criar restrição de unicidade para impedir associações duplicadas entre usuário e canal.

Um usuário poderá possuir diferentes papéis em canais distintos.

## 6.6. platform_setup

Representa o estado da configuração inicial da instalação.

Campos sugeridos:

- id.
- setup_completed.
- master_user_id.
- completed_at.
- created_at.
- updated_at.

Deverá existir garantia de que apenas um master inicial seja definido por instalação/workspace.

A estrutura poderá ser adaptada à arquitetura já existente, desde que preserve a segurança e a atomicidade.

# 7. Segurança e Row Level Security (RLS)

Esta é uma parte crítica da revisão.

Ativar e revisar RLS em todas as tabelas com dados privados.

## 7.1. Regras gerais

- Usuários autenticados não devem receber acesso irrestrito por padrão.
- O usuário somente poderá consultar dados de canais aos quais está associado.
- Operações de escrita deverão verificar o papel do usuário.
- O master terá acesso global dentro do workspace.
- Administradores de canal terão acesso administrativo somente aos seus canais.
- Editores e visualizadores deverão respeitar suas permissões.
- Não confiar em dados de autorização enviados pelo frontend.

## 7.2. Isolamento de dados

Todas as entidades editoriais deverão possuir relacionamento consistente com o canal.

Exemplos:

- topics.channel_id.
- scripts.channel_id.
- videos.channel_id.
- publications.channel_id.
- sources.channel_id.
- media_assets.channel_id.

Se uma entidade depender de outra, validar também se os relacionamentos pertencem ao mesmo canal.

Impedir que um usuário associe uma pauta de um canal a um roteiro de outro canal.

## 7.3. Operações administrativas

Operações como:

- Criar master.
- Alterar papel global.
- Conceder acesso a canais.
- Remover permissões.
- Criar convites.

Deverão ocorrer em rotas ou funções protegidas no servidor.

Não permitir que usuários alterem diretamente seu próprio papel ou suas associações de canal.

## 7.4. Auditoria

Registrar operações relevantes:

- Login.
- Convite enviado.
- Usuário ativado.
- Usuário desativado.
- Canal criado.
- Associação de usuário a canal.
- Alteração de papel.
- Remoção de acesso.
- Alteração de permissões administrativas.

Registrar quem executou a ação, quando ocorreu e qual foi o recurso afetado.

# 8. Interface e navegação

## 8.1. Login

Criar uma tela simples, com identidade visual do Content Factory.

Exibir:

- Logotipo/nome da plataforma.
- Botão "Entrar com Google".
- Mensagens de erro e autenticação.
- Estados de carregamento.

Não exibir formulário de senha.

## 8.2. Configuração inicial

Criar uma tela específica para o primeiro master.

O assistente deverá ser apresentado apenas quando a instalação estiver sem configuração.

## 8.3. Painel global

Criar uma área de administração global, acessível ao master.

Deverá conter:

- Visão geral dos canais.
- Cadastro de canais.
- Gestão de usuários.
- Gestão de permissões.
- Configurações globais.

## 8.4. Seletor de canais

Disponibilizar seletor de canal na navegação principal.

O usuário deverá visualizar somente os canais autorizados.

O canal selecionado deverá permanecer evidente durante a navegação.

## 8.5. Administração de cada canal

Cada canal deverá possuir uma área própria com seus módulos:

- Dashboard.
- Pesquisa.
- Pautas.
- Roteiros.
- Produções.
- Publicações.
- Analytics.
- Biblioteca de mídia.
- Configurações.

Os módulos deverão operar sempre dentro do contexto do canal selecionado.

# 9. Integrações e credenciais

As credenciais de integração com YouTube, TikTok, OpenAI, ElevenLabs e outros serviços deverão respeitar o escopo adequado.

Credenciais globais poderão existir quando o serviço for compartilhado pela instalação.

Credenciais de publicação e contas sociais deverão pertencer ao canal correspondente.

Tokens OAuth de plataformas externas não deverão ser armazenados em texto aberto.

Não confundir:

- Google OAuth usado para autenticar usuários no Content Factory.
- OAuth utilizado para conectar contas YouTube, TikTok ou outras plataformas.

São fluxos independentes, com credenciais e finalidades distintas.

# 10. Estratégia de implementação

O Codex deverá executar a revisão em etapas controladas.

## Etapa 1 — Diagnóstico

- Ler PROJECT_SPEC.md.
- Ler toda a documentação técnica.
- Inspecionar a estrutura do banco.
- Inspecionar migrations.
- Inspecionar autenticação atual.
- Inspecionar políticas RLS.
- Identificar tabelas sem channel_id.
- Identificar funcionalidades que assumem um canal único.
- Identificar dados ou seeds específicos do Mergulho Curioso.

Entregar um relatório de diagnóstico antes de implementar.

## Etapa 2 — Atualização documental

Atualizar:

- PROJECT_SPEC.md.
- Documentação de arquitetura.
- Documentação de banco.
- Documentação de autenticação.
- Documentação de segurança.
- Documentação de implantação.
- README.md.

Criar, se necessário:

- docs/multi-channel-architecture.md.
- docs/authentication-and-authorization.md.
- docs/initial-setup.md.
- docs/migration-plan.md.

Documentar decisões, relacionamentos, fluxos e regras de autorização.

## Etapa 3 — Planejamento das migrations

Apresentar as migrations necessárias antes da execução.

As migrations deverão:

- Preservar dados existentes.
- Evitar perda de informações.
- Criar associações entre usuários e canais.
- Garantir isolamento.
- Ajustar RLS.
- Preparar a criação do master.

Não remover tabelas ou dados sem justificativa e estratégia de migração.

## Etapa 4 — Implementação

Implementar:

1. Google OAuth.
2. Fluxo de bootstrap do master.
3. Gestão global de usuários.
4. Gestão de canais.
5. Associação de usuários aos canais.
6. Papéis e permissões.
7. Seletor de canais.
8. Isolamento dos módulos existentes.
9. Auditoria.

Reutilizar componentes e serviços existentes sempre que possível.

## Etapa 5 — Testes

Testar pelo menos os seguintes cenários:

**Autenticação**

- Login Google válido.
- Login Google inválido ou cancelado.
- Usuário sem convite.
- Logout.
- Sessão expirada.

**Configuração inicial**

- Instalação sem master.
- Criação do primeiro master.
- Tentativa concorrente de criar dois masters.
- Tentativa de reabrir o bootstrap após configuração.

**Permissões**

- Master acessa todos os canais.
- Usuário de um canal não acessa outro.
- Editor não executa operações administrativas.
- Viewer não consegue modificar dados.
- Channel Admin administra somente os canais autorizados.
- Usuário removido perde acesso imediatamente.

**Isolamento**

- Pautas não são compartilhadas entre canais.
- Roteiros não são compartilhados entre canais.
- Mídias não são compartilhadas entre canais.
- Publicações e métricas não são compartilhadas entre canais.
- Relações entre entidades de canais diferentes são bloqueadas.

**Migração**

- Dados anteriores preservados.
- Usuários existentes corretamente associados.
- Nenhum usuário promovido indevidamente a master.

Executar lint, typecheck, testes automatizados e build.

# 11. Critérios de aceite

A revisão somente será considerada concluída quando:

1. O login funcionar exclusivamente por Google OAuth.
2. Nenhuma senha local for solicitada ou armazenada pela aplicação.
3. O Content Factory permitir múltiplos canais independentes.
4. Não existir dependência obrigatória do canal Mergulho Curioso.
5. O primeiro acesso permitir configurar um único usuário master.
6. O master conseguir cadastrar canais e usuários.
7. A criação de usuários permitir selecionar múltiplos canais.
8. Cada usuário enxergar somente os canais autorizados.
9. Os papéis forem respeitados no frontend, backend e RLS.
10. Os módulos existentes respeitarem o contexto do canal.
11. Os dados existentes forem preservados pela migração.
12. Os testes de segurança e isolamento forem aprovados.

# 12. Instruções finais ao Codex

Não trate esta solicitação como uma simples alteração visual.

Trata-se de uma evolução arquitetural que afeta autenticação, banco de dados, autorização, navegação e todos os módulos do sistema.

Não recrie o projeto do zero.

Não remova funcionalidades existentes.

Não utilize dados mockados para simular permissões.

Não considere a ocultação de menus ou botões como controle de segurança suficiente.

Não utilize políticas RLS permissivas para acelerar a implementação.

Não exponha credenciais.

Não execute migrations destrutivas sem estratégia de preservação.

Trabalhe em etapas, documente as alterações e apresente os resultados dos testes.

**Antes de implementar qualquer código, apresente o diagnóstico da arquitetura atual, os impactos identificados, a proposta de modelo de dados e o plano de migração. Aguarde minha aprovação para iniciar a implementação.**

## Requisitos arquiteturais — Exclusão e arquivamento de canais

### Modelo de dados

A entidade `channels` deverá possuir controle de status, contemplando no mínimo:

- `active`
- `archived`

Registrar também data, usuário responsável e motivo opcional do arquivamento.

A exclusão deverá ser uma operação definitiva, distinta do arquivamento.

### Regra obrigatória de exclusão segura

É proibido implementar a exclusão de canais como uma operação simples de `DELETE` na tabela `channels`, sem validação prévia de elegibilidade.

Toda exclusão deverá utilizar um mecanismo centralizado no backend/banco de dados, com validação transacional.

A operação deverá verificar:

1. Ausência de contas externas conectadas.
2. Ausência de atividades e históricos.
3. Integridade dos relacionamentos diretos e indiretos.
4. Ausência de dependências compartilhadas que possam ser removidas indevidamente.

A validação e a exclusão deverão ocorrer na mesma transação, com proteção contra condições de concorrência (race conditions).

Não poderá existir intervalo entre a validação e a exclusão no qual uma nova atividade ou integração seja criada.

Nenhum módulo poderá executar exclusão direta de canais fora desse mecanismo centralizado.

### Integridade referencial

Revisar:

- Chaves estrangeiras.
- Regras `ON DELETE CASCADE`.
- Relacionamentos entre canais e entidades editoriais.
- Fontes e mídias compartilhadas.
- Tokens e integrações externas.
- Jobs, publicações e registros históricos.

Não permitir que a exclusão de um canal remova recursos pertencentes ou utilizados por outros canais.

### Arquivamento e segurança

Canais arquivados deverão ser somente leitura.

As restrições deverão ser aplicadas em:

- RLS e policies.
- APIs e Server Actions.
- RPCs e funções `SECURITY DEFINER`.
- Storage.
- Worker.
- Crons e agendamentos.

O bloqueio deverá ocorrer no backend, não apenas na interface.

Jobs pendentes deverão ser cancelados ou interrompidos de maneira segura.

### Permissões

Master e administradores de canal poderão executar operações administrativas conforme as regras de autorização.

Usuários sem permissão não poderão arquivar, restaurar ou excluir canais.

### Auditoria

Registrar arquivamentos, restaurações, tentativas de exclusão bloqueadas e exclusões executadas, incluindo usuário, data/hora e motivo.

### Preservação

Não executar exclusões automáticas durante migrations. Todos os canais existentes deverão ser preservados e permanecer ativos, salvo decisão explícita.

A implementação deverá ser compatível com o modelo multi-channel e com as regras de isolamento de dados já definidas.
