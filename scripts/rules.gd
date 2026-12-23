extends RefCounted
## Regras puras da partida (sem nós nem animação), para poder testar isolado.
##
## Uma carta é um Dictionary: {"rank": 1..13, "suit": 0..3}
## rank 1 = Ás, 11 = Valete, 12 = Dama, 13 = Rei.

const BET := 50
const START_STACK := 1000


static func make_deck() -> Array:
	var deck: Array = []
	for suit in range(4):
		for rank in range(1, 14):
			deck.append({"rank": rank, "suit": suit})
	return deck


## Valor da mão no 21. Ás vale 11 enquanto não estourar; depois vale 1.
static func hand_value(cards: Array) -> int:
	var total := 0
	var aces := 0
	for card in cards:
		var rank: int = card["rank"]
		if rank == 1:
			aces += 1
			total += 11
		elif rank >= 11:
			total += 10
		else:
			total += rank
	while total > 21 and aces > 0:
		total -= 10
		aces -= 1
	return total


static func is_bust(cards: Array) -> bool:
	return hand_value(cards) > 21


## Resolve a rodada.
##
## char_scores: placar de cada personagem que apostou (na ordem da mesa).
## Quem não participou da rodada não entra aqui; o chamador mapeia de volta.
## dealer_score: placar final da banca.
## pot: total apostado pelos personagens.
##
## Retorna Dictionary:
##   type: "banca" | "vitoria" | "empate_banca"
##   winners: índices (em char_scores) que recebem fichas
##   payouts: fichas que cada personagem recebe (mesmo tamanho de char_scores)
##   dealer_payout: fichas que vão para a banca
##   bonus: bônus pago pela banca (metade do pote, só em "vitoria")
##
## Conservação: sum(payouts) + dealer_payout == pot + bonus.
## Divisão inteira: o resto é distribuído de 1 em 1 para os primeiros
## vencedores na ordem da mesa, então nenhuma ficha some ou aparece.
static func resolve(char_scores: Array, dealer_score: int, pot: int) -> Dictionary:
	var payouts: Array = []
	payouts.resize(char_scores.size())
	for i in range(payouts.size()):
		payouts[i] = 0

	var best := -1
	for score in char_scores:
		if score <= 21 and score > best:
			best = score

	# Todos estouraram, ou a banca tem o maior placar válido: banca leva o pote.
	if best == -1 or (dealer_score <= 21 and dealer_score > best):
		return {
			"type": "banca",
			"winners": [],
			"payouts": payouts,
			"dealer_payout": pot,
			"bonus": 0,
		}

	var winners: Array = []
	for i in range(char_scores.size()):
		if char_scores[i] == best:
			winners.append(i)

	var bonus := 0
	var kind := "empate_banca"
	var total := pot
	if dealer_score > 21 or best > dealer_score:
		kind = "vitoria"
		bonus = pot / 2  # metade do pote; pote ímpar arredonda para baixo
		total = pot + bonus

	var share: int = total / winners.size()
	var remainder: int = total - share * winners.size()
	for w in range(winners.size()):
		var amount := share
		if remainder > 0:
			amount += 1
			remainder -= 1
		payouts[winners[w]] = amount

	return {
		"type": kind,
		"winners": winners,
		"payouts": payouts,
		"dealer_payout": 0,
		"bonus": bonus,
	}
