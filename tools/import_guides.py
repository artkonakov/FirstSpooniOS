"""Refresh the shared guide index, illustrations and localized onboarding copy."""
import re
import shutil
from import_android_assets import APP, ROOT, read_strings, write_xcstrings, write_json

src=ROOT.parent/'FirstSpoon Android/app/src/main'
res=src/'res'
kt=(src/'java/com/firstspoon/app/ui/guides/FeedingGuide.kt').read_text()
sources={k:dict(label=l,url=u) for k,l,u in re.findall(r'(\w+)\(R.string.(\w+),\s*"(https:[^"]+)"',kt)}
guides=[]
for key,body in re.findall(r'id = "([\w-]+)",(.*?)\n    \)[,;]',kt,re.S):
    item=dict(id=key,emergency='emergency = true' in body)
    for field in ['cardTitle','title','lead','cover']:
        item[field]=re.search(field+r' = R.\w+.(\w+)',body)[1]
    item['sections']=[dict(body=b,title=t) for b,t in re.findall(r'GuideSection\(R.string.(\w+)(?:, R.string.(\w+))?\)',body)]
    item['sources']=[sources[s] for s in re.findall(r'GuideSource\.(\w+)',body)]
    assert len(item['sections'])==body.count('GuideSection(') and item['sources']
    guides.append(item)
assert len(guides)==kt.count('id = "')
write_json(APP/'guides.json',guides)
shutil.copy(res/'drawable-nodpi/empty_diary.webp', APP/'empty_diary.webp')
for prefix in ['feeding_guide','onboarding','readiness']:
    for f in (res/'drawable-nodpi').glob(prefix+'_*.webp'):
        shutil.copyfile(f,APP/f.name)
def strings(folder):
    return read_strings(res/folder/'readiness.xml') | {k:v for k,v in read_strings(res/folder/'strings.xml').items() if k.startswith(('allergen_badge','diary_photo_count#','home_today_series','home_menu_', 'stats_', 'diary_choose_product','rec_reason_done','rec_done_tomorrow','handoff_', 'assistant_', 'onb_birth_', 'onb_eczema_', 'guides_','onb_goal','onb_solids','notif_','rec_refused','paywall_','answer_yes','catalog_reaction','reaction_','entry_amount','entry_reaction','welcome_intro','welcome_app_name','amount_','status_reaction')) and 'RuStore' not in v}
write_xcstrings(APP/'Localizable.xcstrings',strings('values'),strings('values-en'),merge=True)
# Keep line breaks consistent with the shared copy rules.
import runpy
typography = runpy.run_path(str(ROOT.parent/'FirstSpoon Android/tools/typograph.py'))
typography['_ios'](APP/'Localizable.xcstrings',False)

# Convert flat VectorDrawables to original-color iOS vector assets.
import xml.etree.ElementTree as ET
ns='{http://schemas.android.com/apk/res/android}'
for file in (res/'drawable').glob('ic_entry_*.xml'):
    root=ET.parse(file).getroot()
    svg=ET.Element('svg',xmlns='http://www.w3.org/2000/svg',width='48',height='48',
                   viewBox='0 0 '+root.get(ns+'viewportWidth')+' '+root.get(ns+'viewportHeight'))
    for path in root:
        shape=ET.SubElement(svg,'path',d=path.attrib[ns+'pathData'],fill=path.get(ns+'fillColor','none'))
        for attr,key in [('strokeColor','stroke'),('strokeWidth','stroke-width'),('strokeLineCap','stroke-linecap')]:
            if ns+attr in path.attrib: shape.set(key,path.get(ns+attr))
    folder=APP/'Assets.xcassets'/(file.stem+'.imageset')
    folder.mkdir(exist_ok=True)
    name=file.stem+'.svg'
    ET.ElementTree(svg).write(folder/name,encoding='utf-8')
    write_json(folder/'Contents.json',dict(images=[dict(filename=name,idiom='universal')],info=dict(author='xcode',version=1),
        properties={'preserves-vector-representation':True,'template-rendering-intent':'original'}))

bowl = APP/'Assets.xcassets'/'first_foods_bowl.imageset'
bowl.mkdir(exist_ok=True)
shutil.copyfile(ROOT.parent/'FirstSpoon Android/design/welcome/first-foods-bowl.svg', bowl/'bowl.svg')
write_json(bowl/'Contents.json',dict(images=[dict(filename='bowl.svg',idiom='universal')],info=dict(author='xcode',version=1),
    properties={'preserves-vector-representation':True,'template-rendering-intent':'original'}))
