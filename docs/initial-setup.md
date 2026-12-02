# Configuração inicial e usuário master — proposta

**Estado:** fluxo preparado no código local. Exige configurar `BOOTSTRAP_MASTER_EMAIL`, provider Google e service role no ambiente de deploy antes de validar em staging.

## Primeiro acesso

Ao iniciar uma instalação nova, solicitar ao responsável o Gmail verificado que será o usuário master inicial. Configurar esse endereço somente em `BOOTSTRAP_MASTER_EMAIL`, como variável server-side e fora do controle do navegador. Uma instalação nova abre um wizard de configuração que confirma a identidade Google autenticada e solicita os dados mínimos do workspace. O wizard cria o workspace, marca o setup como concluído e atribui o papel master de forma atômica. Não cria canal, categorias ou nicho padrão: após o setup, se o Master ainda não tiver canais, entra diretamente na tela **Canais** para criar o primeiro. A tela de seleção só aparece quando existem canais aos quais a conta tem acesso e é necessário escolher um deles.

O master pode convidar usuários padrão por e-mail verificado e escolher previamente um ou mais canais para cada pessoa. Cada usuário padrão poderá administrar os canais atribuídos, mas não poderá criar canais ou convidar outras pessoas. O convite é persistido antes do login; a pessoa autentica com Google e recebe somente as atribuições aprovadas. Não há cadastro público que conceda acesso automaticamente.

## Proteção do bootstrap

O setup precisa de proteção server-side antes de ficar acessível em produção. O fluxo atual usa allowlist do Gmail master configurada pelo operador como segredo de servidor:

1. `BOOTSTRAP_MASTER_EMAIL` deve ser definido antes do primeiro deploy; a conta Google autenticada deve ter e-mail verificado igual ao valor configurado.
2. Nunca permitir que um usuário escolha o endereço master por um formulário público sem uma aprovação server-side prévia ou código de bootstrap de uso único.

O backend verifica a identidade Google e e-mail verificado, serializa a operação com lock/transação, rejeita setup já concluído e registra auditoria. Não permitir que “primeiro visitante autenticado” vire master. Não confiar em um booleano ou role vindo de user metadata.

O estado do bootstrap deve ser idempotente: falha parcial pode ser retomada sem criar múltiplos workspaces ou masters. Concluir o setup consome/invalida a credencial inicial. Segredos não aparecem em HTML, logs ou mensagens de erro.

## Operação e recuperação

Master pode transferir o papel para outro usuário autorizado após reautenticação e confirmação; a troca é atômica e auditada. Requer ao menos uma via operacional de recuperação segura se o master perder acesso, sem endpoint público para elevar privilégio. Desativação do master e do workspace precisa impedir lockout acidental ou deixar a conta sem administrador.

Workspaces existentes não devem mostrar o wizard. Para eles, o master inicial é escolhido pelo proprietário durante migração, com verificação de identidade e sem promoção automática de `owner` legado.

## Referências

- [Autenticação e autorização](authentication-and-authorization.md)
- [Modelo de segurança e RLS](security-model.md)
- [Plano de migrations](migration-plan.md)
