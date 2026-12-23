extends SceneTree
## Testes das regras puras. Rodar com:
##   godot --headless --path . --script res://tests/test_rules.gd

const Rules := preload("res://scripts/rules.gd")

var failures := 0


func _init() -> void:
	_test_hand_values()
	_test_resolution()
	if failures == 0:
		print("PASS: todos os testes de regras passaram.")
		quit(0)
	else:
		printerr("FAIL: %d teste(s) falharam." % failures)
		quit(1)


func _check(label: String, actual, expected) -> void:
	if actual == expected:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FALHOU  %s: esperado %s, veio %s" % [label, str(expected), str(actual)])


func _card(rank: int, suit := 0) -> Dictionary:
	return {"rank": rank, "suit": suit}


func _test_hand_values() -> void:
	print("Valores de mão:")
	_check("10 + 7 = 17", Rules.hand_value([_card(10), _card(7)]), 17)
	_check("K + Q = 20", Rules.hand_value([_card(13), _card(12)]), 20)
	_check("A + K = 21 (soft)", Rules.hand_value([_card(1), _card(13)]), 21)
	_check("A + 6 = 17 (soft)", Rules.hand_value([_card(1), _card(6)]), 17)
	_check("A + 6 + 9 = 16 (ás vira 1)", Rules.hand_value([_card(1), _card(6), _card(9)]), 16)
	_check("A + A + 9 = 21", Rules.hand_value([_card(1), _card(1, 1), _card(9)]), 21)
	_check("A + A + A + 8 = 21", Rules.hand_value(
			[_card(1), _card(1, 1), _card(1, 2), _card(8)]), 21)
	_check("10 + 9 + 5 estourou (24)", Rules.hand_value([_card(10), _card(9), _card(5)]), 24)
	_check("baralho tem 52 cartas", Rules.make_deck().size(), 52)


func _test_resolution() -> void:
	print("Resolução da rodada (pote de 150 = 3 apostas de 50):")

	# Jogador vence a banca: pote 150 + bônus de 75 = 225.
	var r := Rules.resolve([18, 20, 17], 19, 150)
	_check("vitória: tipo", r["type"], "vitoria")
	_check("vitória: bônus é metade do pote", r["bonus"], 75)
	_check("vitória: vencedor recebe 225", r["payouts"], [0, 225, 0])
	_check("vitória: banca não recebe nada", r["dealer_payout"], 0)

	# Banca estoura e alguém tem mão válida: também é vitória com bônus.
	r = Rules.resolve([16, 18, 25], 24, 150)
	_check("banca estourou: tipo", r["type"], "vitoria")
	_check("banca estourou: maior mão válida recebe 225", r["payouts"], [0, 225, 0])

	# Banca com maior placar: leva o pote inteiro, sem bônus.
	r = Rules.resolve([18, 19, 17], 20, 150)
	_check("banca vence: tipo", r["type"], "banca")
	_check("banca vence: leva 150", r["dealer_payout"], 150)
	_check("banca vence: ninguém recebe", r["payouts"], [0, 0, 0])

	# Todos estouram (mesmo a banca estourando): banca leva o pote.
	r = Rules.resolve([22, 25, 23], 24, 150)
	_check("todos estouram: tipo", r["type"], "banca")
	_check("todos estouram: banca leva 150", r["dealer_payout"], 150)

	# Empate com a banca no maior placar: divide o pote, sem bônus.
	r = Rules.resolve([19, 20, 17], 20, 150)
	_check("empate com a banca: tipo", r["type"], "empate_banca")
	_check("empate com a banca: sem bônus", r["bonus"], 0)
	_check("empate com a banca: empatado recebe o pote", r["payouts"], [0, 150, 0])

	# Dois personagens empatam entre si acima da banca:
	# (150 + 75) / 2 = 112 com resto 1 para o primeiro na ordem da mesa.
	r = Rules.resolve([20, 20, 17], 19, 150)
	_check("empate entre personagens: tipo", r["type"], "vitoria")
	_check("empate entre personagens: 113 + 112 conserva as fichas",
			r["payouts"], [113, 112, 0])

	# Dois empatam com a banca: 150 / 2 = 75 para cada, sem bônus.
	r = Rules.resolve([20, 17, 20], 20, 150)
	_check("dois empatam com a banca: 75 para cada", r["payouts"], [75, 0, 75])

	# Só dois apostaram (um ficou de fora): pote 100, bônus 50.
	r = Rules.resolve([19, 18], 17, 100)
	_check("dois apostadores: vencedor recebe 150", r["payouts"], [150, 0])

	# Conservação em todos os cenários acima já está implícita nos valores;
	# um caso ímpar qualquer para garantir que nada some:
	r = Rules.resolve([21, 21, 21], 20, 151)
	var total: int = r["dealer_payout"]
	for payout in r["payouts"]:
		total += payout
	_check("conservação: pagamentos = pote + bônus", total, 151 + r["bonus"])
