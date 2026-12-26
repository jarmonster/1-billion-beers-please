# run.sh name every cols scale
cd /Users/deerman/Desktop/projects/game; H=/Users/deerman/.claude/jobs/9023fc81/tmp/house; N=$(echo $1 | tr a-z A-Z)
rm -rf $H/$N; tasks/quiet/godot.sh 300 --path . --fixed-fps 48 -s $H/$1.gd -- every=$2 2>&1 | grep -vE "leaked|Leaked|   at: (~|clean)|^$|Godot Engine|^Metal|PagedAllocator" | sort | uniq -c | sort -rn | head -14; ls $H/$N | wc -l
bash $H/sheet.sh $N ${3:-4} ${4:-1.25} ${5:-0} ${6:-999} ${7:-1}
