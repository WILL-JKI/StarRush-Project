extends Node
## Vida/fases do Destroyer: HP atual/máximo, fase atual e a regra de
## transição (fase 2 ao cair para o limiar, com refill feito pela transição).

enum DamageOutcome {
	NONE,
	PHASE_TWO,
	DEFEATED,
}

var max_hp: float = 26000.0
var current_hp: float = 26000.0
var phase: int = 1


func configure(initial_max_hp: float) -> void:
	max_hp = initial_max_hp
	current_hp = max_hp
	phase = 1


func reset_health() -> void:
	phase = 1
	current_hp = max_hp


func apply_multiplier(multiplier: float) -> void:
	max_hp *= multiplier
	current_hp = max_hp


## Aplica dano e diz ao controlador o que aconteceu. Dano letal ainda na
## fase 1 cruza o limiar e dispara a fase 2 (comportamento original);
## só na fase 2 o HP zerado derrota o boss.
func apply_damage(amount: float, phase2_threshold: float) -> DamageOutcome:
	current_hp = maxf(0.0, current_hp - amount)
	if phase == 1 and current_hp <= max_hp * phase2_threshold:
		return DamageOutcome.PHASE_TWO
	if current_hp <= 0.0:
		return DamageOutcome.DEFEATED
	return DamageOutcome.NONE


## Marca o início da fase 2 e devolve o HP do momento da transição,
## usado para interpolar o refill até o máximo.
func begin_phase_two() -> float:
	phase = 2
	return current_hp
