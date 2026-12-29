# coloca o VRPoseSender e um botao "VR" dentro do app Madeira (rode na raiz do repositorio)
import plistlib, re

app = 'app/Madeira/MadeiraApp.swift'
s = open(app).read()
sender = open('vr/VRPoseSender.swift').read()
imports = ''.join(l + '\n' for l in sender.splitlines() if l.startswith('import '))
code = '\n'.join(l for l in sender.splitlines() if not l.startswith('import '))
button = '''
struct VRButton: View {
    @State private var on = false
    var body: some View {
        Button(on ? "VR ligado" : "Ligar VR") {
            if !on { VRPoseSender.shared.start(); on = true }
        }
        .buttonStyle(.borderedProminent)
        .padding()
    }
}
'''
mark = '                .onAppear {\n                    LaunchLogs.libraryShown()'
assert mark in s, 'o MadeiraApp.swift mudou: nao achei onde por o botao'
s = s.replace(mark, '                .overlay(alignment: .bottomTrailing) { VRButton() }\n' + mark, 1)
open(app, 'w').write(imports + s + code + button)

p = 'app/Madeira/Info.plist'
with open(p, 'rb') as f: info = plistlib.load(f)
info['NSCameraUsageDescription'] = 'Camera usada para rastrear a cabeca e as maos no VR'
with open(p, 'wb') as f: plistlib.dump(info, f)
print('VR aplicado')
