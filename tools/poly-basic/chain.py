# chain.py <map> <objdump> <target-regex> -- shortest kept-section path from _start to a target
import re,sys,subprocess,collections
mp,OD,tgt=sys.argv[1],sys.argv[2],re.compile(sys.argv[3])
m=open(mp).read(); m=m[m.index('Linker script and memory map'):]
kept=set(); objs=set()
for sec,src in re.findall(r'^ (\.\S+)\s*\n?\s+0x[0-9a-f]+\s+0x[0-9a-f]+\s+(\S+)',m,re.M):
    kept.add((src,sec)); objs.add(src)
def members(src):
    mm=re.match(r'(.*)\((.*)\)$',src)
    return mm.groups() if mm else (src,None)
defs={}; refs=collections.defaultdict(set)
ar_cache={}
for src in objs:
    a,mem=members(src)
    try:
        if mem:
            out=subprocess.run([OD,'-rt',a],capture_output=True,text=True).stdout
            parts=re.split(r'\n(?=\S+\.o:\s+file format)',out); txt=None
            for p in parts:
                if p.startswith(mem+':') or ('\n'+mem+':') in p[:200]: txt=p;break
            if txt is None: continue
        else:
            txt=subprocess.run([OD,'-rt',src],capture_output=True,text=True).stdout
    except Exception: continue
    for l in txt.splitlines():
        t=re.match(r'^[0-9a-f]+ (.{7}) (\S+)\s+[0-9a-f]+\s+(\S+)$',l)
        if t and t.group(2)!='*UND*' and t.group(2).startswith('.'):
            if True:
                defs.setdefault(t.group(3),[]).append((src,t.group(2)))
    cur=None
    for l in txt.splitlines():
        r=re.match(r'RELOCATION RECORDS FOR \[(.*)\]:',l)
        if r: cur=r.group(1); continue
        r=re.match(r'^[0-9a-f]+ \S+\s+(\S+)$',l)
        if r and cur:
            s=re.sub(r'[+-]0x[0-9a-f]+$','',r.group(1))
            refs[(src,cur)].add(s)
def node_of(sym,frm):
    c=defs.get(sym,[])
    c=[x for x in c if x in kept]
    same=[x for x in c if x[0]==frm[0]]
    return (same or c or [None])[0]
start=[x for x in defs.get('_start',[])]+[k for k in kept if k[1].startswith(('.init_array','.ctors'))]
print('# defs',len(defs),'refs',len(refs),'kept',len(kept),'start',start[:3],file=sys.stderr)
prev={s:None for s in start}; q=collections.deque(start); hit=None
while q:
    n=q.popleft()
    if tgt.search(n[1]) or tgt.search(n[0]): hit=n;break
    for s in refs.get(n,()):
        if s.startswith('.'):  # section symbol
            nx=(n[0],s) if (n[0],s) in kept else None
        else: nx=node_of(s,n)
        if nx and nx not in prev: prev[nx]=n; q.append(nx)
path=[]
while hit: path.append(hit); hit=prev[hit]
for src,sec in reversed(path): print('  ',re.sub(r'.*/','',src).replace('libspinel_rt_esp32.a(',''),sec)
