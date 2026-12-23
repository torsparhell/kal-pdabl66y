#!/bin/bash
er() { if eval "$2"; then echo "ok: $1"; else echo "::error::$1"; exit 1; fi; }; del() { echo "=== $1"; }
del "batterilesingen med macOS sin egen bash"
cat > b.sh <<'B'
pmset() { [ -z "$P" ] || printf "Now drawing from '%s Power'\n -InternalBattery-0 (id=4653155)\t%s%%; discharging; 3:10 remaining present: true\n" "$K" "$P"; }
eval "$(grep '^strom()' ny/oppsett.sh)"; t() { K=$1 P=$2; strom $3 && r=ja || r=nei; [ $r = $4 ] || { echo "$* ga $r"; exit 1; }; }
t AC 5 20 ja; t Battery 100 20 ja; t Battery 20 20 ja; t Battery 19 20 nei; t Battery 15 15 ja; t Battery 14 15 nei; t Battery 9 15 nei; t Battery "" 15 nei
K=Battery P=63; eval "$(grep '^  echo "Strøm' ny/oppsett.sh)"
B
/bin/bash --version | head -1; er "batteri" '/bin/bash b.sh > b.txt; r=$?; cat b.txt; [ $r = 0 ] && [ "$(cat b.txt)" = "Strøm: på batteri 63%" ]'

echo "minne: $(sysctl -n kern.memorystatus_vm_pressure_level)"; eval "$(grep -E '^tors\(\)' ny/oppsett.sh)"; VI=" 88888 "; er "ser en jobb hos en annen bruker (denne prøven)" tors; VI=" $(id -u) "; er "regner ikke egne jobber med" '! tors'
pmset -g batt; echo "BATTERI STEMMER"
