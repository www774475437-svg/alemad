"""The contact details on the Google Play page: shows them, and with SITE set puts the site's address there."""
import json, os, sys
import google.auth
from google.auth.transport.requests import AuthorizedSession

PKG = 'com.alemad.alemad'
SITE = os.environ.get('SITE', '')
s = AuthorizedSession(google.auth.default(scopes=['https://www.googleapis.com/auth/androidpublisher'])[0])
B = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}/edits'


def ok(r, what):
    if r.status_code >= 300:
        print('FAILED', what, r.status_code, r.text[:800]); sys.exit(1)
    return r.json() if r.text else {}


e = ok(s.post(B), 'open')['id']
d = ok(s.get(f'{B}/{e}/details'), 'read')
print('site now:', d.get('contactWebsite'), '| language:', d.get('defaultLanguage'))
for l in ok(s.get(f'{B}/{e}/listings'), 'listings').get('listings', []):
    print('listing', l['language'], 'names the old address:', 'github' in json.dumps(l))
if SITE and d.get('contactWebsite') != SITE:
    ok(s.patch(f'{B}/{e}/details', json={'contactWebsite': SITE}), 'write')
    ok(s.post(f'{B}/{e}:commit'), 'commit')
    print('site put:', SITE)
