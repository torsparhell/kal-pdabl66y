#!/bin/bash
# Tegner alle motivene i ro på ett ark, så de kan ses på før de legges ut:  bash hjem-rn/smart/motiver/prove/ark.sh ut.html [id id …]
# Ta bilde: google-chrome --headless --no-sandbox --screenshot=ark.png --window-size=1360,2400 ut.html
set -euo pipefail
UTFIL=$(realpath -m "$1"); shift; cd "$(dirname "$0")"; RN="$PWD/../../.."; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp ../*.tsx ../velg.ts "$T/"; rm "$T/Motiv.tsx"; ln -s "$RN/node_modules" "$T/node_modules"; echo '{"type":"commonjs"}' > "$T/package.json"
node - "$T" "$UTFIL" "$@" <<'J'
const fs=require('fs'),path=require('path'),M=require('module'),[,,T,ut,...bare]=process.argv,ts=require(T+'/node_modules/typescript');
for(const f of fs.readdirSync(T))if(/\.tsx?$/.test(f))fs.writeFileSync(path.join(T,f.replace(/\.tsx?$/,'.js')),ts.transpileModule(fs.readFileSync(path.join(T,f),'utf8'),{compilerOptions:{module:'commonjs',target:'es2022',jsx:'react-jsx',esModuleInterop:true}}).outputText);
const gml=M._load;M._load=(n,...a)=>n==='react-native-svg'?{Circle:'circle',Ellipse:'ellipse',G:'g',Path:'path',Rect:'rect'}:gml(n,...a);
const kebab=k=>k.replace(/[A-Z]/g,c=>'-'+c.toLowerCase());
const tegn=e=>e==null||e===false?'':Array.isArray(e)?e.map(tegn).join(''):typeof e!=='object'?String(e):typeof e.type==='function'?tegn(e.type(e.props)):typeof e.type==='symbol'?tegn(e.props.children):`<${e.type} ${Object.entries(e.props).filter(([k,v])=>k!=='children'&&v!=null).map(([k,v])=>`${kebab(k)}="${v}"`).join(' ')}>${tegn(e.props.children)}</${e.type}>`;
const {SCENER,togtur}=require(T+'/scener.js'),{ORD}=require(T+'/velg.js');
for(const [m] of ORD)if(!SCENER[m])throw Error('Ordene peker på et motiv som ikke finnes: '+m);
const l=[...Object.entries(SCENER),['togtur 10',togtur(10)],['togtur 3',togtur(3)],['togtur 1',togtur(1)]].filter(([k])=>!bare.length||bare.includes(k));
fs.writeFileSync(ut,`<body style="margin:8px;background:#0b0e18;color:#fff;font:13px sans-serif;display:grid;grid-template-columns:repeat(4,320px);gap:10px 14px">`+l.map(([k,s])=>`<div><svg width=320 height=96 viewBox="0 0 320 96" style="background:${s.bg};border-radius:14px;display:block">${s.lag.filter(x=>x.b?.slag!=='opp').map(x=>tegn(x.t)).join('')}</svg>${k}</div>`).join(''));
console.log(l.length+' motiver');
J
