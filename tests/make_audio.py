"""Makes every sound in the game from scratch. Run: python3 tests/make_audio.py"""
import numpy as np, wave, os
R=32000; rng=np.random.default_rng(3)
def t(d): return np.arange(int(R*d))/R
def save(n,x,g=.8):
    x=np.asarray(x,float); x=x/max(1e-6,np.abs(x).max())*g
    f=min(200,len(x)//4); 
    if n not in('music','crowd'): x[-f:]*=np.linspace(1,0,f)
    with wave.open(f'audio/{n}.wav','wb') as w:
        w.setnchannels(1);w.setsampwidth(2);w.setframerate(R);w.writeframes((x*32767).astype('<i2').tobytes())
def tone(f,d,dec=6,h=(1,.4,.15)): 
    x=t(d); return sum(a*np.sin(2*np.pi*f*(i+1)*x) for i,a in enumerate(h))*np.exp(-x*dec)
def sweep(a,b,d,dec=5):
    x=t(d); f=a*(b/a)**(x/d); return np.sin(2*np.pi*np.cumsum(f)/R)*np.exp(-x*dec)
def lp(x,k):
    k=max(1,int(k)); return np.convolve(x,np.ones(k)/k,'same')
def noise(d): return rng.standard_normal(int(R*d))
def mix(d,*parts):
    o=np.zeros(int(R*d))
    for at,x in parts:
        i=int(at*R); n=min(len(x),len(o)-i); o[i:i+n]+=x[:n]
    return o
save('bonk',mix(.55,(0,sweep(420,70,.3,11)*1.3),(0,lp(noise(.05),4)*np.exp(-t(.05)*70)*1.2),(.09,sweep(700,1500,.13,8)*.55),(.24,sweep(1400,800,.12,14)*.3)))
save('swing',lp(noise(.22),10)*np.sin(np.pi*t(.22)/.22)**2,.5)
save('heart',mix(.5,(0,sweep(75,42,.16,16)),(.18,sweep(65,38,.18,16)*.75)),.95)
save('click',tone(620,.07,60),.4); save('hover',tone(900,.035,90),.18)
save('stun',mix(.8,(0,lp(noise(.08),3)*np.exp(-t(.08)*40)),(0,sweep(1800,300,.7,4)*(.6+.4*np.sin(2*np.pi*14*t(.7))))),.7)
save('poof',lp(noise(.45),14)*np.exp(-t(.45)*9),.6)
save('wrong',mix(.8,(0,tone(196,.35,5,(1,.7,.5,.4))),(.28,tone(147,.5,4,(1,.7,.5,.4)))),.6)
save('contract',mix(.7,(0,tone(523,.3,9)),(.1,tone(659,.3,9)),(.2,tone(988,.5,6))),.5)
save('good',mix(.9,*[(i*.07,tone(f,.5,6)) for i,f in enumerate([523,659,784,1047])]),.6)
save('gong',mix(1.6,(0,sum(tone(f,1.6,2.4+i*.6,(1,)) for i,f in enumerate([110,164,221,283,347])))),.7)
save('tick',tone(1250,.05,80),.35)
save('win',mix(2.2,*[(a,tone(f,.8,4,(1,.6,.4,.2))) for a,f in [(0,392),(.15,523),(.3,659),(.45,784),(.75,659),(.9,784),(.9,1047),(.9,523)]]),.7)
x=t(.55); save('whistle',(np.sin(2*np.pi*np.cumsum(2100+160*np.sign(np.sin(2*np.pi*26*x)))/R)+.25*noise(.55)[:len(x)])*np.minimum(1,x*60)*np.exp(-x*1.5),.4)
save('freeze',mix(.9,(0,sweep(1900,2500,.18,1)),(.2,tone(1318,.6,7)),(.2,tone(1975,.6,8))),.45)
save('jump',sweep(260,620,.18,9),.5)
save('cannon',mix(.8,(0,sweep(110,34,.7,6)*1.4),(0,lp(noise(.5),9)*np.exp(-t(.5)*9)*1.6)),.9)
save('crown',mix(.9,*[(i*.06,tone(f,.6,6,(1,.5,.3))) for i,f in enumerate([784,988,1175,1568])]),.55)
save('pickup',mix(.4,(0,tone(784,.2,12)),(.07,tone(1175,.3,10))),.5)
save('slip',mix(.8,(0,sweep(500,1900,.3,2)),(.32,sweep(260,60,.3,12)*1.3),(.32,lp(noise(.06),5)*np.exp(-t(.06)*60))),.7)
bb=[]; q=60/136
for k in range(16):
    bb.append((k*q,sweep(150,45,.2,14)*1.4)); bb.append(((k+.5)*q,noise(.05)*np.exp(-t(.05)*90)*.35))
    if k%2: bb.append((k*q,lp(noise(.12),2)*np.exp(-t(.12)*30)*.6))
    n=[0,0,3,0,5,3,0,-2][k%8]; bb.append((k*q,tone(220*2**(n/12),.18,9,(1,.6,.5,.4))*.6)); bb.append(((k+.5)*q,tone(440*2**(n/12),.12,14,(1,.5,.4))*.4))
save('boombox',mix(16*q,*bb),.7)
save('step',lp(noise(.06),8)*np.exp(-t(.06)*60),.3)
# crowd murmur: slow-moving filtered noise "voices", wrapped so it loops
d=8; o=np.zeros(R*d)
for i in range(46):
    L=int(R*rng.uniform(.25,.8)); x=np.arange(L)/R; f0=rng.uniform(95,230); ph=np.cumsum(f0*(1+.08*np.sin(2*np.pi*rng.uniform(1,4)*x)))/R
    v=sum(np.sin(2*np.pi*ph*k)/k*np.exp(-((f0*k-rng.uniform(350,800))/420)**2) for k in range(1,9))
    v*=np.sin(np.pi*x/x[-1])*(.6+.4*np.sin(2*np.pi*rng.uniform(4,7)*x))
    for r in range(3):
        idx=(int(rng.uniform(0,R*d))+np.arange(L))%(R*d); o[idx]+=v*rng.uniform(.3,1)
save('crowd',lp(o,5),.35)
# sneaky plucked loop, A minor, 8 bars at 104 bpm
b=60/104; bars=8; L=int(R*b*4*bars); m=np.zeros(L)
def pl(at,mid,vol,d=.5,dec=8,h=(1,.5,.3,.12)):
    x=tone(440*2**((mid-69)/12),d,dec,h)*vol; i=(int(at*b*R)+np.arange(len(x)))%L; m[i]+=x
bass=[45,45,41,40,45,45,38,40]; mel=[[(0,69),(1,72),(1.5,71),(2.5,69)],[(0,76),(1.5,75),(2,76)],[(0,77),(1,76),(2,72)],[(0,71),(1,68),(2,64)],
     [(0,69),(1,72),(1.5,71),(2.5,69)],[(0,81),(1.5,80),(2,81),(3,76)],[(0,77),(.5,76),(1,74),(2,69)],[(0,68),(1,71),(2,64),(3,68)]]
for k in range(bars):
    r=bass[k]
    for q,n in [(0,r),(1,r+7),(2,r+12),(3,r+7)]: pl(k*4+q,n,.9,.55,6)
    for q in (1,3):
        for n in (r+24,r+27 if r!=40 else r+28,r+31): pl(k*4+q+.5,n,.16,.2,18)
    for q,n in mel[k]: pl(k*4+q,n,.5,.6,6,(1,.25,.4))
    for q in range(8):
        c=noise(.03)*np.exp(-t(.03)*160)*(.16 if q%2 else .07); i=(int((k*4+q/2)*b*R)+np.arange(len(c)))%L; m[i]+=c
save('music',m,.5)
