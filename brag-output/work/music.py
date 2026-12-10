import numpy as np, wave
sr=48000; beat=0.625; beats=44; L=int(sr*(beats*beat+0.9)); out=np.zeros(L)
def note(m): return 440*2**((m-69)/12)
def add(sig,t,g=1.0):
    i=int(t*sr); n=min(len(sig),L-i)
    if n>0: out[i:i+n]+=sig[:n]*g
def thump(strength):
    n=int(.34*sr); x=np.arange(n)/sr; f=44+70*np.exp(-x*32)
    return np.sin(2*np.pi*np.cumsum(f)/sr)*np.exp(-x*11)*strength
def pad(ms,dur):
    n=int(dur*sr); x=np.arange(n)/sr; s=np.zeros(n)
    for m in ms:
        for d,a in ((0,1),(.35,.5),(-.35,.5),(12,.18)):
            s+=a*np.sin(2*np.pi*note(m+d/100 if abs(d)<1 else m+d)*x+m)
    env=np.minimum(x/.5,1)*np.minimum((dur-x)/.45,1)
    return s*env/len(ms)
def pluck(m,dur=.5,bright=.4):
    n=int(dur*sr); x=np.arange(n)/sr
    s=np.sin(2*np.pi*note(m)*x)+bright*np.sin(4*np.pi*note(m)*x)*np.exp(-x*9)
    return s*np.exp(-x*7)*np.minimum(x/.004,1)
def hat(g):
    n=int(.05*sr); r=np.random.default_rng(int(g*1e6)+n).standard_normal(n)
    r=np.diff(r,prepend=0); return r*np.exp(-np.arange(n)/sr*80)*g
chords=[[57,60,64],[53,57,60],[60,64,67],[55,59,62]]; roots=[33,29,36,31]
music=np.zeros(L); 
for b in range(beats):
    t=b*beat
    # how much the track has heated up
    heat=0.0 if b<22 else min((b-22)/6,1) if b<28 else max(1-(b-28)/10,.25)
    ending=b>=38
    if b<42:
        add(thump(.8+.25*heat),t); add(thump(.42+.2*heat),t+beat*.32)
    elif b==42:
        add(thump(.9),t)
    if b%4==0:
        c=chords[(b//4)%4] if not ending else [57,60,64]
        add(pad(c,beat*4+.35),t,.13+.05*heat)
        bass=roots[(b//4)%4] if not ending else 33
        n=int(beat*4*sr); x=np.arange(n)/sr
        add(np.sin(2*np.pi*note(bass+12)*x)*np.minimum(x/.02,1)*np.minimum((beat*4-x)/.15,1),t,.13+.05*heat)
    if 3<=b<42:
        c=chords[(b//4)%4] if not ending else [57,60,64]
        seq=[c[0]+12,c[1]+12,c[2]+12,c[1]+12]
        for k in range(2):
            m=seq[(b*2+k)%4]+(12 if heat>.6 and k==1 else 0)
            add(pluck(m,.5,.3+.5*heat),t+k*beat/2,.075+.05*heat)
    if 22<=b<38:
        for k in range(2): add(hat(.03+.03*heat),t+k*beat/2)
# rise into the open, in key, and a soft chord as it lands
n=int(beat*2*sr); x=np.arange(n)/n; r=np.random.default_rng(3).standard_normal(n)
smooth=np.convolve(r,np.ones(40)/40,mode='same'); add(smooth*x**2*.55,26*beat)
add(pad([69,72,76],beat*2),28*beat,.16)
# the ask lands on one held note
add(pad([45,57,64,69],beat*6+.8),38*beat,.16)
add(pluck(81,1.6,.2),38*beat,.14)
# the screen wakes
add(pad([57,64,69,76],1.8),1.8,.12); add(pluck(88,1.2,.1),1.85,.08)
# a soft chime as each device appears
add(pluck(76,.9,.15),14*beat+.7,.1); add(pluck(81,.9,.15),14*beat+1.0,.1)
out=np.tanh(out*1.1)
out/=np.max(np.abs(out))*1.05
total=int(beats*beat*sr); 
fade=np.ones(L); f=int(.5*sr); fade[total-f:total]=np.linspace(1,0,f); fade[total:]=0; out=(out*fade)[:total]
st=np.stack([out,out],1)
w=wave.open("music.wav","wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(sr); w.writeframes((st*32767).astype(np.int16).tobytes()); w.close()
print("ok",total/sr)
