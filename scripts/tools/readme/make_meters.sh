#!/bin/bash
# The README's moving pictures of meters, shot shift cards and co-op, all from films and previews that exist already:
#   meters.gd (fun danger drunk sweep), capture.gd (feel) and cards.gd have to have run into <raw>; previews/*.mp4 come from clip.gd.
# usage: make_meters.sh <raw dir>
set -e
raw=$1; root="$(cd "$(dirname "$0")/../../.." && pwd)"; out="$root/docs/readme"
pal() { echo "split[a][b];[a]palettegen=stats_mode=full:max_colors=$1[p];[b][p]paletteuse=dither=none:diff_mode=rectangle"; }
strip() { ffmpeg -v error -y -framerate 15 -i "$raw/$1/f_%03d.png" -vf "crop=iw:$2:0:ih-$2,scale=iw*$3:-1:flags=neighbor,$(pal 96)" -loop 0 "$out/$4.gif"; }   # set, height kept, scale, name
grid() {   # name, height, top, sets ...: three in a row
	n=$1; h=$2; y=$3; shift 3; in=(); f=""; t=""; lay=""; k=0
	for x in "$@"; do
		in+=(-framerate 15 -i "$raw/$x/f_%03d.png"); f+="[$k]crop=320:$h:0:$y[c$k];"; t+="[c$k]"
		lay+="${lay:+|}$((k % 3 * 320))_$((k / 3 * h))"; k=$((k + 1))
	done
	ffmpeg -v error -y "${in[@]}" -filter_complex "${f}${t}xstack=inputs=${k}:layout=${lay}[s];[s]$(pal 96)" -loop 0 "$out/$n.gif"
}
film() { ffmpeg -v error -y -ss "$2" -t "$3" -i "$root/previews/$1.mp4" -vf "fps=$4,scale=$5:240:flags=neighbor,scale=iw*$6:-1:flags=neighbor,$(pal "$7")" -loop 0 "$out/$8.gif"; }   # clip, start, seconds, fps, width, scale, colours, name
strip fun 124 3 meter_fun & strip danger 100 3 meter_danger & strip drunk 100 3 meter_drunk & strip sweep 122 4 meters_sweep & wait
grid meter_stress 200 40 stress0 stress1 stress2 & grid meter_aura 170 70 aura0 aura1 aura2 aura3 aura4 aura5 & wait
film dance_a 3 4 10 320 2 40 dance_lanes & film dance_c 3 4 10 320 2 40 dance_wall & wait
film duo_bar 0.5 6 10 642 1 128 duo_bar & film brawl 2 5 8 320 1 64 brawl & film drag 1 4 8 642 1 48 drag & film hand_clink 1 5 10 320 1 96 clink & wait
