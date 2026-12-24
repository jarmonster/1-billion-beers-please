# What belongs to one player alone (Net.state(player)). party.gd and jobs.gd show the fields of Net.who() under their old names
# (party.drunk, jobs.busy ...), so code that serves "the" player reads and writes the right one. Fun and danger stay in party.gd.
extends RefCounted

var id := 1              # peer id, 1 = host (and solo)
var drunk := 0.0
var stress := 0.0
var aura := 0.0          # -100..100
var meltdown := false
var hit_drunk := false   # full: the blackout waits for a free stage
var stage := ""          # who has this player's stage (party.gd take_stage)
var easy := false
var busy := false        # a minigame runs for them (jobs.gd)
var locked := false      # tied to a job: no phone, no pockets
var current: Node = null # the running game (Net's RemoteGame on the host for a friend's)
var challenged := false
var seen := []           # what their computer was told last (net.gd)
