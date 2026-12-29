"""Open a playable isolated build from this project. F8 switches 2D/3D."""
import argparse, os, shutil, subprocess
from pathlib import Path
root = Path(__file__).resolve().parents[2]
parser=argparse.ArgumentParser()
parser.add_argument('level',nargs='?',default='01',choices=['00','01','02','03','99'])
parser.add_argument('--godot',default=os.environ.get('GODOT') or shutil.which('godot') or 'C:/Godot/Godot_v4.7.2-stable_win64_console.exe')
args=parser.parse_args()
app = (root.parent/'ShellStorm2-work/cyber_hare/ink/HareProofPlay'/args.level).resolve()
app.mkdir(exist_ok=True,parents=True)
env = os.environ.copy()
env.update(APPDATA=str(app),LOCALAPPDATA=str(app),PIXEL_LEVEL=args.level,HARE_MODE='manual')
if os.name != 'nt':
    raise SystemExit('Use the isolated Windows launcher on the project workstation.')
raise SystemExit(subprocess.call([args.godot,'--path',str(root),'--windowed','--resolution','1280x720','--scene','res://tests/cyber_hare/play.tscn'],env=env))
