const fs=require('fs'),path=require('path')
const data=path.resolve(__dirname,'../../ios/Resources')+path.sep
let html=fs.readFileSync(path.join(__dirname,'clock.html'),'utf8')
const url=(n,type)=>'data:'+type+';base64,'+fs.readFileSync(data+n).toString('base64')
for(let [k,v] of Object.entries({PLEX:'plex',BOLD:'plexbold',TITLE:'kingdom'}))html=html.replace('__'+k+'__',url('Fonts/'+v+'.ttf','font/ttf'))
for(let k of ['word','emblem','charity'])html=html.replace('__'+k.toUpperCase()+'__',url('Brand/'+k+'.png','image/png'))
let assets={},profiles={}
for(let file of fs.readdirSync(data+'glass'))if(file.endsWith('.webp'))assets[file.slice(0,-5)]=url('glass/'+file,'image/webp')
const src=fs.readFileSync(data+'../Focus/SandProfile.swift','utf8')
for(let k of ['peak','pit','wide'])profiles[k]=JSON.parse(src.split('let '+k+': [CGFloat] = ')[1].split(']')[0].trim().replace(/,$/,'')+']')
html=html.replace('__CLOCK__',()=>fs.readFileSync(path.join(__dirname,'clock.js'),'utf8')).replace('__ASSETS__',()=>JSON.stringify(assets)).replace('__PROFILES__',()=>JSON.stringify(profiles))
if(Object.keys(assets).length!==238||profiles.peak.length!==49||html.includes('__CLOCK__'))throw Error('Invalid assets')
fs.writeFileSync(process.argv[2] || 'Waqti-2.6.html',html, {flag:'wx'})
console.log(html.length,Object.keys(assets).length)
