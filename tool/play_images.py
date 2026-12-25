"""Puts the store pictures (play/01.jpg …) on the Google Play page, in every language it has."""
import glob, sys
import google.auth
from google.auth.transport.requests import AuthorizedSession

PKG = 'com.alemad.alemad'
s = AuthorizedSession(google.auth.default(scopes=['https://www.googleapis.com/auth/androidpublisher'])[0])
B = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}/edits'


def ok(r, what):
    if r.status_code >= 300:
        print('FAILED', what, r.status_code, r.text[:800]); sys.exit(1)
    return r.json() if r.text else {}


e = ok(s.post(B), 'open')['id']
langs = [x['language'] for x in ok(s.get(f'{B}/{e}/listings'), 'listings').get('listings', [])]
print('languages', langs)
for l in langs:
    for t in ('phoneScreenshots', 'sevenInchScreenshots', 'tenInchScreenshots'):
        n = len(ok(s.get(f'{B}/{e}/listings/{l}/{t}'), t).get('images', []))
        print(l, t, n)
        if t != 'phoneScreenshots' and not n:
            continue
        ok(s.delete(f'{B}/{e}/listings/{l}/{t}'), 'clear')
        for f in sorted(glob.glob(sys.argv[1] + '/*.jpg'))[:8]:
            ok(s.post(f'https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PKG}/edits/{e}/listings/{l}/{t}?uploadType=media',
                      data=open(f, 'rb').read(), headers={'Content-Type': 'image/jpeg'}), 'upload ' + f)
print('done:', 'commit', ok(s.post(f'{B}/{e}:commit'), 'commit').get('id'))
