# Experimento A · feedback, treino e reinício

**Referência** · V2 Godot em `main`, commit `949da22`. **Entrega** · branch `experimento/feedback-e-treino`, com pacote Android de teste `com.orbita.infinita.spike.gameplay`.

## O que mudou

| Fluxo | Implementação |
| --- | --- |
| Treino | Atalho **Treinar** no menu. Duas chegadas em planetas estáticos, com instruções e possibilidade de repetir ou voltar ao menu. Usa o integrador da viagem normal. Boosters, escudos do inventário, saldo, recorde, missões, contador de viagens e anúncios ficam fora do treino. |
| Mira e lançamento | Potência em percentual e barra. A previsão usa texto e um marcador para pouso, impacto ou trajetória em aberto. O som de lançamento responde à potência. |
| Pouso e combo | Pousos normais e perfeitos têm anéis e sons distintos. O aviso de combo pode aparecer junto ao recorde; a Corrida Estelar mantém seu cronômetro visível em uma linha independente. |
| Resultado | A simulação guarda a causa final da derrota: impacto com tipo de entidade, mina ou saída da área. A tela mostra o motivo, pousos, perfeitos, melhor combo, poeira obtida e situação do recorde. O reinício segue em uma ação. |
| Ajustes | Volume, movimento reduzido, efeitos luminosos e vibração opcional no Android. Reduzir movimento remove partículas do lançamento e deixa estático o anel de confirmação. Potência, previsão e mensagens continuam legíveis. |

Física, limiar de pouso perfeito, recompensa, progressão, regras de anúncios e rotas da partida normal usam a mesma base. Causas de derrota e melhor combo descrevem a viagem em memória. O save passa a guardar as novas preferências, com valores padrão para jogadores existentes.

## Verificação e avaliação

- As 58 verificações headless da V2 passaram. Elas cobrem potência e previsão no treino, dois pousos no integrador real, derrota e retry, abandono durante mira, isolamento do progresso, classificação da derrota, resumo, recuperação com escudo, continuação simulada e leitura das preferências.
- No Brave, o treino abriu pelo menu, o primeiro pouso foi concluído com arraste, uma saída da área de voo exibiu sua causa e o botão de repetir voltou ao início.
- O experimento fica separado da `main`. Rotas, melhorias temporárias, biomas e eventos adicionais permanecem nas fases seguintes do [backlog](AUDITORIA_GAMEPLAY.md).
- A próxima verificação física é executar a V2 de referência e este APK no MatePad em condições equivalentes. Medir intervalo p95/p99, retomada e resposta ao toque com feedback completo e reduzido. Validar vibração em um aparelho compatível. Os testes headless verificam estado e integração; o benchmark físico segue pendente.
- Na sessão qualitativa, observar se a pessoa encontra o treino, entende a potência e o risco e consegue explicar a causa da derrota. Comparar tempo até o primeiro pouso e reinício voluntário com a referência, seguindo o plano local da auditoria.
