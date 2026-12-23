# Salão dos 21

Base jogável da partida de 21 em um salão de fantasia, feita em **Godot 4.7**
(GL Compatibility). Por enquanto é só a mesa: você em primeira pessoa, dois
personagens nas pontas e a banca no centro. Poderes, visual novel e a
estrutura de 30 dias entram depois, por cima desta base.

O foco desta versão é a partida ser **responsiva e gostosa de jogar**: cartas
saem do baralho com movimento fluido, viram, abrem em leque na mão e levantam
no hover/toque; as fichas deslizam para o pote e do pote para quem ganhou.

## Como rodar e testar

### No editor do Godot

1. Abra o Godot 4.7 e importe a pasta do projeto (arquivo `project.godot`).
2. Aperte **F6/F5** para rodar a cena principal (`scenes/main.tscn`).

### Pela linha de comando

```bash
godot --headless --path . --import          # importa o projeto
godot --path .                              # roda o jogo
godot --headless --path . --script res://tests/test_rules.gd   # testes das regras
```

### No navegador (GitHub Pages)

O arquivo `.github/workflows/deploy-web.yml` exporta o jogo para Web e
publica no GitHub Pages a cada push na branch `main`. Para funcionar, o
repositório precisa estar com **Settings → Pages → Source: GitHub Actions**.
O link de teste fica em `https://<usuário>.github.io/salao-dos-21/`.

> Observação: esse workflow precisa ser adicionado manualmente pelo dono do
> repositório, porque o app do GitHub usado pela Aria não tem permissão de
> Workflows.

## Controles

| Ação        | Toque/clique        | Teclado          |
|-------------|---------------------|------------------|
| Começar     | botão na tela       | Espaço ou Enter  |
| Pedir carta | botão "Pedir carta" | H ou Espaço      |
| Parar       | botão "Parar"       | S ou Enter       |
| Sair da mesa| botão "Sair da mesa"| —                |

O layout é recalculado a partir do tamanho da tela (1280×720 de referência,
paisagem), então funciona em celular deitado e no PC.

## Regras provisórias desta base

- Todos começam com **1.000 fichas**.
- Cada rodada, você e os dois personagens apostam **50 fichas** (pote de 150).
  Não há escolha de valor de aposta nesta base.
- Baralho novo de 52 cartas, embaralhado a cada rodada. Duas cartas para
  cada um; a segunda carta da banca fica virada para baixo.
- Ás vale 11 ou 1, o que for melhor para a mão. Valete/Dama/Rei valem 10.
- Você joga primeiro (pedir/parar). Depois os personagens jogam em sequência:
  o da esquerda é mais agressivo (pede carta até ter 17), o da direita é mais
  cauteloso (para no 15). Por último a banca revela a carta e pede até ter 17.
- **Resolução:** vale o maior placar sem estourar entre os três personagens,
  comparado com a banca.
  - Se a banca tiver o maior placar, ou se todos os personagens estourarem,
    a banca leva o pote.
  - Se um ou mais personagens superarem a banca (ou a banca estourar), os
    vencedores dividem o pote **mais metade do pote de bônus**, pago pela banca.
  - Se houver empate com a banca no maior placar, os personagens empatados
    dividem só o pote, sem bônus.
  - Na divisão, o resto de fichas inteiras vai de 1 em 1 para os primeiros
    vencedores na ordem da mesa, para nenhuma ficha sumir.
- Quem ficar com menos de 50 fichas fica de fora das rodadas. Se restar só
  um personagem com fichas (mais a banca), a mesa encerra.
- Entre rodadas você pode **sair da mesa**; o jogo mostra suas fichas finais
  e o lucro acima dos 1.000 iniciais.

Os nomes na tela (Banca, Vermelho, Cinza) são provisórios, só para testar.

## Estrutura

- `scenes/main.tscn` — cena principal (mesa).
- `scripts/main.gd` — fluxo da partida, layout, cenário e animações.
- `scripts/card.gd` — carta desenhada em código (frente, verso, hover, flip).
- `scripts/chip.gd` — ficha desenhada em código.
- `scripts/rules.gd` — regras puras (valor da mão, resolução/pagamentos),
  sem dependência de nós, para poder testar isolado.
- `tests/test_rules.gd` — testes das regras (vitória com bônus, banca vence,
  empates, todos estouram, ás soft/hard, conservação de fichas).
