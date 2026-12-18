class_name Mulberry32
extends RefCounted
## Générateur de hasard DÉTERMINISTE (algorithme « mulberry32 », le même que le prototype web).
## Même numéro de départ = même suite de nombres, sur n'importe quel appareil.
## Tout est fait en entiers 32 bits pour que le résultat soit exactement le même partout.

const MASK := 0xFFFFFFFF

var _s := 0


func _init(p_seed: int) -> void:
	_s = p_seed & MASK


## Multiplication 32 bits (comme Math.imul en JavaScript), sans dépassement en 64 bits.
static func _imul(a: int, b: int) -> int:
	a &= MASK
	b &= MASK
	var lo := a * (b & 0xFFFF)
	var hi := ((a * (b >> 16)) & 0xFFFF) << 16
	return (lo + hi) & MASK


## Prochain nombre entre 0 (inclus) et 1 (exclu).
func next() -> float:
	_s = (_s + 0x6D2B79F5) & MASK
	var t := _imul(_s ^ (_s >> 15), 1 | _s)
	t = ((t + _imul(t ^ (t >> 7), 61 | t)) & MASK) ^ t
	return float((t ^ (t >> 14)) & MASK) / 4294967296.0
