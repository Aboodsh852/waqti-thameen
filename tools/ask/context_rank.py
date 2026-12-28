"""Three-way conditional ranking for local Arabic dictionary candidates."""
import json,re
from pathlib import Path
import numpy as np

def clean(s):
    return re.sub('[ً-ٰٟـ]','',s).translate(str.maketrans('أإآؤئىةٱ','اااوييها'))

def parts(t):
    return re.findall('[ء-ي]+',clean(t))

def simple(w):
    return re.sub('^[وفب]?ال(?=.{2})','',w)

def describe(word,query,rows,scores,heads):
    w=clean(word)
    tokens=parts(query)
    pos=next((i for i,t in enumerate(tokens) if simple(t)==w or t==w),-1)
    before=tokens[pos-1] if pos>=1 else ''
    after=tokens[pos+1] if 0<=pos<len(tokens)-1 else ''
    art=pos>=0 and tokens[pos]!=w
    cues=set(map(simple,tokens))-{w,'من','في','او','ما','لا','علي','ان','الي','هذا','هو','فلان','شي','كان','عن'}
    prep='من في الي علي عن مع بين قبل بعد تحت دون'.split()
    feats=[]
    for j,(r,score) in enumerate(zip(rows,scores)):
        head=clean(heads[str(r['i'])])
        verb=bool(re.search(r' ي[^ ]+،',head))
        text=clean(r['t'])
        words=parts(text)
        overlap=set(map(simple,words))&cues
        first=r['k']==0
        specialized=text.startswith('(')
        attached=bool(after in prep and (' '+after+' ') in (' '+head+' '))
        rel=float(score-max(scores))*12
        signal=[rel,j==0,j==1,first,min(r['k'],8)/8, min(len(words),18)/18,
                len(words)<3,verb,specialized,head.find('ّ')>=0,
                min(len(overlap),2),any(len(x)>3 for x in overlap),
                attached,word in r['w'],text.startswith('هو '),
                'جمع' in head, 'فلان' in words,words[:1]==['ما'], w in words]
        cross=[pos==0,art,before in prep,after in prep,len(tokens)==2,
               len(tokens)>=4,after.startswith('ال'),'فلان' in tokens,after in ('في','الي')]
        feats.append(signal+[a*b for a in cross for b in (verb,first,specialized,rel)])
    return np.asarray(feats,float)

def apply(model,word,context,rows,scores,heads):
    x=describe(word,context,rows,scores,heads)
    return np.argsort(-(x@model)).tolist()

def learn(x,y):
    w=np.zeros(x.shape[2])
    # Softmax likelihood over candidates from the same question.
    for i in range(180):
        z=x@w
        exp=np.exp(z-z.max(axis=1,keepdims=True))
        diff=exp/exp.sum(axis=1,keepdims=True)-y
        grad=np.einsum('ij,ijk->k',diff,x)/len(x)
        w-=.65*(grad+.002*w)
    return w

