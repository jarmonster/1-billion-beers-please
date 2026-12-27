# The final score of a night in three acts, 0..100. Figures as the party keeps them (party.gd); drunk counts up to 100.
# Danger and stress count only in part here (the score screen shows them so); Marc's eviction goes by the full danger.
extends RefCounted

const DANGER := 0.5     # share of danger that counts against the night
const STRESS := 0.25    # ... and of stress
const AURA := 0.2       # points per point of aura

static func count(fun: float, drunk: float, danger: float, stress: float, aura: float) -> int:
	return clampi(roundi((fun + minf(drunk, 100.0) - danger * DANGER - stress * STRESS) / 2.0 + aura * AURA), 0, 100)
