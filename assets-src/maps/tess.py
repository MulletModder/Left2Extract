import numpy as np
def split_tris(T, maxe=3.0):
    """split triangles until every edge <= maxe (longest-edge bisection)"""
    out=[]; stack=list(T)
    while stack:
        t=stack.pop()
        e=[np.linalg.norm(t[1]-t[0]),np.linalg.norm(t[2]-t[1]),np.linalg.norm(t[0]-t[2])]
        k=int(np.argmax(e))
        if e[k]<=maxe: out.append(t); continue
        a,b,c=t[k],t[(k+1)%3],t[(k+2)%3]
        m=(a+b)/2
        stack.append(np.array([a,m,c])); stack.append(np.array([m,b,c]))
    return np.array(out)
