#!/bin/bash
# Sier hvilken tegning hver tittel får:  bash hjem-rn/smart/motiver/prove/ord.sh titler.txt [egne.json]
# titler.txt har én tittel per linje og skal ALDRI ligge i repoet (det er offentlig). egne.json er innholdet i raden smart.motivord.
set -euo pipefail
A=$(realpath "$1"); B=${2:+$(realpath "$2")}; cd "$(dirname "$0")"
node -e '
const fs=require("fs"),ts=require("../../../node_modules/typescript"),m={exports:{}};
new Function("module","exports",ts.transpileModule(fs.readFileSync("../velg.ts","utf8"),{compilerOptions:{module:"commonjs",target:"es2022"}}).outputText)(m,m.exports);
const e=process.argv[2]?JSON.parse(fs.readFileSync(process.argv[2],"utf8")):{};
for(const t of new Set(fs.readFileSync(process.argv[1],"utf8").split("\n").map(x=>x.trim()).filter(Boolean)))console.log((m.exports.motivFor(t,e)??"INGEN").padEnd(12)+t);' "$A" "$B"
