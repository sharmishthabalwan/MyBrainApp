"""Build an offline feature gallery from real, reviewed screenshots. No image modification."""
from pathlib import Path
import hashlib,html,json,re,shutil
ROOT=Path(__file__).resolve().parents[2];OUT=Path(__file__).resolve().parent
MEDIA=Path('/Users/mauve/.codex/worktrees/media-capture-plan/MyBrainApp')
VOICE=Path('/Users/mauve/.codex/worktrees/voice-shortcuts-plan/MyBrainApp')
OLD=Path('/Users/mauve/.codex/visualizations/2026/11/01/01a19645-e7ae-7fb1-89fd-73129bd12ab4')
features=[
 ('home','⌂','Home & browsing','Current core library: empty and populated states.'),
 ('notes','✎','Text notes & editing','Optional title, body, links and tap-to-edit.'),
 ('areas','◉','Areas','Area overview, summary, notes and manual assignment.'),
 ('pins','⌖','Pinned notes','Current pinned-first grouping; earlier placement is labelled.'),
 ('search','⌕','Search, filters & sort','Offline search and filtering. Earlier search states are marked.'),
 ('voice','♫','Voice capture & playback','The main app recorder and the newer separate Pause/Resume/Save preview are shown explicitly.'),
 ('transcript','≋','Transcription','Current manual Apple pilot; generated transcript evidence is not speech-quality acceptance.'),
 ('photos','▧','Photos, video & limits','Separate photo preview. Video duration setting exists; video capture/player is not built.'),
 ('share','↗','Share Sheet','Text/URL capture is implemented. Its available screenshot is from an earlier UI checkpoint.'),
 ('backup','↺','Backup & recovered library','Export, folder selection, restore, read-only recovery and errors.'),
 ('system','⊕','Shortcuts & Control Centre','Separate app-side shortcut and actual system Control Centre previews.'),
 ('car','🚗','CarPlay & car widget','Landscape fixture preview, microphone off. This is not Apple’s CarPlay renderer.'),
 ('insights','✧','Insights','The current tab is a placeholder; AI reflection is not implemented.'),
 ('future','◇','Not built / no working screen','Plans and backend foundations are not app screens. No mockups are presented as working UI.')]
F={a:{'id':a,'icon':b,'title':c,'description':d} for a,b,c,d in features}
screens=[];missing=[]
def add(path,feature,status,review,title=None,note='',bucket='core',branch='Current core UI',wide=False):
 path=Path(path)
 if not path.is_file():missing.append(str(path));return
 stem=re.sub(r'^(?:Core|Photos|phone|Inline|Pinning|Backup|Shortcut|Control|Car)-\d+-','',path.stem)
 ident=bucket+'-'+path.stem.lower();dest=OUT/'assets'/bucket/path.name;dest.parent.mkdir(parents=True,exist_ok=True)
 if not dest.exists() or hashlib.sha256(dest.read_bytes()).digest()!=hashlib.sha256(path.read_bytes()).digest():shutil.copy2(path,dest)
 screens.append(dict(id=ident,feature=feature,status=status,title=title or stem.replace('-',' ').capitalize(),note=note,src=dest.relative_to(OUT).as_posix(),source=str(path),review=Path(review).as_uri(),branch=branch,wide=wide))
core=ROOT/'Documentation/Images/GalleryCore'
core_defs={
'Core-01-Empty-home':('home','Empty library'), 'Core-02-New-note':('notes','New note — title optional'),
'Core-03-Typed-note':('notes','Writing a text note'), 'Core-04-Populated-home':('home','Saved note on Home'),
'Core-05-Note-detail':('notes','Saved note with inline link'), 'Core-06-Search':('search','Search results'),
'Core-07-Filter-sort':('search','Filter and sort choices'), 'Core-08-Insights-placeholder':('insights','Insights placeholder'),
'Core-09-Areas':('areas','Area overview'), 'Core-10-Area-summary':('areas','Area summary'),
'Core-11-Area-notes':('areas','Notes in an Area'), 'Core-12-New-area':('areas','Create an Area'),
'Core-13-Current-recorder':('voice','Current main-app recorder'), 'Core-14-Audio-detail':('transcript','Audio playback and transcript action'),
'Core-15-Saved-transcript':('transcript','Saved generated transcript')}
for name,(feature,title) in core_defs.items():
 note='Captured 25 November from current core sources in an isolated copy; disposable notes.'
 if name=='Core-13-Current-recorder':note='Current integrated recorder, using generated audio. New Pause/Save controls below remain a separate preview.'
 if feature=='transcript':note='Generated audio/transcript fixture. Does not demonstrate actual recognition accuracy.'
 add(core/(name+'.png'),feature,'placeholder' if feature=='insights' else 'main',ROOT/'Documentation/BROWSING_TABS_REVIEW.md' if feature not in ('voice','transcript') else ROOT/'Documentation/STAGE_6B_INTEGRATION_REVIEW.md',title,note,'current-core')
for name,feature in [('Inline-01-Tap-to-edit','notes'),('Inline-02-Area-bubbles-and-pin','areas'),('Inline-03-Pinned-group-and-area-card','pins')]:
 add(ROOT/'Documentation/Images/InlineEditing'/(name+'.png'),feature,'main',ROOT/'Documentation/INLINE_EDITING_REVIEW.md',note='Reviewed integrated UI capture; synthetic notes.',bucket='inline')
for p in sorted((ROOT/'Documentation/Images/Stage7B').glob('*.png')):
 add(p,'pins','historical',ROOT/'Documentation/STAGE_7B_PINNING_REVIEW.md',note='Earlier pinning UI. Current inline editing/top-right pin supersedes its placement.',bucket='earlier-pins',branch='Earlier core checkpoint')
for p in sorted((ROOT/'Documentation/Images/BackupControls').glob('*.png')):
 add(p,'backup','main',ROOT/'Documentation/BACKUP_CONTROLS_REVIEW.md',note='Existing reviewed Simulator capture; disposable backup/recovery data.',bucket='backup')
for p in sorted((MEDIA/'Documentation/Images/MediaPhotoPreviewFullDisplay').glob('*.png')):
 add(p,'photos','prototype',MEDIA/'Documentation/MEDIA_PHOTO_UI_REVIEW.md',note='Separate Jot Media Preview. Not integrated with the main All/Areas library; synthetic images.',bucket='photos',branch='codex/media-capture-plan')
for p in sorted((VOICE/'Documentation/Images/PhoneRecording').glob('*.png')):
 add(p,'voice','prototype',VOICE/'Documentation/PHONE_RECORDING_IMPLEMENTATION_REVIEW.md',note='New recording controls in a separate overlay. Generated audio/waveform; native paused microphone playback remains unverified.',bucket='phone',branch='codex/voice-shortcuts-plan')
for folder,review,bucket,note in [('VoiceShortcuts','VOICE_SHORTCUT_NAVIGATION_REVIEW.md','shortcuts','DEBUG test bridge invoked the actual intent body; not a physical Action Button test.'),('ControlCentre','CONTROL_CENTRE_REVIEW.md','controls','Actual Simulator system gallery/control. Opens the ready recorder; microphone stays off. Repeated tests may show two placed copies.')]:
 for p in sorted((ROOT/'Documentation/Images'/folder).glob('*.png')):add(p,'system','prototype',ROOT/'Documentation'/review,note=note,bucket=bucket,branch='codex/voice-shortcuts-plan')
for p in sorted((ROOT/'Documentation/Images/CarPlayLandscape').glob('*.png')):
 add(p,'car','prototype',ROOT/'Documentation/CARPLAY_LANDSCAPE_REVIEW.md',note='5:3 fixture canvas in a native phone preview. No real car microphone or note save; widget face is shown in the preview host.',bucket='car',branch='codex/car-capture-feasibility',wide=True)
add(OLD/'stage3b/share-review.png','share','historical',ROOT/'Documentation/STAGE_3B_REVIEW.md','Share Sheet — review text and URL','Earlier capture still uses MyBrain branding. Latest extension UI was not recaptured in this pass.','share','Earlier core checkpoint')
for rel,feature,title in [('stage3a/06-Save-error-keeps-draft.png','notes','Save failure retains draft'),('stage3a/07-Library-error.png','home','Library opening error'),('stage4/12-Search-title-and-body.png','search','Earlier keyword search'),('stage4/13-No-results.png','search','No search results — earlier UI'),('stage4/14-Largest-text-error-review.png','notes','Large text — save error'),('stage4/15-Largest-text-library-review.png','home','Large text — library'),('stage4/16-Largest-text-detail-review.png','notes','Large text — note detail')]:
 add(OLD/rel,feature,'historical',ROOT/'Documentation/STAGE_4_REVIEW.md' if 'stage4' in rel else ROOT/'Documentation/STAGE_3_STORAGE_PLAN.md',title,'Earlier reviewed capture; appearance predates the latest browsing/inline-editing refinements.','earlier','Earlier core checkpoint')
planned=[
 ('photos','Video import & playback','The configurable 60-second limit has a foundation; the video capture/player screen is not built.'),
 ('future','Several recordings per note','Ordered-audio migration and append UI are proposed; not active.'),
 ('future','Automatic transcription jobs','Existing manual transcription is shown above. Automatic per-recording queue/reconnect processing is not active.'),
 ('future','Live Obsidian / Markdown connection','Recovery and reconciliation foundations exist; live connection/editing UI is not active.'),
 ('future','CloudKit sync','No working sync screen or account configuration.'),
 ('future','Native Mac app','Feasibility build exists; a complete Mac interface has not been accepted or captured.'),
 ('future','Watch capture','No working Watch capture screen.'),
 ('future','Android Auto','Eligibility/tooling remains gated; no Android car interface.'),
 ('future','AI reflection and categorising','Insights is currently a placeholder. No connected AI reflection screen.'),
 ('future','Direct-start system recording','Control Centre currently opens the recorder. Recording/Live Activity controls require a later lifecycle checkpoint.')]
data=dict(updated='25 November 2026',features=list(F.values()),screens=screens,planned=[dict(feature=f,title=t,note=n) for f,t,n in planned])
# Keep the whole folder portable: images are local copies, unaltered.
page=r'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Jot · Screens by feature</title><style>
:root{color-scheme:dark;--bg:#0b1020;--panel:#141e33;--ink:#eef3ff;--muted:#aab8d2;--line:#30415d;--green:#78e0b7;--blue:#99c1ff;--gold:#ffcf83;--purple:#ceb1ff}*{box-sizing:border-box}body{margin:0;background:radial-gradient(ellipse at 75% 0,#2c245644,transparent 45%),var(--bg);color:var(--ink);font:15px/1.5 system-ui,-apple-system,sans-serif}button,input,select{font:inherit}button,a,input,select{outline-offset:4px}button:focus-visible,a:focus-visible,input:focus-visible,select:focus-visible{outline:3px solid var(--gold)}a{color:var(--blue)}button{cursor:pointer;color:inherit}header{padding:34px 36px 24px;max-width:1600px;margin:auto}.eyebrow{color:var(--blue);font-size:12px;letter-spacing:.18em;text-transform:uppercase}h1{font-size:clamp(30px,4vw,46px);letter-spacing:-.04em;margin:7px 0}h2{font-size:26px;margin:0}p{margin:7px 0}.muted{color:var(--muted)}.notice{border-left:3px solid var(--gold);background:#ffcf830a;padding:12px 16px;margin:20px 0 0;max-width:1060px}.tools{display:flex;gap:10px;flex-wrap:wrap;margin-top:20px}input,select{border:1px solid var(--line);background:#121c30;color:var(--ink);padding:11px 14px;border-radius:12px}input{min-width:260px;flex:1;max-width:520px}.tools a{align-self:center;padding:9px}.layout{display:grid;grid-template-columns:230px minmax(0,1fr);gap:28px;max-width:1600px;padding:0 36px 36px;margin:auto}aside{position:sticky;top:15px;align-self:start;max-height:94vh;overflow:auto}.feature-button{display:flex;justify-content:space-between;gap:12px;width:100%;text-align:left;border:1px solid transparent;border-radius:11px;background:transparent;padding:10px;color:var(--muted);margin:3px 0}.feature-button[aria-pressed=true]{color:var(--ink);background:#283956;border-color:#789ccc}.feature-button small{color:var(--muted)}.stats{color:var(--muted);font-size:13px;margin-bottom:18px}.stats strong{color:var(--ink)}section{margin:0 0 36px}.section-description{color:var(--muted);max-width:900px;margin:8px 0 18px}.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:16px}.card{border:1px solid var(--line);border-radius:16px;background:var(--panel);overflow:hidden}.screen-button{display:block;border:0;background:#060b15;padding:12px;width:100%;height:440px;cursor:zoom-in}.screen-button img{height:100%;width:100%;object-fit:contain;image-orientation:from-image;display:block}.wide .screen-button{height:270px}.card-copy{padding:15px}.card h3{font-size:17px;line-height:1.3;margin:10px 0}.card p{font-size:12px;color:var(--muted)}.badge{display:inline-block;border:1px solid currentColor;border-radius:7px;padding:4px 8px;font-size:12px;font-weight:750}.main{color:var(--green)}.prototype{color:var(--blue)}.historical{color:var(--gold)}.placeholder{color:var(--purple)}.planned{color:#c6cbd5}.branch{font-size:11px;overflow-wrap:anywhere;color:var(--muted);margin:12px 0}.card a{font-size:12px}.plan{padding:20px;min-height:180px;border-style:dashed}.plan .icon{font-size:28px;margin-bottom:12px}.empty{padding:30px;border:1px dashed var(--line);border-radius:16px;color:var(--muted)}.legend{display:flex;gap:10px;flex-wrap:wrap;margin-top:14px}.legend .badge{font-size:11px}dialog{border:1px solid var(--line);border-radius:18px;padding:0;background:#0e1728;color:var(--ink);width:min(95vw,1100px);max-height:94vh}dialog::backdrop{background:#020611ed}.viewer-head{display:flex;align-items:center;gap:12px;justify-content:space-between;padding:14px 18px;border-bottom:1px solid var(--line)}.viewer-head h2{font-size:18px;margin:0}.viewer-buttons{display:flex;gap:8px;flex-shrink:0}.viewer-buttons button{background:#273650;border:1px solid var(--line);border-radius:9px;padding:8px 12px}.viewport{overflow:auto;max-height:76vh;padding:20px;text-align:center;background:#050910}.viewport img{width:min(520px,100%);height:auto;image-orientation:from-image;display:block;margin:auto}dialog.wide .viewport img{width:100%;max-width:1000px}.viewer-foot{padding:12px 18px;color:var(--muted);font-size:13px}.viewer-foot a{margin-left:12px}footer{max-width:1600px;margin:auto;padding:0 36px 30px;color:var(--muted);font-size:12px}#noscript{padding:20px;color:var(--gold)}@media(min-width:1200px){.card.wide{grid-column:span 2}}@media(max-width:800px){header{padding:24px 20px}.layout{display:block;padding:0 20px 25px}aside{position:static;max-height:none;display:flex;overflow:auto;gap:7px;margin-bottom:22px}.feature-button{white-space:nowrap;width:auto;flex-shrink:0;border-color:var(--line)}.feature-button small{margin-left:8px}.grid{grid-template-columns:repeat(auto-fill,minmax(220px,1fr))}footer{padding:0 20px 25px}.viewer-head{align-items:start;flex-direction:column}.screen-button{height:400px}}@media(prefers-reduced-motion:reduce){*{scroll-behavior:auto!important}}
</style></head><body><header><div class="eyebrow">Jot · visual feature review</div><h1>Every feature, in one gallery.</h1><p class="muted">Real screens grouped by feature. Click a capture to enlarge it; use ← → to move between captures.</p><div class="notice"><strong>One product, several working copies.</strong> Green captures show core app UI. Blue captures are separate previews. Amber captures show earlier UI. Purple marks placeholders. Plans below have no working screen. This is a screen inventory, not a claim that every feature is integrated or release-ready.</div><div class="legend"><span class="badge main">Main app UI</span><span class="badge prototype">Separate preview</span><span class="badge historical">Earlier UI</span><span class="badge placeholder">Placeholder</span><span class="badge planned">Plan / no screen</span></div><div class="tools"><input id="search" aria-label="Search screen titles and captions" type="search" placeholder="Find a screen or feature…"><select id="status" aria-label="Filter capture type"><option value="all">All capture types</option><option value="main">Main app UI</option><option value="prototype">Separate previews</option><option value="historical">Earlier UI only</option><option value="placeholder">Placeholders</option><option value="planned">Plans / no working screen</option></select><a href="../mymind-mobile/index.html">Proposed mobile redesign ↗</a><a href="../mission-map/index.html">Mission map ↗</a><a href="README.md">Coverage & evidence ↗</a></div></header><div class="layout"><aside id="features" aria-label="Features"></aside><main><div class="stats" id="stats"></div><div id="gallery"></div></main></div><dialog id="viewer" aria-labelledby="viewer-title"><div class="viewer-head"><h2 id="viewer-title"></h2><div class="viewer-buttons"><button id="previous" aria-label="Previous screenshot">←</button><button id="next" aria-label="Next screenshot">→</button><button id="close">Close ✕</button></div></div><div class="viewport"><img id="viewer-image" alt=""></div><div class="viewer-foot"><span id="viewer-note"></span><a id="viewer-review">Source review ↗</a></div></dialog><noscript><p id="noscript">Enable JavaScript to filter the gallery. The companion SCREEN_INDEX.md lists every screenshot.</p></noscript><footer>25 November 2026 · Local/offline folder · No remote resources, accounts or analytics. Original screenshot bytes and orientation metadata are preserved. Main-app captures use an isolated current-source copy and disposable content. <a href="SCREEN_INDEX.md">Complete screen index</a>.</footer><script>
const DATA=__DATA__;
const TYPES={main:'Main app UI',prototype:'Separate preview',historical:'Earlier UI',placeholder:'Placeholder',planned:'Plan / no screen'};
const esc=s=>String(s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
let activeFeature='all',activeStatus='all',query='',viewerID=null;
const matches=(s)=> (activeFeature==='all'||s.feature===activeFeature)&&(activeStatus==='all'||s.status===activeStatus)&&(!query||[s.title,s.note,s.branch,DATA.features.find(f=>f.id===s.feature).title].join(' ').toLowerCase().includes(query));
const visibleScreens=()=>DATA.screens.filter(matches);
const visiblePlans=()=>DATA.planned.filter(p=>(activeFeature==='all'||p.feature===activeFeature)&&(activeStatus==='all'||activeStatus==='planned')&&(!query||[p.title,p.note].join(' ').toLowerCase().includes(query)));
function render(){
 const screens=visibleScreens(),plans=visiblePlans();
 document.getElementById('stats').innerHTML=`<strong>${screens.length}</strong> of ${DATA.screens.length} captures · <strong>${plans.length}</strong> planned states · ${DATA.features.length} feature groups · ${esc(DATA.updated)}`;
 document.getElementById('features').innerHTML=[{id:'all',icon:'▦',title:'All features'},...DATA.features].map(f=>`<button class="feature-button" data-feature="${f.id}" aria-pressed="${f.id===activeFeature}"><span>${f.icon} ${esc(f.title)}</span><small>${f.id==='all'?DATA.screens.length:DATA.screens.filter(s=>s.feature===f.id).length}</small></button>`).join('');
 const content=DATA.features.map(f=>{const ss=screens.filter(s=>s.feature===f.id),pp=plans.filter(p=>p.feature===f.id);if(!ss.length&&!pp.length)return '';return `<section aria-label="${esc(f.title)}"><h2>${f.icon} ${esc(f.title)}</h2><p class="section-description">${esc(f.description)}</p><div class="grid">${ss.map(s=>`<article class="card ${s.wide?'wide':''}"><button class="screen-button" data-screen="${s.id}" aria-label="Enlarge ${esc(s.title)}"><img loading="lazy" decoding="async" src="${esc(s.src)}" alt="${esc(s.title)}"></button><div class="card-copy"><span class="badge ${s.status}">${TYPES[s.status]}</span><h3>${esc(s.title)}</h3><p>${esc(s.note)}</p><div class="branch">${esc(s.branch)}</div><a href="${esc(s.review)}">Source review ↗</a></div></article>`).join('')}${pp.map(p=>`<article class="card plan"><div class="icon">◇</div><span class="badge planned">Plan / no screen</span><h3>${esc(p.title)}</h3><p>${esc(p.note)}</p></article>`).join('')}</div></section>`}).join('');
 document.getElementById('gallery').innerHTML=content||'<p class="empty">No screens match these filters. Try All capture types or clear the search.</p>';
}
function selectFeature(id){activeFeature=id;render();}
function showScreen(id){const s=DATA.screens.find(s=>s.id===id);if(!s)return;viewerID=id;const dialog=document.getElementById('viewer');document.getElementById('viewer-title').textContent=s.title;const img=document.getElementById('viewer-image');img.src=s.src;img.alt=s.title;document.getElementById('viewer-note').textContent=TYPES[s.status]+' · '+s.note;document.getElementById('viewer-review').href=s.review;dialog.classList.toggle('wide',!!s.wide);if(!dialog.open)dialog.showModal();}
function move(delta){const list=visibleScreens();if(!list.length)return;const i=list.findIndex(s=>s.id===viewerID);showScreen(list[(i+delta+list.length)%list.length].id);}
document.getElementById('features').addEventListener('click',e=>{const b=e.target.closest('[data-feature]');if(b)selectFeature(b.dataset.feature);});
document.getElementById('gallery').addEventListener('click',e=>{const b=e.target.closest('[data-screen]');if(b)showScreen(b.dataset.screen);});
document.getElementById('search').addEventListener('input',e=>{query=e.target.value.trim().toLowerCase();render();});
document.getElementById('status').addEventListener('change',e=>{activeStatus=e.target.value;render();});
document.getElementById('close').addEventListener('click',()=>document.getElementById('viewer').close());
document.getElementById('previous').addEventListener('click',()=>move(-1));document.getElementById('next').addEventListener('click',()=>move(1));
document.addEventListener('keydown',e=>{if(!document.getElementById('viewer').open)return;if(e.key==='ArrowRight'){e.preventDefault();move(1);}if(e.key==='ArrowLeft'){e.preventDefault();move(-1);}if(e.key==='Escape')document.getElementById('viewer').close();});
render();
</script></body></html>'''
page=page.replace('__DATA__',json.dumps(data,ensure_ascii=False).replace('<','\\u003c'))
(OUT/'index.html').write_text(page)
rows=['# Jot screen index','', '25 November 2026 · Generated from real captures. Types are explicit; planned states have no screenshots.','', '| Feature | Screen | Type | Original source |','| --- | --- | --- | --- |']
for s in screens:rows.append(f"| {F[s['feature']]['title']} | {s['title']} | {s['status']} | [Original](<{s['source']}>) |")
rows+=['','## Planned states without a working screen','']+[f"- **{p['title']}**: {p['note']}" for p in data['planned']]
if missing:rows+=['','## Capture gaps','']+['- '+p for p in missing]
(OUT/'SCREEN_INDEX.md').write_text('\n'.join(rows)+'\n')
print(json.dumps({'screens':len(screens),'features':len(F),'planned':len(planned),'missing':missing,'html':str(OUT/'index.html')}))
