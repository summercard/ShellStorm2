from pathlib import Path
import argparse,datetime,hashlib,json,shutil,html
p=Path(__file__).resolve().parent;v=p/"versions";m=v/"manifest.json"
parser=argparse.ArgumentParser();parser.add_argument("--label",required=True);parser.add_argument("--rejected",action="store_true");a=parser.parse_args()
manifest=json.loads(m.read_text(encoding="utf-8"));num=max(int(e["version"][1:]) for e in manifest["versions"])+1;id=f"V{num:03}";dest=v/id
if dest.exists():raise SystemExit("Snapshot exists; refusing overwrite")
data=json.loads((p/"revision-data.json").read_text(encoding="utf-8"))
digest=hashlib.sha256((p/"index.html").read_bytes()).hexdigest()
if data.get("integrity",{}).get("preview_sha256")!=digest:raise SystemExit("Current JSON does not match the preview. Export first.")
data["archive_version"]=id;data["status"]="superseded_rejected" if a.rejected else "design_review_not_runtime_implementation"
(p/"revision-data.json").write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding="utf-8")
dest.mkdir();files=["index.html","holo-data.js","three.module.js","OrbitControls.js","THREE-LICENSE.txt","baseline-layout.json","revision-data.json","revision-notes.md"]
for f in files:shutil.copy2(p/f,dest/f)
# Archive data and preview remain independent; nested version link returns to history.
(dest/"versions").mkdir();(dest/"versions"/"index.html").write_text('<meta http-equiv="refresh" content="0;url=../../index.html">',encoding="utf-8")
entry={"version":id,"title":a.label,"status":"superseded_rejected" if a.rejected else "current_review","source_html_sha256":digest,"data_status":"complete exact preview data","saved_at":datetime.datetime.now().isoformat()}
if not a.rejected:
 for e in manifest["versions"]:
  if e["status"]=="current_review":e["status"]="historical_preview"
 manifest["current"]=id
manifest["versions"].append(entry);m.write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding="utf-8")
(dest/"version.json").write_text(json.dumps(entry,ensure_ascii=False,indent=2),encoding="utf-8")
cards="".join(f'<article><div class="badge">{e["version"]} · {"当前" if e["version"]==manifest["current"] else "已纠正" if "superseded" in e["status"] else "旧稿"}</div><h3>{html.escape(e["title"])}</h3><a href="{e["version"]}/index.html">查看存档预演</a><a href="{e["version"]}/revision-data.json">数据</a></article>' for e in reversed(manifest["versions"]))
(v/"index.html").write_text('<!doctype html><meta charset=utf-8><title>远征00 · 版本存档</title><style>body{background:#071523;color:#d4eaf1;font:15px system-ui;padding:24px;max-width:1300px;margin:auto}h1{color:#80f6dd}a{display:inline-block;color:#7df3e0;padding:8px 10px;border:1px solid #386778;border-radius:5px;text-decoration:none;margin-right:8px}article{background:#102a3b;border:1px solid #30596a;border-radius:10px;padding:18px}.badge{color:#91c3d1;font-size:12px}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(265px,1fr));gap:14px;margin-top:24px}h3{font-size:17px;min-height:42px}</style><h1>远征00 · 设计存档</h1><p>查看旧版本不会覆盖当前方案。</p><a href="../index.html">当前沙盘</a><a href="manifest.json">版本记录</a><main>'+cards+'</main>',encoding="utf-8")
print("Saved",id)
