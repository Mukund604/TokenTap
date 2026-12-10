import sys
root=sys.argv[1]+"/boringNotch/"
c=open(root+"ContentView.swift").read()
style=c[c.index("// How the heart looks at a given pulse"):c.index("// A still heartbeat shape")]
light=c[c.index("struct NotchLight<"):c.index("struct ContentView: View {")]
shape=open(root+"components/Notch/NotchShape.swift").read()
shape=shape[shape.index("struct NotchShape"):]
d=shape.find("#Preview")
shape=shape[:d] if d>0 else shape
h=open(root+"components/Notch/NotchHomeView.swift").read()
story=h[h.index("// One minute of heart rate readings"):]
scene=open(sys.argv[2]).read()
open(sys.argv[3],"w").write("import SwiftUI\nimport AppKit\n"+shape+"\n"+style+"\n"+light+"\n"+story+"\n"+scene)
