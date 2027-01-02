# The eight statues and the five jokes ("joke": true, the third row, secret until won): one list for the shelf, the menu page, the "you won" scene and the counting (trophies.gd). Order = order on the shelf.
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
	{"id": "fecal", "joke": true, "type": "statue_fecal_2", "title": "Fecal statue", "text": "4 misses unclogging a toilet in one go", "caption": "With great power comes great responsibility, with great duty comes shitty execution."},
	{"id": "bum", "joke": true, "type": "statue_bum_1", "title": "Lazy bum", "text": "4 tasks failed in one night", "caption": "Is this even your party?"},
	{"id": "alcoholic", "joke": true, "type": "statue_alcoholic_3", "title": "Alcoholic", "text": "3 blackouts in one night", "caption": "You would think he would get it after the first two times."},
	{"id": "loser", "joke": true, "type": "statue_loser_3", "title": "Straight up loser", "text": "Lost 2 beer pongs or got stacked 4 times", "caption": "Man hit that shit!"},
	{"id": "death", "joke": true, "type": "statue_death_1", "title": "Death of the party", "text": "Bar left empty for over 1 minute 30", "caption": "Don't restock the bar for more than 1:30 mins."},
]
