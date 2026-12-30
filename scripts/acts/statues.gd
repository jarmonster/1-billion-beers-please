# The eight statues: one list for the shelf, the menu page, the "you won" scene and the counting (trophies.gd). Order = order on the shelf.
# text: how it is won. caption: what the menu page says about it once it is won.
extends RefCounted

const LIST := [
	{"id": "guanyin", "type": "statue_guanyin_5", "title": "Guanyin with 100 hands", "text": "30 guests served in one night", "caption": "Mercy dispensed in plastic cups."},
	{"id": "saint", "type": "statue_saint_4", "title": "Saint", "text": "Survived without a drink or a cigarette", "caption": "You saw everything. Unfortunately."},
	{"id": "blacklung", "type": "statue_blacklung_4", "title": "Black lung", "text": "6 cigarettes in one night", "caption": "Best networker on the back steps."},
	{"id": "combostar", "type": "statue_combostar_6", "title": "Combo star", "text": "6 in a row at beer pong or rage cage", "caption": "Peak athleticism on a folding table."},
	{"id": "pacifist", "type": "statue_pacifist_6", "title": "Pacifist", "text": "3 fights stopped in one night", "caption": "The security deposit lives another day."},
	{"id": "dirtydancing", "type": "statue_dirtydancing_6", "title": "Dirty dancing", "text": "18 hits in a row in a dance for two", "caption": "The ceiling fan survived the lift."},
	{"id": "ironliver", "type": "statue_ironliver_4", "title": "Iron liver", "text": "5 minutes very drunk, no blackout", "caption": "Medical science declines to comment."},
	{"id": "diplomat", "type": "statue_diplomat_4", "title": "Diplomat", "text": "Only good conversations, no fight", "caption": "Peace achieved through polite nodding."},
]
