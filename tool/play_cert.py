"""Reads (changes nothing) the certificate with which Google Play signs the app for the phones."""
import hashlib, io, struct, sys, zipfile
import google.auth
from google.auth.transport.requests import AuthorizedSession
s = AuthorizedSession(google.auth.default(scopes=['https://www.googleapis.com/auth/androidpublisher'])[0])
B = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.alemad.alemad'
e = s.post(B + '/edits').json()['id']
codes = [int(c) for t in s.get(f'{B}/edits/{e}/tracks').json()['tracks'] if t['track'] == 'production' for r in t['releases'] for c in r.get('versionCodes', [])]
s.delete(f'{B}/edits/{e}')
print('codes', codes)
for v in codes:
    for g in s.get(f'{B}/generatedApks/{v}').json().get('generatedApks', []):
        print('sha256', g['certificateSha256Hash'], list(g))
        x = (g.get('generatedSplitApks') or g.get('generatedStandaloneApks') or [g.get('generatedUniversalApk')])[0]
        d = s.get(f"{B}/generatedApks/{v}/downloads/{x['downloadId']}:download?alt=media").content
        i = d.rfind(b'PK\x05\x06'); cd = struct.unpack('<I', d[i + 16:i + 20])[0]
        size = struct.unpack('<Q', d[cd - 24:cd - 16])[0]; p = cd - size
        while p < cd - 24:
            n, k = struct.unpack('<QI', d[p:p + 12])
            if k in (0x7109871a, 0xf05368c0):
                b = d[p + 12:p + 8 + n]; q = 0
                u = lambda b, o: struct.unpack('<I', b[o:o + 4])[0]
                signer = b[8:]; data = signer[4:4 + u(signer, 0)]; dg = u(data, 0); certs = data[4 + dg:]
                c = certs[8:8 + u(certs, 4)]
                h = hashlib.sha1(c).hexdigest().upper()
                print('SHA1', ':'.join(h[i:i + 2] for i in range(0, 40, 2)), 'SHA256', hashlib.sha256(c).hexdigest())
            p += 8 + n
