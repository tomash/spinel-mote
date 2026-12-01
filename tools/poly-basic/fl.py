import re,sys,collections
# float-attributed flash from a GNU ld map: per input object, kept .text/.rodata
mp=open(sys.argv[1]).read(); mp=mp[mp.index('Linker script and memory map'):]
obj=collections.Counter(); sym=collections.Counter()
for sec,size,src in re.findall(r'^ (\.\S+)\s*\n?\s+0x[0-9a-f]+\s+0x([0-9a-f]+)\s+(\S+)',mp,re.M):
    if not sec.startswith(('.text','.rodata','.srodata')): continue
    o=re.sub(r'.*/','',src); n=int(size,16)
    nm=sec.split('.',2)[-1] if sec.count('.')>=2 else ''
    obj[o]+=n; sym[(o,nm)]+=n
def isfl(o,nm):
    if 'sp_dtoa' in o: return True
    if o.startswith('libgcc') and not re.search(r'_(u?divdi3|u?moddi3|riscv_save_restore|clzsi2|clz)',o): return True
    m=re.search(r'\((lib[cm]_a-[^)]*)\)',o)
    if m and re.search(r'-(strtod|dtoa|mprec|gdtoa|fpclass|s_\w+|e_\w+|w_\w+|sf_\w+|ef_\w+|ldexp|frexp|scalbn|nan|nf_\w+|.*float.*|ecvt|fcvt|gcvt|modf|fabs|floor|ceil|fmod|log|exp|pow|sqrt)\.o',m.group(1)): return True
    if re.search(r'float|flt|dbl|double|pow10|dtoa|strtod|frexp|_f2s|shortest',nm,re.I): return True
    return False
fl=sum(n for (o,nm),n in sym.items() if isfl(o,nm))
top=collections.Counter()
for (o,nm),n in sym.items():
    if isfl(o,nm): top[(o.replace('libspinel_rt_esp32.a(','').rstrip(')'))+(':'+nm if nm else '')]+=n
print(fl, ' '.join(f'{k}={v}' for k,v in top.most_common(int(sys.argv[2]) if len(sys.argv)>2 else 6)))
