# Arquitetura multi-channel — proposta

**Estado:** alvo refletido no código e em migrations locais ainda não aplicadas. Integração e RLS precisam de validação com Supabase real.

## Hierarquia

`workspace` representa a instalação/tenant do Content Factory. Cada workspace pode ter vários `channels`, que são unidades editoriais e administrativas independentes. O workspace mantém identidade genérica; nome, idioma, fuso, categorias, fontes, integrações e preferências editoriais pertencem ao canal quando aplicável. Não há canal ou nicho inicial embutido no produto.

O master cria canais e usuários, atribui um ou mais canais e pode administrar o workspace inteiro. O usuário padrão recebe uma linha `channel_members` para cada canal autorizado e administra integralmente esses canais; não cria usuários nem canais. A interface permite selecionar apenas entre canais autorizados. A seleção não substitui a checagem de autorização no servidor.

## Dados e relacionamentos

Entidades com `channel_id` direto devem ser consultadas e autorizadas por canal. Entidades descendentes sem essa coluna podem derivar o canal pelo pai, mas devem fazê-lo com joins e constraints que provem que toda a cadeia pertence ao mesmo canal. Para as tabelas de alto tráfego ou policy simples, adicionar `channel_id` com FK composta (por exemplo `(workspace_id, channel_id)`) para que a coluna redundante seja consistente.

`sources` passa de escopo workspace para canal. Se uma fonte atual é usada por vários canais, criar uma cópia por canal e remapear categorias e referências de pautas; compartilhamento futuro deve ser uma feature explícita com regras e UI próprias. Não inferir que pertencer ao mesmo workspace autoriza compartilhar.

Storage deve usar caminho que identifique workspace e canal, por exemplo `<workspace_id>/<channel_id>/...`. As policies validam ambos contra membership e registro de asset. URLs assinadas, filas e cache também precisam carregar/validar canal. Cache sem canal pode misturar conteúdo de usuários diferentes.

## Impacto nos módulos existentes

- Navegação e `ContentContext`: canal ativo, canais disponíveis e papel no canal.
- Dashboard, pesquisa e fontes: filtrar por canal; pesquisa agendada pode iterar canais sob service role.
- Pautas, roteiros e geração: impedir referências cruzadas a fontes, categorias, scripts e cenas de outro canal.
- Biblioteca e produção: validar canal em asset, cena, job, vídeo e Storage.
- Publicações e Analytics: conta social, publicação, sessão e métricas associadas ao canal correto.
- Configurações: credenciais sociais, categorias e identidade por canal; gestão de membros fica no âmbito apropriado.
- Worker e crons: receber identificadores de jobs, derivar canal do registro confiável e validar relacionamentos antes de usar credenciais privilegiadas.

## Regras de integridade

Em cada relação, não basta que pai e filho compartilhem `workspace_id`: devem pertencer ao mesmo `channel_id`. Revisar constraints, RPCs `SECURITY DEFINER`, Server Actions e Route Handlers. IDs de canal recebidos do cliente são entrada não confiável. Remover todas as policies workspace-wide no cutover, porque policies permissivas se combinam por OR.

## Referências

- [Auditoria arquitetural](architecture-audit.md)
- [Autenticação e autorização](authentication-and-authorization.md)
- [Plano de migrations](migration-plan.md)
