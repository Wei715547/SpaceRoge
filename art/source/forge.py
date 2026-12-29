"""Unit-radius glTF toolbox. +Y up, +Z toward the camera. Requires NumPy."""
import numpy as np
from math import cos, sin, pi, radians
import json,struct,argparse
from pathlib import Path
ROOT = Path(__file__).resolve().parent
TAU = 2*pi

def unit(v):
    return v/max(np.linalg.norm(v),1e-12)

def orient(a,b,c):
    return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])

def ears(pts):
    ids=list(range(len(pts)))
    while len(ids)>3:
        for j,b in enumerate(ids):
            a,c=ids[j-1],ids[(j+1)%len(ids)]
            A,B,C=pts[a],pts[b],pts[c]
            if orient(A,B,C)<=1.e-9: continue
            if any(min(orient(A,B,pts[i]),orient(B,C,pts[i]),orient(C,A,pts[i])) >= -1.e-9
                   for i in ids if i not in (a,b,c)): continue
            yield (a,b,c)
            ids.pop(j)
            break
        else:
            print('Check polygon',np.array(pts).round(3).tolist())
            break
    for i in range(1,len(ids)-1):
        yield (ids[0],ids[i],ids[i+1])

def _rot(x,y,d):
    a=radians(d)
    return (x*cos(a)-y*sin(a),x*sin(a)+y*cos(a))

def _color(pig):
    if not isinstance(pig,str):
        return tuple(pig[:3])
    s=pig.lstrip('#')
    if len(s)==3: s=''.join(ch*2 for ch in s)
    return tuple((c/255.)**2.2 for c in bytes.fromhex(s)[:3])

class Forge:
    def __init__(self):
        self.parts=[]
    def mesh(self,verts,faces,col,f=1,smooth=False):
        self.parts.append((np.asarray(verts,dtype=float),[tuple(face) for face in faces],col,f,smooth))
    def ell(self,p,r,col,f=1,n=12,k=7,rot=0,smooth=True):
        rx,ry,rz=(r,r,r) if np.isscalar(r) else r
        verts=[(0,0,-rz)]
        for a in range(1,k):
            t=pi*(a/k-.5)
            for j in range(n):
                x,y=_rot(cos(TAU*j/n)*rx*cos(t),sin(TAU*j/n)*ry*cos(t),rot)
                verts.append((x,y,rz*sin(t)))
        verts.append((0,0,rz))
        faces=[]
        for j in range(n):
            b=(j+1)%n
            faces.extend([(0,1+b,1+j),(len(verts)-1,1+(k-2)*n+j,1+(k-2)*n+b)])
            for a in range(k-2):
                i=1+a*n
                faces.append((i+j,i+b,i+n+b,i+n+j))
        self.mesh(np.array(verts)+p,faces,col,f,smooth)
    def plate(self,pts,z,d,col,f=1,bevel=.04,edge=None):
        P=np.array(pts,dtype=float)
        if np.linalg.norm(P[-1]-P[0])<1.e-7:P=P[:-1]
        P=P[np.linalg.norm(P-np.roll(P,1,axis=0),axis=1)>1.e-7]
        if sum(orient((0.,0.),P[j-1],P[j]) for j in range(len(P)))<0: P=P[::-1]
        n=len(P)
        inset=[]
        bevel=min(bevel,d*.8)
        for j,p in enumerate(P):
            u,v=p-P[j-1],P[(j+1)%n]-p
            bis=unit(u)+unit(v)
            dist=min(bevel*2./max(np.linalg.norm(bis),.1),min(np.linalg.norm(u),np.linalg.norm(v))*.42)
            inset.append(p+unit(np.array([-bis[1],bis[0]]))*dist)
        top=[(*xy,z) for xy in inset]
        mid=[(*xy,z-bevel) for xy in P]
        back=[(*xy,z-d) for xy in P]
        seam=[(j-1 if j else n-1,n+(j-1)%n,n+j,j) for j in range(n)]
        self.mesh(top+mid,list(ears(inset))+(seam if bevel else []),col,f)
        self.mesh(mid+back,[tuple(n+i for i in reversed(face)) for face in ears(P)]+seam,edge if edge else col,f)
    def disc(self,p,r,d,col,f=1,n=12,bevel=.02,rot=0):
        rx,ry=(r,r) if np.isscalar(r) else r
        pts=[_rot(rx*cos(TAU*i/n),ry*sin(TAU*i/n),rot) for i in range(n)]
        self.plate(np.array(pts)+p[:2],p[2]+d*.5,d,col,f,bevel)
    def tube(self,pts,r,col,f=1,n=8,smooth=False):
        P=np.array(pts,dtype=float)
        if np.isscalar(r): r=[r]*len(P)
        seg=[unit(b-a) for a,b in zip(P,P[1:])]
        verts,faces=[],[]
        v0=np.eye(3)[np.argmin(np.abs(seg[0]))]
        u=unit(np.cross(v0,seg[0]))
        for i,p in enumerate(P):
            t=unit(seg[max(i-1,0)]+seg[min(i,len(seg)-1)])
            v=unit(np.cross(t,u))
            u=unit(np.cross(v,t))
            for j in range(n):
                a=TAU*j/n
                verts.append(p+r[i]*(u*cos(a)+v*sin(a)))
                if i:
                    a,b=(i-1)*n+j,(i-1)*n+(j+1)%n
                    faces.append((a,b,b+n,a+n))
        faces.extend([tuple(reversed(range(n))),tuple(range(len(verts)-n,len(verts)))])
        self.mesh(verts,faces,col,f,smooth)
    def ring(self,p,r,w,col,f=1,n=16,k=6,rot=0):
        rx,ry=(r,r) if np.isscalar(r) else r
        verts,faces=[],[]
        for i in range(n):
            for j in range(k):
                a,b=TAU*i/n,TAU*j/k
                verts.append((*_rot(cos(a)*(rx+w*cos(b)),sin(a)*(ry+w*cos(b)),rot),w*sin(b)))
                u,v=i*k,(i+1)%n*k
                faces.append((u+j,v+j,v+(j+1)%k,u+(j+1)%k))
        self.mesh(np.array(verts)+p,faces,col,f,True)

    def compile(self):
        extent=max(np.linalg.norm(v[:,:2],axis=1).max() for v,*_ in self.parts)
        buf={}
        indices=[]
        for verts,faces,col,f,smooth in self.parts:
            V=verts/extent
            C=_color(col)
            uv=(.05+f*.1,.5)
            tris=[(face[0],face[j],face[j+1]) for face in faces for j in range(1,len(face)-1)]
            T=np.asarray(tris,int)
            a,b,c=V[T].transpose(1,0,2)
            area=np.cross(b-a,c-a)
            ok=np.linalg.norm(area,axis=1)>1.e-10
            T,area=T[ok],area[ok]
            F=area/np.linalg.norm(area,axis=1)[:,None]
            if smooth:
                N=np.zeros_like(V)
                for j in range(3):
                    s=V[T[:,(j+1)%3]]-V[T[:,j]]
                    t=V[T[:,(j+2)%3]]-V[T[:,j]]
                    angle=np.arctan2(np.linalg.norm(area,axis=1),(s*t).sum(axis=1))
                    np.add.at(N,T[:,j],F*angle[:,None])
                N/=np.maximum(1.e-10,np.linalg.norm(N,axis=1)[:,None])
            for tri,normal in zip(T,np.round(F,7)):
                for j in tri:
                    row=(*V[j],*(N[j] if smooth else normal),*C,*uv)
                    indices.append(buf.setdefault(row,len(buf)))
        return np.asarray(list(buf),dtype='<f4'),np.asarray(indices,dtype='<u2')

    def save(self,path):
        data,ind=self.compile()
        assert len(data)<65535 and np.isfinite(data).all()
        assert np.min(np.linalg.norm(data[:,3:6],axis=1))>.99
        views,accessors=[],[]
        binary=bytearray()
        def block(x,typ):
            chunk=x.tobytes('C')
            indexed=typ=='SCALAR'
            views.append(dict(buffer=0,byteLength=len(chunk),byteOffset=len(binary),target=34963 if indexed else 34962))
            acc=dict(bufferView=len(views)-1,componentType=5123 if indexed else 5126,count=len(x),type=typ)
            if len(views)==1:
                acc.update(min=x.min(axis=0).tolist(),max=x.max(axis=0).tolist())
            accessors.append(acc)
            binary.extend(chunk)
            binary.extend(b'\0'*(-len(binary)%4))
        block(data[:,:3],'VEC3')
        block(data[:,3:6],'VEC3')
        block(data[:,6:9],'VEC3')
        block(data[:,9:11],'VEC2')
        block(ind,'SCALAR')
        name=path.stem
        material=dict(name='Pigment',pbrMetallicRoughness=dict(metallicFactor=0.,roughnessFactor=.55))
        attrs=dict(POSITION=0,NORMAL=1,COLOR_0=2,TEXCOORD_0=3)
        doc=dict(asset=dict(version='2.0',generator='StarGuard / Forge'),scene=0,scenes=[dict(nodes=[0])],
                 nodes=[dict(mesh=0,name=name)],meshes=[dict(name=name,primitives=[dict(attributes=attrs,indices=4,material=0)])],
                 materials=[material],buffers=[dict(byteLength=len(binary))],bufferViews=views,accessors=accessors)
        hd=json.dumps(doc,separators=(',',':')).encode()
        hd+=b' '*(-len(hd)%4)
        path.write_bytes(struct.pack('<4sIIII',b'glTF',2,len(hd)+len(binary)+28,len(hd),0x4E4F534A)+hd+struct.pack('<II',len(binary),0x004E4942)+binary)
        print(name, len(ind)//3, 'triangles', len(data),'vertices')
        return len(ind)//3

if __name__ == '__main__':
    import beetle, tide
    sources = {'beetle': beetle, 'tide': tide}
    parser = argparse.ArgumentParser(description="Export enemy GLBs into art/")
    parser.add_argument('families', choices=sources.keys(), nargs='+')
    for family in parser.parse_args().families:
        for rank in (1, 2, 3):
            m = Forge()
            sources[family].build(m, rank)
            m.save(ROOT.parent / f'{family}_{rank}.glb')
