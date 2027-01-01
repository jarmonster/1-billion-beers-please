#!/bin/bash
# Turns the captures into docs/readme/: PNGs at 2x (nearest neighbour), the endings grid and the GIFs.
# usage: make_pictures.sh <raw dir of capture.gd> <dir with <ending>/ frame folders of splash_shot.gd> <survived frames dir>
# The other GIFs come from previews/*.mp4 (scripts/tools/clip.gd): left half = the view from outside.
set -e
raw=$1; splash=$2; surv=$3
root="$(cd "$(dirname "$0")/../../.." && pwd)"; out="$root/docs/readme"
png() { ffmpeg -v error -y -i "$raw/$1.png" -vf scale=640:480:flags=neighbor "$out/$2.png"; }
png menu_title title
png menu_difficulty menu_difficulty
png house_a house
png attic_b attic
png hud_attic hud
png hud_bad hud_bad
png phone phone_chat
png talk_a talk
png door_card shot_table
png kid_card kid_card
png bar_a bar_shift
png pong_1 beer_pong
png cage_a rage_cage
png fight_b fight
png drunk drunk
png police_07 police
png ambulance_05 ambulance
png mates flatmates
# the three acts (acts.gd; the stairs: tasks/acts/carry.gd --shots, the shelf: previews/acts/shelf_1_a.png)
png acts_menu acts_menu
png acts_mess_0 acts_cleanup
png acts_marc_0 acts_marc
png acts_score acts_score
# one late frame of every ending, 3 x 2
in=(); for v in survived_1 busted_1 wasted_1 lame_2 boooooring_2 wack_1; do in+=(-i "$(ls "$splash/$v"/*.png | tail -2 | head -1)"); done
ffmpeg -v error -y "${in[@]}" -filter_complex "[0][1][2][3][4][5]xstack=inputs=6:layout=0_0|320_0|640_0|0_240|320_240|640_240" -frames:v 1 "$out/endings.png"
# name  start  seconds  fps  colours: kept under 2 MB
gif() { n=$1; shift; ffmpeg -v error -y -ss "$1" -t "$2" "${@:5}" -vf "${crop}fps=$3,scale=320:240:flags=neighbor,scale=640:480:flags=neighbor,split[a][b];[a]palettegen=stats_mode=diff:max_colors=$4[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" -loop 0 "$out/$n.gif"; }
crop="crop=960:720:0:0,"
gif smoking 0 6 12 256 -i "$root/previews/smoking.mp4"
gif shot 0 5.2 12 256 -i "$root/previews/shot.mp4"
gif carry_crate 0 3.6 10 48 -i "$root/previews/carry_crate.mp4"
crop=""
gif survived 0 2.6 10 64 -framerate 10 -i "$surv/f_%03d.png"
gif fight_two 0.3 6.3 8 64 -i "$root/previews/beat2.mp4"
gif fight_four 0.3 6.3 8 64 -i "$root/previews/beat4.mp4"
gif police 0 4.2 10 64 -i "$root/previews/trailer/clips/police_arrest.mp4"
amb="$(mktemp -d)/ambulance.mp4"   # the car, then the hallway
ffmpeg -v error -y -i "$root/previews/trailer/clips/ambulance_ext.mp4" -i "$root/previews/trailer/clips/ambulance_lift.mp4" -filter_complex "[0:v][1:v]concat=n=2:v=1:a=0" -crf 8 "$amb"
gif ambulance 0 4.2 10 128 -i "$amb"
