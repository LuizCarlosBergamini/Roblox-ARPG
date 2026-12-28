"""Writes the exact FlashStep effect motion as JSON in Roblox axes, to replay it in Studio.

    blender -b --factory-startup -P art/tools/vfx/bake.py -- <out dir>

Bake.json: per half frame, each visible piece with stage, alpha, white, position, rotation, scale. Meshes.json: the shapes.
"""
import sys,json,re
src=open('art/tools/vfx/FlashStep.py',encoding='utf-8').read().rsplit('\nmain()',1)[0]
OUT=sys.argv[sys.argv.index('--')+1]
sys.argv=['x','--','t','Fire','close']
g={'__file__':__import__('os').path.abspath('art/tools/vfx/FlashStep.py'),'__name__':'bake'}
exec(compile(src,'FlashStep.py','exec'),g)
import bpy
from mathutils import Matrix
rec=[]; O=g['Stroke'].__init__; SH=g['Stroke'].show
def init(self,ob,images,tint):
    O(self,ob,images,tint); self.kind=images['ink'].name.split('_')[1]; rec.append(self); self.st=None
def show(self,stage,alpha=1.0,white=0.0):
    SH(self,stage,alpha,white); self.st=None if stage is None or alpha<=0 else (stage,round(alpha,2),round(white,2))
g['Stroke'].__init__=init; g['Stroke'].show=show
sc=g['Scene']('Fire'); sc.camera('close')
C=Matrix(((-1,0,0),(0,0,1),(0,1,0)))
meshes={}
def mesh(ob):
    me=ob.data; uv=me.uv_layers[0].data if me.uv_layers else None
    v=[[round(x,4) for x in C@p.co] for p in me.vertices]; t=[[0,0]]*len(v)
    if uv:
        for l in me.loops: t[l.vertex_index]=[round(x,4) for x in uv[l.index].uv]
    f=[]
    for p in me.polygons:
        q=list(p.vertices); f+=[[q[0],q[i],q[i+1]] for i in range(1,len(q)-1)]
    k=json.dumps([v,t,f]); 
    for n,(kk,_) in meshes.items():
        if kk==k: return n
    n='M%d'%len(meshes); meshes[n]=(k,{'v':v,'t':t,'f':f}); return n
def xf(ob):
    # returns position, rotation (row major) and scale in Roblox axes
    m=ob.matrix_world; r=m.to_3x3(); s=[c.length for c in r.col]
    R=Matrix([[r[i][j]/max(1e-9,s[j]) for j in range(3)] for i in range(3)])
    R=C@R@C.transposed(); p=C@m.translation
    return [round(x,3) for x in p]+[round(R[i][j],4) for i in range(3) for j in range(3)]+[round(s[0],3),round(s[2],3),round(s[1],3)]
things=[]
grey=g['rgb']('D9DEE6')
for s in rec: things.append((s.ob,{'mesh':mesh(s.ob),'kind':s.kind,'tint':'grey' if s.tint==grey else 'tint'},s))
def col(ob):
    n=ob.material_slots[0].material.node_tree.nodes; c=tuple(n['Emission'].inputs[0].default_value)
    return 'ink' if c[0]<0.05 else 'white' if min(c[:3])>0.95 else 'tint'
for ob in [x[0] for x in sc.shards]+[x[0] for x in sc.drops+sc.embers+sc.crumbs]: things.append((ob,{'mesh':mesh(ob),'kind':'flat','tint':col(ob)},None))
ts=[i/2 for i in range(-4,37)]; frames=[]
for t in ts:
    sc.at(t); bpy.context.view_layer.update(); fr=[]
    for i,(ob,_,s) in enumerate(things):
        if ob.hide_render: continue
        st=s.st if s else (0,1,0)
        if st is None: continue
        fr.append([i+1,*st,*xf(ob)])
    frames.append({'t':t,'o':fr})
view=[round(x,4) for x in C@(sc.view@g['V']((0,0,1)))]
json.dump({'things':[d for _,d,_ in things],'frames':frames,'view':view},open(OUT+'/Bake.json','w'),separators=(',',':'))
json.dump({k:v[1] for k,v in meshes.items()},open(OUT+'/Meshes.json','w'),separators=(',',':'))
print('BAKE',len(things),len(frames),max(len(f['o']) for f in frames),'meshes',len(meshes),view)
