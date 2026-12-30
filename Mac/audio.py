"""Render the supplied Chime.cs score at full gain once during packaging."""
import array, math, wave
from pathlib import Path
for name,notes,spacing,tail,over in [
    ('Start',[440],0,1.24,[(.18,2),(.07,3)]),
    ('Mist',[523.25,783.99],.34,1.24,[(.18,2),(.07,3)]),
    ('Wood',[523.25,659.25],.24,.69,[(.28,3.02),(.1,4.8)]),
    ('Bell',[392,493.88,587.33],.37,1.68,[(.19,2.01),(.16,3.99)])]:
    samples=array.array('h')
    for i in range(int(44100*(.07+spacing*(len(notes)-1)+tail))):
        val=0
        for j,hz in enumerate(notes):
            x=i/44100-.07-j*spacing
            if 0<=x<tail:
                a=math.tau*x*hz
                env=(1-math.exp(-x*150))*math.exp(-5.6*x/tail)*min(1,(tail-x)/.06)
                val+=env*(math.sin(a)+.1*math.sin(a*1.003)+math.exp(-x*6)*sum(g*math.sin(a*f) for g,f in over))
        samples.append(int(32767*max(-.92,min(.92,val*(.22 if name=='Start' else .34)))))
    with wave.open(str(Path(__file__).parent/'Resources'/(name+'.wav')),'wb') as out:
        out.setparams((1,2,44100,0,'NONE','NONE'))
        out.writeframes(samples.tobytes())
