"""The App Store page and the sending for review, with the App Store Connect key.

  appstore.py info      prints what the store has now (versions, builds, contact, price…)
  appstore.py prepare   fills the store page: texts, category, age rating, pictures, build
  appstore.py submit    sends the prepared version to Apple's review

What the API cannot do (the «App Privacy» answers) is done on the website.
"""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

BUNDLE = 'com.alemad.alemad'
VERSION = os.environ.get('VERSION', '1.8.0')
API = 'https://api.appstoreconnect.apple.com'
clean = lambda s: ''.join(s.split())
KEYID, ISSUER = clean(os.environ['KEYID']), clean(os.environ['ISSUER'])
SITE = 'https://www774475437-svg.github.io/alemad/'

NAME = 'سلمان العماد'
SUBTITLE = 'دروس الشيخ وخطبه ومؤلفاته'
KEYWORDS = 'سلمان العماد,دروس,خطب,محاضرات,ردود,فتاوى,متون,مفتاح العلوم,مصحف,أذكار,سلفي,صوتيات,شرح'
PROMO = 'التطبيق الرسمي للشيخ سلمان بن صالح العماد حفظه الله: دروسه وخطبه وردوده ومؤلفاته في مكان واحد.'
DESCRIPTION = """التطبيق الرسمي للشيخ سلمان بن صالح العماد حفظه الله، يجمع علمه في مكان واحد مرتّباً كما في موقعه الرسمي:

• الدروس: السلاسل العلمية مرتبة على الفنون (العقيدة، الفقه، الحديث، التفسير، النحو، السيرة…) مع ما أنجزته من كل سلسلة.
• الخطب والمحاضرات والردود والتلاوات: استمع وأكمل من حيث توقفت، ونزّل ما تشاء للاستماع بلا إنترنت.
• المتون العلمية: «مفتاح العلوم» بمستوياته السبعة التي رتّبها الشيخ.
• المكتبة: مؤلفات الشيخ وكتبه، تُقرأ داخل التطبيق.
• المقالات والفتاوى والقصائد.
• اسأل الدروس: اكتب مسألتك فيجمع لك كلام الشيخ فيها من دروسه مع الدقيقة التي تكلّم فيها.
• اسأل الشيخ: أرسل سؤالك ويصلك إشعار عند الجواب.
• المصحف الشريف برواية حفص بلا إنترنت، والأذكار، ومواقيت الصلاة والقبلة.

التطبيق مجاني وبلا إعلانات."""
REVIEW_NOTES = """1. Screen recording: attached to our reply in App Review (recorded on a physical iPhone, latest iOS). It starts at app launch and shows browsing lessons, playing audio, reading a book, the Quran, and the account flow: create account, sign in, and delete account (My Account > Delete Account).

2. Purpose and audience: the official app of Sheikh Salman bin Saleh Al-Emad, an Islamic scholar, published with his permission. It is for Arabic-speaking Muslims who study his lessons. It gathers his lessons, sermons, lectures, books and articles (from his official site sh-salman.com) in one organized place, with offline listening and reading, plus the Holy Quran, adhkar and prayer times.

3. How to use: no setup is needed. Every feature works without an account. Sign-in is optional (email, Google or Apple) and only syncs bookmarks and lets a user send a question to the Sheikh. Main tabs: Home (sections, Quran), Lessons, Library, More. Demo account is not required; reviewers can create an account in seconds with Sign in with Apple, and delete it from My Account > Delete Account.

4. External services: Firebase (Authentication, Cloud Firestore, Realtime Database, App Check, Cloud Messaging) by Google; Sign in with Apple; Google Sign-In; Google Gemini via Firebase AI Logic (the "Ask the lessons" search, which only quotes the Sheikh's own lessons and links to the exact minute); the Sheikh's official site sh-salman.com and his YouTube and Telegram channels (audio and video sources); GitHub Pages / jsDelivr (static data files); everyayah.com (Quran recitation audio); turath.io (book reading).

5. Regional differences: none. The app works the same in all regions (it is not offered in China mainland).

6. Regulated industry / third-party material: not a regulated industry. All lessons, books and audio belong to Sheikh Salman Al-Emad and are published with his permission, from his own official site and channels. The Quran text is public domain.

7. In-App Purchase: none. The app is completely free with no ads and no purchases.

User content: users can only send a private question to the Sheikh's team; nothing is published publicly, so there is no public user-generated content.
Contact: +1 313 788 0802"""


def token():
    now = int(time.time())
    return jwt.encode({'iss': ISSUER, 'iat': now, 'exp': now + 900, 'aud': 'appstoreconnect-v1'},
                      os.environ['KEY'].strip() + '\n', algorithm='ES256', headers={'kid': KEYID})


def call(method, path, body=None, ok_fail=False):
    url = path if path.startswith('http') else API + (path if path.startswith('/v') else '/v1' + path)
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={'Authorization': 'Bearer ' + token(), 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode('utf-8', 'replace')
        print('!! %d %s %s: %s' % (e.code, method, url.split('?')[0].replace(API, ''), text[:4000]), flush=True)
        if ok_fail:
            return None
        raise SystemExit(1)


def app():
    a = call('GET', '/apps?filter%5BbundleId%5D=' + BUNDLE)['data'][0]
    return a


def version(a, make=False):
    vs = call('GET', '/apps/%s/appStoreVersions?filter%%5Bplatform%%5D=IOS&limit=20' % a['id'])['data']
    for v in vs:
        if v['attributes']['appStoreState'] in ('PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED',
                                                'METADATA_REJECTED', 'INVALID_BINARY'):
            if v['attributes']['versionString'] != VERSION:
                call('PATCH', '/appStoreVersions/' + v['id'], {'data': {'type': 'appStoreVersions', 'id': v['id'],
                                                                         'attributes': {'versionString': VERSION}}})
            return v
    if not make:
        return None
    return call('POST', '/appStoreVersions', {'data': {'type': 'appStoreVersions',
                                                       'attributes': {'platform': 'IOS', 'versionString': VERSION},
                                                       'relationships': {'app': {'data': {'type': 'apps', 'id': a['id']}}}}})['data']


def info():
    a = app()
    print('app:', a['id'], json.dumps(a['attributes'], ensure_ascii=False)[:600])
    for v in call('GET', '/apps/%s/appStoreVersions?limit=20' % a['id'])['data']:
        print('version:', v['id'], v['attributes']['versionString'], v['attributes']['appStoreState'], v['attributes']['platform'])
    for b in call('GET', '/builds?filter%%5Bapp%%5D=%s&sort=-uploadedDate&limit=6&include=preReleaseVersion' % a['id'])['data']:
        print('build:', b['id'], b['attributes']['version'], b['attributes']['processingState'], b['attributes']['uploadedDate'])
    d = call('GET', '/apps/%s/betaAppReviewDetail' % a['id'], ok_fail=True)
    if d:
        at = d['data']['attributes']
        print('beta contact:', at.get('contactFirstName'), at.get('contactLastName'), 'phone set' if at.get('contactPhone') else 'no phone', at.get('contactEmail'))
    infos = call('GET', '/apps/%s/appInfos' % a['id'])['data']
    for i in infos:
        print('appInfo:', i['id'], i['attributes'].get('appStoreState') or i['attributes'].get('state'))
        for l in call('GET', '/appInfos/%s/appInfoLocalizations' % i['id'])['data']:
            print('  loc:', l['attributes']['locale'], l['attributes'].get('name'), l['attributes'].get('privacyPolicyUrl'))
        ar = call('GET', '/appInfos/%s/ageRatingDeclaration' % i['id'], ok_fail=True)
        if ar:
            print('  age:', json.dumps(ar['data']['attributes']))
    print('price schedule:', bool(call('GET', '/apps/%s/appPriceSchedule' % a['id'], ok_fail=True)))
    av = call('GET', '/apps/%s/appAvailabilityV2' % a['id'], ok_fail=True)
    print('availability:', json.dumps(av['data']['attributes']) if av else None)


def contact(a):
    d = call('GET', '/apps/%s/betaAppReviewDetail' % a['id'], ok_fail=True)
    at = (d or {}).get('data', {}).get('attributes', {})
    return {'contactFirstName': os.environ.get('CONTACT_FIRST') or at.get('contactFirstName') or 'Ahmed',
            'contactLastName': os.environ.get('CONTACT_LAST') or at.get('contactLastName') or 'Alzokari',
            'contactPhone': os.environ.get('CONTACT_PHONE') or at.get('contactPhone'),
            'contactEmail': os.environ.get('CONTACT_EMAIL') or at.get('contactEmail') or 'www774475437@gmail.com'}


def upload_screens(loc_id, folder):
    files = sorted(f for f in os.listdir(folder) if f.endswith(('.png', '.jpg')))
    if not files:
        print('no pictures in', folder)
        return
    sets = call('GET', '/appStoreVersionLocalizations/%s/appScreenshotSets' % loc_id)['data']
    for s in sets:
        if s['attributes']['screenshotDisplayType'] == 'APP_IPHONE_67':
            for sh in call('GET', '/appScreenshotSets/%s/appScreenshots' % s['id'])['data']:
                call('DELETE', '/appScreenshots/' + sh['id'], ok_fail=True)
            sid = s['id']
            break
    else:
        sid = call('POST', '/appScreenshotSets', {'data': {'type': 'appScreenshotSets',
                                                           'attributes': {'screenshotDisplayType': 'APP_IPHONE_67'},
                                                           'relationships': {'appStoreVersionLocalization': {'data': {
                                                               'type': 'appStoreVersionLocalizations', 'id': loc_id}}}}})['data']['id']
    for f in files[:10]:
        data = open(os.path.join(folder, f), 'rb').read()
        sh = call('POST', '/appScreenshots', {'data': {'type': 'appScreenshots',
                                                       'attributes': {'fileName': f, 'fileSize': len(data)},
                                                       'relationships': {'appScreenshotSet': {'data': {'type': 'appScreenshotSets', 'id': sid}}}}})['data']
        for op in sh['attributes']['uploadOperations']:
            part = data[op['offset']:op['offset'] + op['length']]
            req = urllib.request.Request(op['url'], method=op['method'], data=part,
                                         headers={h['name']: h['value'] for h in op['requestHeaders']})
            urllib.request.urlopen(req, timeout=120).read()
        call('PATCH', '/appScreenshots/' + sh['id'], {'data': {'type': 'appScreenshots', 'id': sh['id'], 'attributes': {
            'uploaded': True, 'sourceFileChecksum': hashlib.md5(data).hexdigest()}}})
        print('picture sent:', f, flush=True)


AGE_NONE = ['alcoholTobaccoOrDrugUseOrReferences', 'contests', 'gamblingSimulated', 'horrorOrFearThemes',
            'matureOrSuggestiveThemes', 'medicalOrTreatmentInformation', 'profanityOrCrudeHumor',
            'sexualContentGraphicAndNudity', 'sexualContentOrNudity', 'violenceCartoonOrFantasy', 'violenceRealistic',
            'violenceRealisticProlongedGraphicOrSadistic', 'gunsOrOtherWeapons']
AGE_FALSE = ['gambling', 'unrestrictedWebAccess', 'lootBox', 'messagingAndChat', 'parentalControls', 'ageAssurance',
             'userGeneratedContent', 'advertising', 'healthOrWellnessTopics']


def prepare():
    a = app()
    call('PATCH', '/apps/' + a['id'], {'data': {'type': 'apps', 'id': a['id'], 'attributes': {
        'contentRightsDeclaration': 'USES_THIRD_PARTY_CONTENT'}}}, ok_fail=True)
    v = version(a, make=True)
    print('version', v['id'], v['attributes']['versionString'], v['attributes']['appStoreState'])
    call('PATCH', '/appStoreVersions/' + v['id'], {'data': {'type': 'appStoreVersions', 'id': v['id'], 'attributes': {
        'copyright': '2026 الشيخ سلمان بن صالح العماد', 'releaseType': 'AFTER_APPROVAL'}}}, ok_fail=True)

    # App information: name, subtitle, privacy page, category, age rating.
    infos = call('GET', '/apps/%s/appInfos' % a['id'])['data']
    ai = [i for i in infos if (i['attributes'].get('appStoreState') or i['attributes'].get('state')) not in ('READY_FOR_SALE', 'READY_FOR_DISTRIBUTION')]
    ai = (ai or infos)[0]
    for l in call('GET', '/appInfos/%s/appInfoLocalizations' % ai['id'])['data']:
        call('PATCH', '/appInfoLocalizations/' + l['id'], {'data': {'type': 'appInfoLocalizations', 'id': l['id'], 'attributes': {
            'name': NAME, 'subtitle': SUBTITLE, 'privacyPolicyUrl': SITE + 'privacy.html'}}}, ok_fail=True)
    call('PATCH', '/appInfos/' + ai['id'], {'data': {'type': 'appInfos', 'id': ai['id'], 'relationships': {
        'primaryCategory': {'data': {'type': 'appCategories', 'id': 'EDUCATION'}},
        'secondaryCategory': {'data': {'type': 'appCategories', 'id': 'BOOKS'}}}}}, ok_fail=True)
    ar = call('GET', '/appInfos/%s/ageRatingDeclaration' % ai['id'], ok_fail=True)
    if ar:
        rid = ar['data']['id']
        have = ar['data']['attributes']
        skip = {'kidsAgeBand', 'ageRatingOverride', 'ageRatingOverrideV2', 'koreaAgeRatingOverride',
                'gracRatingClassificationNumber', 'developerAgeRatingInfoUrl'}
        # Nothing of these in the app: every question answered «none» / «no», all in one request;
        # where Apple says a question takes the other kind of answer, it is changed and sent again.
        attrs = {k: ('NONE' if k in AGE_NONE else False) for k in have if k not in skip}
        for _ in range(6):
            url = API + '/v1/ageRatingDeclarations/' + rid
            req = urllib.request.Request(url, method='PATCH', data=json.dumps({'data': {
                'type': 'ageRatingDeclarations', 'id': rid, 'attributes': attrs}}).encode(),
                headers={'Authorization': 'Bearer ' + token(), 'Content-Type': 'application/json'})
            try:
                urllib.request.urlopen(req, timeout=60).read()
                break
            except urllib.error.HTTPError as e:
                errs = json.loads(e.read().decode()).get('errors', [])
                fixed = False
                for er in errs:
                    d = er.get('detail', '')
                    m = __import__('re').search(r"attribute '(\w+)'", d)
                    if not m:
                        continue
                    k = m.group(1)
                    if 'Expected a BOOLEAN' in d:
                        attrs[k] = False; fixed = True
                    elif 'Expected a STRING' in d or 'Expected one of' in d:
                        attrs[k] = 'NONE'; fixed = True
                    elif 'must provide a value' in d:
                        attrs.setdefault(k, 'NONE' if k in AGE_NONE else False); fixed = True
                print('age rating:', [er.get('detail') for er in errs][:4], flush=True)
                if not fixed:
                    break
        print('age rating answered', flush=True)

    # The version's texts (every language the app has) and pictures.
    for l in call('GET', '/appStoreVersions/%s/appStoreVersionLocalizations' % v['id'])['data']:
        call('PATCH', '/appStoreVersionLocalizations/' + l['id'], {'data': {'type': 'appStoreVersionLocalizations', 'id': l['id'],
             'attributes': {'description': DESCRIPTION, 'keywords': KEYWORDS, 'promotionalText': PROMO,
                            'supportUrl': SITE, 'marketingUrl': 'https://sh-salman.com'}}}, ok_fail=True)
        if os.environ.get('SHOTS'):
            upload_screens(l['id'], os.environ['SHOTS'])

    # Contact for the reviewers.
    c = contact(a)
    det = call('GET', '/appStoreVersions/%s/appStoreReviewDetail' % v['id'], ok_fail=True)
    attrs = dict(c, demoAccountRequired=False, notes=REVIEW_NOTES)
    attrs = {k: val for k, val in attrs.items() if val is not None}
    if det and det.get('data'):
        call('PATCH', '/appStoreReviewDetails/' + det['data']['id'], {'data': {'type': 'appStoreReviewDetails',
             'id': det['data']['id'], 'attributes': attrs}}, ok_fail=True)
    else:
        call('POST', '/appStoreReviewDetails', {'data': {'type': 'appStoreReviewDetails', 'attributes': attrs,
             'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': v['id']}}}}}, ok_fail=True)
    if not c['contactPhone']:
        print('!! no contact phone: add CONTACT_PHONE or fill it on the website', flush=True)

    # Free, in every country.
    if not call('GET', '/apps/%s/appPriceSchedule' % a['id'], ok_fail=True):
        pts = call('GET', '/apps/%s/appPricePoints?filter%%5Bterritory%%5D=USA&limit=10' % a['id'])['data']
        free = [p for p in pts if float(p['attributes']['customerPrice']) == 0][0]
        call('POST', '/appPriceSchedules', {'data': {'type': 'appPriceSchedules', 'relationships': {
            'app': {'data': {'type': 'apps', 'id': a['id']}},
            'baseTerritory': {'data': {'type': 'territories', 'id': 'USA'}},
            'manualPrices': {'data': [{'type': 'appPrices', 'id': '${p0}'}]}}},
            'included': [{'type': 'appPrices', 'id': '${p0}', 'attributes': {'startDate': None},
                          'relationships': {'appPricePoint': {'data': {'type': 'appPricePoints', 'id': free['id']}}}}]}, ok_fail=True)
        print('price set: free', flush=True)
    if not call('GET', '/apps/%s/appAvailabilityV2' % a['id'], ok_fail=True):
        terr = []
        url = '/territories?limit=200'
        while url:
            r = call('GET', url)
            terr += [t['id'] for t in r['data']]
            url = r.get('links', {}).get('next')
        inc = [{'type': 'territoryAvailabilities', 'id': '${t%d}' % i, 'attributes': {'available': True},
                'relationships': {'territory': {'data': {'type': 'territories', 'id': t}}}} for i, t in enumerate(terr)]
        call('POST', '/v2/appAvailabilities', {'data': {'type': 'appAvailabilities', 'attributes': {'availableInNewTerritories': True},
             'relationships': {'app': {'data': {'type': 'apps', 'id': a['id']}},
                               'territoryAvailabilities': {'data': [{'type': 'territoryAvailabilities', 'id': x['id']} for x in inc]}}},
             'included': inc}, ok_fail=True)
        print('available in %d countries' % len(terr), flush=True)

    # The newest finished build of this version.
    for _ in range(40):
        bs = call('GET', '/builds?filter%%5Bapp%%5D=%s&filter%%5BpreReleaseVersion.version%%5D=%s&sort=-uploadedDate&limit=5' % (a['id'], VERSION))['data']
        ok = [b for b in bs if b['attributes']['processingState'] == 'VALID']
        if ok:
            call('PATCH', '/appStoreVersions/%s/relationships/build' % v['id'], {'data': {'type': 'builds', 'id': ok[0]['id']}})
            print('build attached:', ok[0]['attributes']['version'], flush=True)
            break
        print('waiting for the build to finish processing…', [b['attributes']['processingState'] for b in bs], flush=True)
        time.sleep(60)


def notes():
    a = app(); v = version(a)
    det = call('GET', '/appStoreVersions/%s/appStoreReviewDetail' % v['id'], ok_fail=True)
    attrs = {k: val for k, val in dict(contact(a), notes=REVIEW_NOTES, demoAccountRequired=False).items() if val is not None}
    if det and det.get('data'):
        call('PATCH', '/appStoreReviewDetails/' + det['data']['id'], {'data': {'type': 'appStoreReviewDetails',
             'id': det['data']['id'], 'attributes': attrs}})
    else:
        call('POST', '/appStoreReviewDetails', {'data': {'type': 'appStoreReviewDetails', 'attributes': attrs,
             'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': v['id']}}}}})
    print('notes saved (%d chars)' % len(REVIEW_NOTES), flush=True)


def submit():
    a = app()
    v = version(a)
    if not v:
        print('no version ready')
        raise SystemExit(1)
    subs = call('GET', '/reviewSubmissions?filter%%5Bapp%%5D=%s&filter%%5Bstate%%5D=UNRESOLVED_ISSUES,READY_FOR_REVIEW&limit=5' % a['id'])['data']
    for s_ in subs:
        print('submission:', s_['id'], s_['attributes'].get('state'), flush=True)
    sub = subs[0] if subs else call('POST', '/reviewSubmissions', {'data': {'type': 'reviewSubmissions', 'attributes': {'platform': 'IOS'},
                                    'relationships': {'app': {'data': {'type': 'apps', 'id': a['id']}}}}})['data']
    call('POST', '/reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {
        'reviewSubmission': {'data': {'type': 'reviewSubmissions', 'id': sub['id']}},
        'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': v['id']}}}}}, ok_fail=True)
    r = call('PATCH', '/reviewSubmissions/' + sub['id'], {'data': {'type': 'reviewSubmissions', 'id': sub['id'],
                                                                   'attributes': {'submitted': True}}})
    print('sent for review:', r['data']['attributes'].get('state'), flush=True)


if __name__ == '__main__':
    {'info': info, 'prepare': prepare, 'submit': submit, 'notes': notes}[sys.argv[1]]()
