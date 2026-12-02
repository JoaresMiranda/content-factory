# Plano de rollback da evolução multi-channel

**Estado:** procedimento preventivo; nenhum banco recebeu estas migrations e nenhum deploy/cutover foi executado.

## Pré-condições antes de qualquer aplicação

1. Confirmar schema, histórico de migrations e políticas RLS do projeto remoto.
2. Fazer snapshot restaurável do banco e confirmar o procedimento de recuperação.
3. Preservar cópia privada dos objetos Storage e testar leitura/restauração.
4. Aplicar primeiro em banco local ou staging descartável e validar backfill, RLS, RPCs, convites e worker.
5. Definir janela de manutenção e responsáveis por interromper worker e crons.

## Estratégia segura

As migrations criam tabelas/colunas e relacionamentos adicionais, copiam fontes compartilhadas por canal e substituem policies. Não remover colunas, tabelas ou dados legados durante a janela inicial. Se o deploy apresentar falha, reverter o deploy da aplicação para a versão anterior e interromper operações novas enquanto a equipe avalia os dados.

Não executar rollback SQL automático que apague as novas tabelas ou colunas: `channel_members`, convites, logs, fontes clonadas e tokens podem já conter informação válida. A reversão do banco deve ser um forward-fix revisado ou restauração do snapshot, com downtime planejado e confirmação de perda/recuperação de dados posteriores ao backup.

## Procedimento de incidente

1. Desabilitar temporariamente novas autenticações/convites e pausar worker/crons, sem apagar credenciais.
2. Coletar logs sanitizados; nunca incluir tokens OAuth, token de convite ou chaves de serviço.
3. Reverter o deploy da aplicação se a incompatibilidade estiver no código.
4. Comparar estado real com o snapshot e decidir entre correção aditiva e restauração.
5. Se restaurar, recuperar também Storage e alinhar os secrets OAuth no ambiente; invalidar sessões de convite emitidas após o snapshot.
6. Retomar worker/crons somente após confirmar que jobs/publicações e canais estão consistentes.

## Limites atuais

Não há backup remoto confirmado, migrations não foram executadas e não há validação de restore. Portanto, nenhum rollback de produção pode ser considerado pronto até que esses três itens sejam exercitados em staging.
