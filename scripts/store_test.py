#!/usr/bin/env python3
"""A small App Store Connect of our own, on this machine: store.py fills its page, fills it again, and sends it. No network, no real key.
It refuses what Apple would: a field that its documentation does not know, a wrong kind, a token that the key has not signed."""
import base64, hashlib, http.server, json, os, pathlib, re, struct, subprocess, sys, tempfile, threading, urllib.parse, zlib

HERE = pathlib.Path(__file__).resolve().parent
TMP = pathlib.Path(tempfile.mkdtemp())
AGE = 'advertising alcoholTobaccoOrDrugUseOrReferences contests gambling gamblingSimulated gunsOrOtherWeapons healthOrWellnessTopics lootBox medicalOrTreatmentInformation messagingAndChat parentalControls profanityOrCrudeHumor ageAssurance sexualContentGraphicAndNudity sexualContentOrNudity socialMedia socialMediaAgeRestricted sharedLocation datingAndRelationships horrorOrFearThemes matureOrSuggestiveThemes unrestrictedWebAccess userGeneratedContent violenceCartoonOrFantasy violenceRealisticProlongedGraphicOrSadistic violenceRealistic'
KNOWN = {k: set(v.split()) for k, v in dict(  # from developer.apple.com/documentation/appstoreconnectapi, 2026-12-28
    ageRatingDeclarations=AGE, appInfos='', apps='contentRightsDeclaration primaryLocale', appInfoLocalizations='locale name subtitle privacyPolicyUrl privacyPolicyText privacyChoicesUrl',
    appStoreVersions='copyright earliestReleaseDate platform releaseType reviewType usesIdfa versionString', appScreenshots='fileName fileSize uploaded sourceFileChecksum',
    appStoreVersionLocalizations='locale description keywords marketingUrl promotionalText supportUrl whatsNew', appScreenshotSets='screenshotDisplayType',
    appStoreReviewDetails='contactEmail contactFirstName contactLastName contactPhone demoAccountName demoAccountPassword demoAccountRequired notes', reviewSubmissions='platform submitted canceled',
    reviewSubmissionItems='', territoryAvailabilities='available releaseDate preOrderEnabled', appPriceSchedules='', appAvailabilities='availableInNewTerritories').items()}
DB, LOG = {}, []


def put(kind, id, attributes=None, **to): DB.setdefault(kind, {})[id] = dict(type=kind, id=id, attributes=attributes or {}, to=to); return DB[kind][id]
def out(x): return dict(type=x['type'], id=x['id'], attributes={k: v for k, v in x['attributes'].items() if k != 'demoAccountPassword' or v}, relationships={k: {'data': {'id': v}} for k, v in x['to'].items() if isinstance(v, str)})
def mine(kind, **to): return [x for x in DB.get(kind, {}).values() if all(x['to'].get(k) == v for k, v in to.items())]


put('apps', 'A', dict(bundleId='app.waqti.thameen')); put('apps', 'B', dict(bundleId='org.other'))
put('appInfos', 'I', dict(state='PREPARE_FOR_SUBMISSION'), app='A'); put('ageRatingDeclarations', 'G', appInfo='I'); put('appInfoLocalizations', 'IL', dict(locale='ar-SA', name='?'), appInfo='I')
put('appStoreVersions', 'V', dict(versionString='1.0', appVersionState='PREPARE_FOR_SUBMISSION'), app='A'); put('appStoreVersions', 'W', dict(versionString='2.2.1', appVersionState='WAITING_FOR_REVIEW'), app='B')
put('appStoreReviewDetails', 'D', dict(contactFirstName='Sami', contactLastName='S', contactPhone='+962', contactEmail='s@example.org'), appStoreVersion='W')
for n in ('JOR', 'USA', 'CHN'): put('territories', n)
put('appPriceSchedules', 'empty', app='A')  # New apps can have a schedule without prices.
put('appPricePoints', 'P9', dict(customerPrice='0.99')); put('appPricePoints', 'P0', dict(customerPrice='0.0'))
put('builds', 'X', dict(version='32', processingState='VALID', expired=False), app='A')


class Apple(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def answer(self, code, body=None):
        b = json.dumps(body).encode() if body is not None else b''; self.send_response(code); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def refuse(self, code, why): self.answer(code, dict(errors=[dict(title=why, detail='')]))

    def do(self):
        raw = self.rfile.read(int(self.headers.get('Content-Length') or 0)); u = urllib.parse.urlparse(self.path); q = urllib.parse.parse_qs(u.query); how = self.command
        if u.path.startswith('/up/'): SENT.setdefault(u.path[4:], b''); SENT[u.path[4:]] += raw; return self.answer(200)
        head, body, sign = self.headers['Authorization'].split(' ')[1].split('.'); s = base64.urlsafe_b64decode(sign + '=='); num = lambda b: (lambda v: b'\x02' + bytes([len(v)]) + v)((b'\0' if b.lstrip(b'\0')[:1] > b'\x7f' else b'') + b.lstrip(b'\0'))
        der = num(s[:32]) + num(s[32:]); (TMP / 's').write_bytes(b'\x30' + bytes([len(der)]) + der)
        if subprocess.run(['openssl', 'dgst', '-sha256', '-verify', TMP / 'pub', '-signature', TMP / 's'], input=f'{head}.{body}'.encode(), capture_output=True).returncode: return self.refuse(401, 'not signed by the key')
        LOG.append(f'{how} {u.path}'); w = u.path.split('/')[2:]
        if how == 'GET':
            if len(w) == 1:
                r = list(DB.get(w[0], {}).values())
                if 'filter[bundleId]' in q: r = [x for x in r if x['attributes']['bundleId'] == q['filter[bundleId]'][0]]
                if 'filter[app]' in q: r = [x for x in r if x['to'].get('app') == q['filter[app]'][0]]
                if 'filter[state]' in q: r = [x for x in r if x['attributes']['state'] in q['filter[state]'][0].split(',')]
                return self.answer(200, dict(data=[out(x) for x in r]))
            owner, id, what = w[0], w[1], w[2]; r = None
            if what == 'appPricePoints': r = list(DB['appPricePoints'].values())
            elif what == 'manualPrices': r = [DB['appPricePoints'][k] for k in PRICE]
            elif what in ('ageRatingDeclaration', 'appStoreReviewDetail', 'appPriceSchedule', 'appAvailabilityV2', 'build'):
                kind = dict(ageRatingDeclaration='ageRatingDeclarations', appStoreReviewDetail='appStoreReviewDetails', appPriceSchedule='appPriceSchedules', appAvailabilityV2='appAvailabilities', build='builds')[what]
                r = mine(kind, **{dict(appInfos='appInfo', appStoreVersions='appStoreVersion', apps='app')[owner]: id})
                if what == 'build': r = [DB['builds'][DB[owner][id]['to']['build']]] if DB[owner][id]['to'].get('build') else []
                return self.answer(200, dict(data=out(r[0]))) if r else self.refuse(404, 'NOT_FOUND')
            else:
                kind = 'reviewSubmissionItems' if what == 'items' else what
                r = mine(kind, **{dict(appInfos='appInfo', appStoreVersions='appStoreVersion', apps='app', appStoreVersionLocalizations='appStoreVersionLocalization', appScreenshotSets='appScreenshotSet', reviewSubmissions='reviewSubmission', appAvailabilities='availability')[owner]: id})
            return self.answer(200, dict(data=[out(x) for x in r]))
        if how == 'DELETE': del DB[w[0]][w[1]]; return self.answer(204)
        d = json.loads(raw)
        if len(w) > 2 and w[2] == 'relationships':
            if w[3] == 'build': DB[w[0]][w[1]]['to']['build'] = d['data']['id']
            else: ORDER[w[1]] = [x['id'] for x in d['data']]
            return self.answer(204)
        included, d = d.get('included', []), d['data']; a = d.get('attributes', {}); to = {k: v['data']['id'] for k, v in d.get('relationships', {}).items() if isinstance(v['data'], dict)}
        if d['type'] != w[0] or d.get('id') != (w[1] if len(w) > 1 else None) or set(a) - KNOWN[w[0]]: return self.refuse(409, f"{w[0]} does not know {set(a) - KNOWN.get(w[0], set())}")
        if how == 'PATCH':
            x = DB[w[0]][w[1]]; x['attributes'].update(a); x['to'].update(to)
            if a.get('uploaded'): good = hashlib.md5(SENT[x['id']]).hexdigest() == a['sourceFileChecksum'] and len(SENT[x['id']]) == x['attributes']['fileSize']; x['attributes']['assetDeliveryState'] = dict(state='COMPLETE' if good else 'FAILED')
            if a.get('submitted'): x['attributes']['state'] = 'WAITING_FOR_REVIEW'; DB['appStoreVersions']['V']['attributes']['appVersionState'] = 'WAITING_FOR_REVIEW'
            return self.answer(200, dict(data=out(x)))
        x = put(w[0], f'{w[0][:4]}{len(LOG)}', a, **to)
        if w[0] == 'reviewSubmissions': x['attributes']['state'] = 'READY_FOR_REVIEW'
        for i in included if w[0] == 'appAvailabilities' else []: put('territoryAvailabilities', i['id'], i['attributes'], availability=x['id'], territory=i['relationships']['territory']['data']['id'])
        if w[0] == 'appPriceSchedules': PRICE.append(included[0]['relationships']['appPricePoint']['data']['id'])
        o = out(x)
        if w[0] == 'appScreenshots': n, k = a['fileSize'], a['fileSize'] // 2; o['attributes']['uploadOperations'] = [dict(method='PUT', url=f'http://127.0.0.1:{PORT}/up/{x["id"]}', offset=s, length=l, requestHeaders=[dict(name='Content-Type', value='image/png')]) for s, l in ((0, k), (k, n - k))]
        self.answer(201, dict(data=o))
    do_GET = do_POST = do_PATCH = do_DELETE = do_PUT = do


SENT, ORDER, PRICE = {}, {}, []
server = http.server.HTTPServer(('127.0.0.1', 0), Apple); PORT = server.server_port; threading.Thread(target=server.serve_forever, daemon=True).start()
subprocess.run(['openssl', 'genpkey', '-algorithm', 'EC', '-pkeyopt', 'ec_paramgen_curve:P-256', '-out', TMP / 'key'], check=True, capture_output=True); subprocess.run(['openssl', 'pkey', '-in', TMP / 'key', '-pubout', '-out', TMP / 'pub'], check=True, capture_output=True)
for folder, (w, h) in dict([('iphone-6.9', (1320, 2868)), ('iphone-6.3', (1206, 2622)), ('ipad-13', (2064, 2752))]).items():
    (TMP / 'pictures' / folder).mkdir(parents=True); piece = lambda k, b: struct.pack('>I', len(b)) + k + b + struct.pack('>I', zlib.crc32(k + b))
    for n in (1, 2, 10): (TMP / 'pictures' / folder / f'{n}.png').write_bytes(b'\x89PNG\r\n\x1a\n' + piece(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + piece(b'tEXt', f'{folder}{n}'.encode() * 40) + piece(b'IEND', b''))
ENV = {**os.environ, 'ASC_BASE': f'http://127.0.0.1:{PORT}', 'P8': (TMP / 'key').read_text(), 'KEY': 'K', 'ISSUER': 'I', 'PICTURES': str(TMP / 'pictures'), 'PAUSE': '0', 'PYTHONIOENCODING': 'utf-8'}


def run(what, code=0, **more):
    LOG.clear(); r = subprocess.run([sys.executable, HERE / 'store.py', what], capture_output=True, text=True, encoding='utf-8', env={**ENV, **more}); print(f'--- {what} {more and list(more)} -> {r.returncode}\n' + r.stdout.strip() + r.stderr[-600:]); assert r.returncode == code, what; return r.stdout


run('fill'); page = json.loads((HERE.parent / 'store/ios/page.json').read_text(encoding='utf-8')); A = lambda k, i: DB[k][i]['attributes']
text = mine('appStoreVersionLocalizations')[0]['attributes']; info = A('appInfoLocalizations', 'IL'); v = A('appStoreVersions', 'V')
assert text['keywords'] == page['keywords'] and 'ركوة ومحبرة' in text['description'] and info['subtitle'] == page['subtitle'] and info['privacyPolicyUrl'] == page['privacy']
assert (v['versionString'], v['releaseType']) == ('2.10.0', 'AFTER_APPROVAL') and DB['appStoreVersions']['V']['to']['build'] == 'X' and DB['appInfos']['I']['to'] == dict(app='A', primaryCategory='BOOKS', secondaryCategory='EDUCATION')
assert A('ageRatingDeclarations', 'G') == page['age'] and PRICE == ['P0'] and {t['to']['territory']: t['attributes']['available'] for t in mine('territoryAvailabilities')} == dict(JOR=True, USA=True, CHN=False)
assert len(ORDER) == 3 and all([DB['appScreenshots'][i]['attributes']['fileName'] for i in o] == ['1.png', '2.png', '10.png'] for o in ORDER.values())
d = mine('appStoreReviewDetails', appStoreVersion='V')[0]['attributes']; assert d['contactFirstName'] == 'Sami' and 'demo account' in d['notes'] and 'contentRightsDeclaration' not in A('apps', 'A')
said = run('fill'); assert 'there already' in said and not [x for x in LOG if x.startswith(('DELETE', 'POST'))], 'the second time nothing is sent again'
said = run('send', 1); assert 'still missing' in said and v['appVersionState'] == 'PREPARE_FOR_SUBMISSION'
said = run('fill', REVIEW_ACCOUNT='r@example.org', REVIEW_PASSWORD='a-word-of-secret', RIGHTS='yes'); assert 'a-word' not in said and 'Sami' not in said and 'r@example' not in said, 'nothing private is printed'
said = run('send'); assert 'SENT TO REVIEW' in said and v['appVersionState'] == 'WAITING_FOR_REVIEW' and mine('reviewSubmissionItems')[0]['to']['appStoreVersion'] == 'V'
said = run('fill', 1); assert 'no version is open' in said
A('appStoreVersions', 'V')['appVersionState'] = 'PREPARE_FOR_SUBMISSION'; text['locale'] = 'x'; KNOWN['appStoreVersions'].discard('usesIdfa'); assert 'does not know' in run('fill', 1)
print('ALL GOOD')
