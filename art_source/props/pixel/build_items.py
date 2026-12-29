"""Draw the 40 px inventory sprites. Rebuild from the project tree with Pillow."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[3] / "assets/art/pixel/items"
OUT.mkdir(parents=True, exist_ok=True)
ink = "#172037"
white, steel, dark = "#f1fcff", "#829bb4", "#364362"
gold, red, ice = "#ffcd55", "#fb5360", "#76ebed"
tiles = {}
def start(key):
    global tile, pen
    tiles[key] = tile = Image.new("RGBA", (40, 40))
    pen = ImageDraw.Draw(tile)
def box(x,y,r,b,c,rad=1):
    pen.rounded_rectangle((x,y,r,b), rad, c)
def face(x,y,r,b,c,s,rad=3):
    box(x,y,r,b,ink,rad)
    box(x+2,y+2,r-2,b-2,s,max(rad-2,0))
    box(x+2,y+2,r-3,b-4,c,max(rad-2,0))
    if r-x>8:
        box(x+4,y+2,r-5,y+2,white,0)
def ball(x,y,r,c,s):
    pen.ellipse((x-r,y-r,x+r,y+r),ink)
    pen.ellipse((x-r+2,y-r+2,x+r-2,y+r-2),s)
    pen.ellipse((x-r+2,y-r+2,x+r-4,y+r-5),c)
    box(x-r//2,y-r//2,x-r//2+2,y-r//2+1,white,0)
def poly(points,c):
    pen.polygon(points,c)

for level,(slots,c,s) in enumerate([(2,"#57dfcf","#227780"),(4,"#6ab9ed","#4658ad"),(8,"#ffad55","#bb5263")]):
    start(f"equipment_backpack_{slots}")
    top = 10-2*level
    face(13,top-4,26,top+4,steel,dark,4)
    box(17,top,22,top+3,ink)
    if level:
        for x in (1,29):
            face(x,17,x+9,32,steel,dark)
            box(x+2,20,x+7,22,c)
    face(8-level,top,31+level,34+level,c,s,6)
    face(9-level,top+1,30+level,top+12,white,steel,4)
    for x in (12,24):
        box(x,top+6,x+3,top+15,ink)
        box(x+1,top+9,x+2,top+12,gold)
    face(11,top+14,28,34+level,c,s)
    box(15,top+17,24,top+18,dark)
    box(22,top+17,23,top+19,white)
    if level==2:
        face(3,3,36,11,gold,"#cf6b40")
        for x in (10,25):box(x,4,x+3,10,dark)
    if not level:box(17,15,22,17,red)
for i,key in enumerate(("standard","sticky","bounce","piercing","explosive","homing","blackhole","balloon")):
    c = ["#acc7da","#71e97e","#46cdee","#ffce40","#fa5147","#ff8b37","#b261ff","#f37dc2"][i]
    start("mod_bullet_"+key)
    if i==7:
        ball(20,13,11,c,"#ac426b")
    elif i==6:
        ball(20,14,11,c,dark)
        ball(20,14,6,ink,dark)
    elif i==3:
        poly([(11,19),(18,2),(21,2),(28,19)],ink)
        poly([(14,18),(19,5),(24,18)],c)
        box(18,10,19,16,white)
    else:
        ball(20,15,10,c,dark)
        box(10,14,30,19,ink)
        box(12,14,28,18,c)
    face(10,18,30,34,steel,dark)
    box(16,19,24,31,ink)
    box(18,21,22,29,c)
    face(8,30,32,37,gold,"#b8794d")
    if i in [1,2,4,5]:
        for x,y in [(7,10),(31,8),(32,17)][:1+(i%3)]:
            ball(x,y,4,c,ink)
start("item_health_potion")
face(12,3,27,14,white,steel)
face(6,11,33,36,red,"#b53259",7)
box(17,15,22,31,white)
box(12,20,27,25,white)
for i,key in enumerate(("item_battery_s","item_battery_l","item_cell_pack")):
    start(key)
    c = [ice,gold,"#b38afa"][i]
    for x in [[20],[12,27],[10,30,20]][i]:
        y=4 if x==20 else 7
        face(x-4,y,x+4,y+8,steel,dark)
        face(x-8,y+5,x+8,35,steel,dark)
        box(x-6,y+8,x+6,29,c)
        poly([(x-1,14),(x+4,14),(x,20),(x+4,20),(x-3,28),(x-1,22),(x-5,22)],ink)
for key,c in zip(("basic","advanced","efficient"),(gold,ice,"#77e08c")):
    start("item_flashlight_"+key)
    face(14,13,26,36,steel,dark)
    face(8,6,32,21,steel,dark)
    face(6,4,34,13,c,steel)
    box(18,22,22,25,c)
    box(16,30,24,31,dark)
start("item_beacon")
face(17,10,23,34,white,dark)
ball(20,11,8,red,"#a53d5c")
face(7,25,33,35,gold,dark)
box(12,28,28,31,red)
for x in (5,33):box(x,7,x+1,14,red)
start("special_grenade")
ball(27,10,7,steel,dark)
ball(19,23,14,"#9fcb5e","#51734e")
face(10,5,23,14,gold,dark)
for x in (13,21):box(x,17,x+4,27,dark)
box(8,20,30,22,ink)
start("special_molotov")
poly([(18,11),(16,3),(22,6),(26,1),(29,5),(25,12)],red)
box(21,6,25,12,gold)
face(14,9,24,22,"#91d993","#4b8966")
face(9,17,29,36,"#69d698","#3d7264")
box(11,23,27,29,red)
box(16,25,22,26,white)
start("special_gasoline")
face(12,3,30,15,steel,dark)
face(5,10,34,35,red,"#b22d52")
box(7,6,13,10,ink)
for x in range(10,28):
    box(x,x+4,x+2,x+6,"#b22d52")
    box(x,41-x,x+2,43-x,"#b22d52")
start("__currency__")
ball(20,20,16,gold,"#c67436")
ball(20,20,11,"#ffa633","#f5b646")
box(17,13,22,26,white)
start("item_fate_card_drop")
face(7,2,32,37,gold,"#b56740")
box(11,6,28,33,dark)
poly([(19,8),(22,16),(27,19),(22,23),(19,31),(17,23),(12,19),(17,16)],ice)
box(18,18,21,21,white)
start("crate")
face(3,7,36,33,steel,dark)
face(2,8,37,19,gold,"#bb6b46")
face(14,14,25,25,white,dark)
box(18,18,21,21,ink)

atlas=Image.new("RGBA",(240,40*((len(tiles)+5)//6)))
for i,im in enumerate(tiles.values()):
    atlas.paste(im,(i%6*40,i//6*40))
atlas.save(OUT/"pixel_items.png")
print(list(tiles))
