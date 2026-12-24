"""Renders tool/ball.webp, the white ball of the bid button: everything on it is made here, without textures of others.

usage: blender -b --factory-startup --python-exit-code 1 --python tool/ball.py -- OUT.png SAMPLES
"""
import bpy as b, math, random, sys
from math import *
from mathutils import Vector,Quaternion
b.ops.wm.read_factory_settings(use_empty=True)
s=b.context.scene
s.render.engine='CYCLES'
p=b.context.preferences.addons['cycles'].preferences
p.compute_device_type='OPTIX'
for d in p.get_devices_for_type('OPTIX'): d.use=d.type=='OPTIX'
s.cycles.device='GPU'
s.cycles.samples=int(sys.argv[-1])
s.cycles.use_denoising=True
s.cycles.adaptive_threshold=.008
s.render.resolution_x=s.render.resolution_y=1024
s.render.film_transparent=True
s.render.image_settings.color_mode='RGBA'
s.render.filepath='//ball.png'
s.view_settings.view_transform='Khronos PBR Neutral'
s.world=b.data.worlds.new('studio')
s.world.color=(.145,.155,.19)
random.seed(384)
def mesh(name,verts,faces,mat):
 m=b.data.meshes.new(name);m.from_pydata(verts,[],faces);m.update()
 ob=b.data.objects.new(name,m);s.collection.objects.link(ob);m.materials.append(mat)
 for f in m.polygons:f.use_smooth=True
 return ob
def material(name):
 global nodes,links,bs,P
 m=b.data.materials.new(name);m.use_nodes=True
 nodes=m.node_tree.nodes;links=m.node_tree.links;bs=nodes.get('Principled BSDF')
 P=nodes.new('ShaderNodeTexCoord').outputs['Object']
 return m
def setin(n,i,v):
 if isinstance(v,b.types.NodeSocket):links.new(v,n.inputs[i])
 else:n.inputs[i].default_value=v
def node(t,ins,out=0,**args):
 n=nodes.new('ShaderNode'+t)
 for k,v in args.items():setattr(n,k,v)
 for i,v in ins.items():setin(n,i,v)
 return n.outputs[out]
def calc(op,x,y):return node('Math',{0:x,1:y},operation=op)
def add(x,y):return calc('ADD',x,y)
def mul(x,y):return calc('MULTIPLY',x,y)
def noise(sc,detail=3,v=None):return node('TexNoise',{'Vector':P if v is None else v,'Scale':sc,'Detail':detail,'Roughness':.65})
def ramp(x,a,b,c,d):
 n=nodes.new('ShaderNodeValToRGB');setin(n,0,x)
 for e,t,col in zip(n.color_ramp.elements,[a,b],[c,d]):e.position=t;e.color=(*col,1)
 return n.outputs[0]
def mix(x,a,b):return node('MixRGB',{0:x,1:a,2:b})
def bump(h,dist,n=None):
 i={'Height':h,'Strength':.7,'Distance':dist}
 if n is not None:i['Normal']=n
 return node('Bump',i)
N=64;step=tau/N
rows=[(sign*(.87+1.23*i),random.random(),sign) for sign in (-1,1) for i in range(3)]
leather=material('lacquered hide')
z=node('SeparateXYZ',{0:P},2)
band=node('Math',{0:z},operation='ABSOLUTE')
fine=noise(5,2)
grain=noise(2.1,4)
pores=node('TexVoronoi',{'Vector':P,'Scale':3.3})
h=add(mul(grain,.62),add(mul(fine,.26),mul(pores,.32)))
col=ramp(add(mul(noise(.24),.6),mul(h,.4)),.32,.72,(.64,.63,.59),(.95,.95,.926))
col=mix(ramp(band,.115,.46,(1,1,1),(0,0,0)),col,(.21,.185,.15,1))
theta=calc('ARCTAN2',node('SeparateXYZ',{0:P},1),node('SeparateXYZ',{0:P},0))
for zz,off,sign in rows:
 x=mul(add(node('Math',{0:add(mul(theta,1/step),.5-off)},operation='FRACT'),-.5),3.54)
 y=add(z,-zz)
 rr=add(mul(x,x),mul(y,y))
 col=mix(ramp(rr,.025,.32,(.94,)*3,(0,)*3),col,(.138,.118,.098,1))
wear=noise(.49,5)
for pos,shade in [((-15,-31,10),(.36,.34,.15,1)),((17,-30,-10),(.41,.305,.18,1)),((6,-20,29),(.47,.415,.32,1))]:
 dist=node('VectorMath',{0:P,1:pos},1,operation='DISTANCE')
 mask=ramp(add(add(mul(dist,.033),mul(wear,.74)),mul(fine,.26)),.42,.61,(.8,)*3,(0,)*3)
 col=mix(mask,col,shade)
v=node('VectorMath',{0:P,1:(.105,2,3)},operation='MULTIPLY')
scratch=noise(1.6,2,v)
col=mix(ramp(add(mul(scratch,.72),mul(wear,.28)),(.62),.749,(0,)*3,(.62,)*3),col,(.36,.32,.26,1))
setin(bs,'Base Color',col)
normal=bump(h,.076,bump(noise(.42),.095))
setin(bs,'Normal',normal);setin(bs,'Roughness',add(.27,mul(grain,.36)))
setin(bs,'Coat Weight',.42);setin(bs,'Coat Roughness',.175);setin(bs,'Coat Normal',normal)
thread=material('waxed cord')
setin(bs,'Base Color',ramp(noise(5),.26,.75,(.48,.46,.41),(.84,.83,.78)))
setin(bs,'Roughness',.56);setin(bs,'Normal',bump(noise(12),.04))
def G(t):return exp(-t*t)
def relief(z):
 u=abs(z)
 return .88*G(u/3.65)+.31*G((u-.56)/.55)-.58*G(u/.19)-.095*G((u-4.25)/.54)
def point(t,z,r):
 a=sqrt(1296-z*z)*r/36;z=z*r/36
 return Vector((a*cos(t),a*sin(t),z))
verts=[];faces=[]
M=N*16
zs=[36*sin(i*pi/720) for i in range(-359,360) if abs(36*sin(i*pi/720))>5]+[i/12 for i in range(-60,61)]
for j,z in enumerate(sorted(zs)):
 for k in range(M):
  t=k*tau/M
  r=36+relief(z)+.048*sin(6*t+z*.3)*G(z/10)
  if abs(z)<5:
   for zz,off,sign in rows:
    a=((k/16-off+.5)%1-.5)*3.54
    r-=.31*G(a/.42)*G((z-zz)/.46)+.042*G((z-zz)/.49)
  q=sqrt(1296-z*z)*sin(t+(1.13 if z>0 else 2.13))
  r-=(.15*G(q/.15)+.085*G(q/.64))*(1-G(z/4))
  verts.append(point(t,z,r))
  if j:
   a=j*M+k;c=j*M+(k+1)%M
   faces.append((a-M,c-M,c,a))
faces.extend([tuple(reversed(range(M))),tuple(range(len(verts)-M,len(verts)))])
mesh('Panels',verts,faces,leather)
verts=[];faces=[]
for zz,off,sign in rows:
 for k in range(N):
  t0=(k+off)*step
  phase=random.random()*tau
  dz=random.uniform(-.088,.088)
  def center(u):
   t=t0+u*step
   z=zz+dz+sign*.62*(u-.5)
   lift=.165+.096*sin(pi*u)-.66*(2*u-1)**8
   return point(t,z,36+relief(z)+lift+.048*sin(6*t+z*.3))
  for j in range(49):
   u=j/48;C=center(u)
   A=(center(u+.001)-center(u-.001)).normalized()
   B=A.cross(C).normalized();D=A.cross(B)
   base=len(verts)
   for i in range(20):
    a=tau*i/20
    rad=(.342+.036*cos(4*a-6*tau*u+phase))*(1-.18*(2*u-1)**6)
    verts.append(C+rad*(cos(a)*B+sin(a)*D))
    if j:
     l=base+i;m=base+(i+1)%20
     faces.append((l-20,m-20,m,l))
mesh('Six rows',verts,faces,thread)
# Seen from this far below the seam, it lies near the edge and leaves the middle to the price.
low=radians(50)
b.ops.object.camera_add(location=(0,-295*cos(low),-295*sin(low)))
cam=s.camera=b.context.object
cam.rotation_euler=((-cam.location).to_track_quat('-Z','Y')@Quaternion((0,0,1),radians(226))).to_euler()
cam.data.lens=136
def light(pos,size,power,color):
 b.ops.object.light_add(type='AREA',location=cam.rotation_euler.to_matrix()@Vector(pos))
 ob=b.context.object;ob.rotation_euler=(-ob.location).to_track_quat('-Z','Y').to_euler()
 ob.data.shape='DISK';ob.data.size=size;ob.data.energy=power;ob.data.color=color
light((-68,88,85),85,174000,(1,.965,.925))
light((78,31,-53),66,132000,(.8,.89,1))
light((39,-42,92),86,32000,(.81,.88,1))
light((-51,77,64),26,12500,(1,.985,.965))
import os
s.render.filepath=os.path.abspath(sys.argv[-2])
b.ops.render.render(write_still=True)
