"""Offline inference for the public SinaLab ArabGlossBERT classifier."""
import sys, re, json, hashlib
from functools import lru_cache
from pathlib import Path
root=Path(sys.argv[1])

import torch as t
import torch.nn.functional as F
from tokenizers import Tokenizer
t.set_num_threads(3)
t.set_num_interop_threads(1)
@lru_cache(maxsize=1)
def load():
    p=root/'pytorch_model.bin'
    with p.open('rb') as stream:
        if hashlib.file_digest(stream,'sha256').hexdigest()!='2fa84e731c261772813dd74bfff1e7cb73ff3acd8fbf06b558ef7e4ce4520bf5': raise ValueError('Wrong model')
    weights=t.load(p,map_location='cpu',weights_only=True,mmap=True)
    return weights
@t.inference_mode()
def forward(w,items):
    size=max(map(len,items))
    ids=t.tensor([x+[0]*(size-len(x)) for x in items])
    seg=((ids==3).long().cumsum(1)-(ids==3).long()).clamp_max(1)
    mask=(ids==0)[:,None,None,:].float()*-1e4
    def norm(x,n):
        return F.layer_norm(x,(768,),w[n+'.weight'],w[n+'.bias'],1e-12)
    def linear(x,n):
        return F.linear(x,w[n+'.weight'],w[n+'.bias'])
    h='bert.embeddings.'
    x=norm(w[h+'word_embeddings.weight'][ids]+w[h+'position_embeddings.weight'][:size]+w[h+'token_type_embeddings.weight'][seg],h+'LayerNorm')
    for i in range(12):
        b='bert.encoder.layer.'+str(i)+'.'
        q,k,v=[linear(x,b+'attention.self.'+a).reshape(len(items),size,12,64).transpose(1,2) for a in ('query','key','value')]
        y=F.scaled_dot_product_attention(q,k,v,attn_mask=mask).transpose(1,2).reshape(x.shape)
        x=norm(x+linear(y,b+'attention.output.dense'),b+'attention.output.LayerNorm')
        x=norm(x+linear(F.gelu(linear(x,b+'intermediate.dense')),b+'output.dense'),b+'output.LayerNorm')
    return linear(t.tanh(linear(x[:,0],'bert.pooler.dense')),'classifier')[:,1].tolist()
def prepare(tok,query,word,gloss,mode='tags'):
    plain=lambda s:re.sub('[ً-ٰٟـ]','',s)
    query=plain(query)
    word=plain(word)
    parts=list(re.finditer('[ء-ي]+',query))
    candidates=[m for m in parts if word in m[0] or word.endswith('ة') and word[:-1]+'ت' in m[0]]
    if not candidates:return None
    m=min(candidates,key=lambda x:len(x[0]))
    enc=lambda x:tok.encode(x,add_special_tokens=False).ids
    a=enc(query[:m.start()])[-28:]
    b=enc(query[m.end():])[:28]
    target=m[0]
    tags=([64000],[64001]) if mode=='tags' else (enc('[UNUSED0]'),enc('[UNUSED1]'))
    return [2]+a+tags[0]+enc(target)+tags[1]+b+[3]+enc(target+': '+plain(gloss))[:50]+[3]
def classify(rows,mode):
    tok=Tokenizer.from_file(str(root/'tokenizer.json'))
    w=load()
    todo=[]
    for i,r in enumerate(rows):
        r['scores']=[None]*len(r['choices'])
        for j,c in enumerate(r['choices']):
            ids=prepare(tok,r['q'],r['w'],c['definition'],mode)
            if ids:todo.append((len(ids),i,j,ids))
    todo.sort()
    for k in range(0,len(todo),8):
        batch=todo[k:k+8]
        for (_,i,j,_),score in zip(batch,forward(w,[x[-1] for x in batch])):
            rows[i]['scores'][j]=round(score,4)

    return rows
if __name__=='__main__':
    if hashlib.sha256((root/'tokenizer.json').read_bytes()).hexdigest()!='d9797bf02285035bba059782638b8c0aa130b7c2ca2d5dc2c30327586b3c773d':
        raise ValueError('Wrong tokenizer')
    for line in sys.stdin:
        row=json.loads(line)
        if len(row['choices'])>20 or len(row['q'])>2000 or len(row['w'])>40:
            raise ValueError('Unexpected input size')
        print(json.dumps(classify([row],'tags')[0]['scores'],allow_nan=False),flush=True)
