"""Rebuild the measured WKWebView payload from pinned public assets and source edits."""
import base64, concurrent.futures, hashlib, json, os, re, subprocess
from pathlib import Path

manifest=json.loads(Path('motion.json').read_text())
updates=json.loads(Path('motion-patch.json').read_text())
web=Path('Web')
def sha(data):
    return hashlib.sha256(data).hexdigest()
def read(name, expected=None):
    if not re.fullmatch(r'[a-zA-Z0-9.-]+',name):
        raise ValueError(name)
    if os.getenv('ASSET_ROOT'):
        data=(Path(os.environ['ASSET_ROOT'])/name).read_bytes()
    else:
        url='https://orbidue-demo.russet-seal-5787.chatgpt.site/assets/'+name
        data=subprocess.check_output(['curl','--proto','=https','-fsS','--max-time','30','--retry','3',url])
    if sha(data)!=(expected or manifest['sha'][name]):
        raise ValueError('Asset changed: '+name)
    return name,data
with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
    assets=dict(pool.map(read,manifest['sha']))
for name,blob in manifest['files'].items():
    raw=assets[blob]
    if name in ['Artwork.js','Deep55.js','Duo.css','iPhone.css']:
        raw=re.sub(r'/assets/(?P<name>([a-f0-9]{12})\.(?:webp|jpg|png))',lambda m: 'data:image/'+manifest['images'][m[2]]+';base64,'+base64.b64encode(assets[m[1]]).decode(),raw.decode()).encode()
    if name in updates:
        lines=raw.decode().splitlines(keepends=True)
        for i,j,new in reversed(updates[name]):
            lines[i:j]=[new]
        raw=''.join(lines).encode()
    (web/name).write_bytes(raw)
for name,digest in manifest['expected'].items():
    if sha((web/name).read_bytes())!=digest:
        raise ValueError('Source mismatch: '+name)
print('All',len(assets),'assets and all Web files verified.')

# Run the two consecutive published clients in the same host, alternating
# launch order per cover. Keep the existing asset set unchanged.
html=(web/'index.html').read_text()
for original in ('Host.css','Orbidue.js'):
    reference='Reference73'+Path(original).suffix
    assert html.count('"'+original+'"')==1
    html=html.replace('"'+original+'"','"'+reference+'"')
(web/'Reference73.html').write_text(html)
(web/'Reference73.css').write_bytes((web/'Host.css').read_bytes())
for target,digest in [
    ('Reference73.js','a6fce2f1655bf2e1b5b46dd97d5afe1809688d4ddc320591279fa3c44296f3ef'),
    ('Orbidue.js','703842e0744d76f1e1897a3fe5e78cffb0af8debbe9b7599e8a0fe1cb0b50d47'),
]:
    name,script=read('Orbidue-'+digest[:12]+'.js',digest)
    (web/target).write_bytes(script)
    print('Verified',target,name)
