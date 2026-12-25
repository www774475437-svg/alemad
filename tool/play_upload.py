"""Send an .aab to a Google Play track (closed testing by default) with release notes.
Signs in with the GitHub workflow's Google credentials (keyless, via the play-upload service account)."""
import os, sys
import google.auth
from google.auth.transport.requests import AuthorizedSession

PKG = os.environ.get('PKG', 'com.alemad.alemad')
AAB = sys.argv[1]
TRACK = os.environ.get('TRACK', 'alpha')
NOTES = open('tool/play_notes.txt', encoding='utf-8').read().strip()
STATUS = os.environ.get('STATUS', 'completed')

cred, _ = google.auth.default(scopes=['https://www.googleapis.com/auth/androidpublisher'])
s = AuthorizedSession(cred)
B = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}'


def ok(r, what):
    if r.status_code >= 300:
        print('FAILED', what, r.status_code, r.text[:2000])
        sys.exit(1)
    print('done:', what)
    return r.json() if r.text else {}


edit = ok(s.post(f'{B}/edits'), 'open edit')['id']
print('tracks now:', [(t['track'], [(x.get('name'), x.get('versionCodes'), x.get('status')) for x in t.get('releases', [])]) for t in ok(s.get(f'{B}/edits/{edit}/tracks'), 'read tracks').get('tracks', [])])
# resumable upload of the bundle (skipped when VC names a bundle Google already has)
vc = os.environ.get('VC')
size = os.path.getsize(AAB) if not vc else 0
start = None if vc else s.post(f'https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PKG}/edits/{edit}/bundles?uploadType=resumable',
               headers={'X-Upload-Content-Type': 'application/octet-stream', 'X-Upload-Content-Length': str(size)})
if start is not None and start.status_code >= 300:
    print('FAILED start upload', start.status_code, start.text[:2000])
    sys.exit(1)
if not vc:
    loc = start.headers['Location']
    with open(AAB, 'rb') as f:
        r = s.put(loc, data=f, headers={'Content-Type': 'application/octet-stream', 'Content-Length': str(size)}, timeout=3600)
    if r.status_code == 403 and 'already been used' in r.text:
        import re
        vc = re.search(r'Version code (\d+)', r.text).group(1)
        print('Google already has this bundle; using version code', vc)
    else:
        vc = ok(r, 'upload bundle')['versionCode']
print('versionCode', vc)
name = os.environ.get('NAME', '')
rel = {'versionCodes': [str(vc)], 'status': STATUS, 'releaseNotes': [{'language': 'ar', 'text': NOTES}]}
if name:
    rel['name'] = name
if TRACK == 'production':
    print('countries:', s.get(f'{B}/edits/{edit}/countryAvailability/production').text[:400])
if STATUS.endswith('+all'):  # the release names its countries itself: all of them
    STATUS = rel['status'] = STATUS[:-4]
    rel['countryTargeting'] = {'countries': [], 'includeRestOfWorld': True}
ok(s.put(f'{B}/edits/{edit}/tracks/{TRACK}', json={'track': TRACK, 'releases': [rel]}), f'put on {TRACK} as {STATUS}')
ok(s.post(f'{B}/edits/{edit}:commit'), 'commit (sent to Google)')
