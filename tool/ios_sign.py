"""Signing for the iPhone build on GitHub, with the App Store Connect key.

  ios_sign.py make   creates a distribution certificate and a store profile for
                     this run only, and puts them where Xcode looks for them
  ios_sign.py clean  removes that certificate and profile from the Apple account

Nothing is kept: every run makes its own and removes it at the end. Apps already
sent to TestFlight are not affected by removing the certificate.
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request

import jwt
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

BUNDLE = 'com.alemad.alemad'
API = 'https://api.appstoreconnect.apple.com/v1'
STATE = os.path.join(os.environ.get('RUNNER_TEMP', '/tmp'), 'ios_sign.json')
clean = lambda s: ''.join(s.split())
KEYID, ISSUER = clean(os.environ['KEYID']), clean(os.environ['ISSUER'])


def token():
    now = int(time.time())
    return jwt.encode({'iss': ISSUER, 'iat': now, 'exp': now + 900, 'aud': 'appstoreconnect-v1'},
                      os.environ['KEY'].strip() + '\n', algorithm='ES256', headers={'kid': KEYID})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={'Authorization': 'Bearer ' + token(), 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode('utf-8', 'replace')
        try:
            errs = [x.get('detail') or x.get('title') for x in json.loads(text).get('errors', [])]
        except Exception:
            errs = [text[:300]]
        print('Apple answered %d to %s %s: %s' % (e.code, method, path.split('?')[0], '; '.join(map(str, errs))), flush=True)
        raise SystemExit(1)


def save(state):
    with open(STATE, 'w') as f:
        json.dump(state, f)


def make():
    state = {}
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    csr = x509.CertificateSigningRequestBuilder().subject_name(
        x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, 'alemad build')])).sign(key, hashes.SHA256())
    cert = call('POST', '/certificates', {'data': {'type': 'certificates', 'attributes': {
        'certificateType': 'DISTRIBUTION',
        'csrContent': csr.public_bytes(serialization.Encoding.PEM).decode()}}})['data']
    state['cert'] = cert['id']
    save(state)
    print('certificate made', flush=True)

    found = call('GET', '/bundleIds?filter%5Bidentifier%5D=' + BUNDLE + '&limit=50')['data']
    bundle = [b for b in found if b['attributes']['identifier'] == BUNDLE]
    if not bundle:
        print('the app identifier %s is not registered in the Apple account' % BUNDLE)
        raise SystemExit(1)

    # «الدخول بحساب Apple» needs this capability on the app identifier (once).
    try:
        caps = call('GET', '/bundleIds/%s/bundleIdCapabilities' % bundle[0]['id'])['data']
        have = {c['attributes']['capabilityType'] for c in caps}
        print('capabilities:', sorted(have), flush=True)
        if 'APPLE_ID_AUTH' not in have:
            call('POST', '/bundleIdCapabilities', {'data': {'type': 'bundleIdCapabilities', 'attributes': {
                'capabilityType': 'APPLE_ID_AUTH',
                'settings': [{'key': 'APPLE_ID_AUTH_APP_CONSENT', 'options': [{'key': 'PRIMARY_APP_CONSENT'}]}]},
                'relationships': {'bundleId': {'data': {'type': 'bundleIds', 'id': bundle[0]['id']}}}}})
            print('Sign in with Apple turned on', flush=True)
        # notifications from the server, and the proof that a request comes from this app
        for cap in ('PUSH_NOTIFICATIONS',):
            if cap not in have:
                call('POST', '/bundleIdCapabilities', {'data': {'type': 'bundleIdCapabilities', 'attributes': {'capabilityType': cap},
                     'relationships': {'bundleId': {'data': {'type': 'bundleIds', 'id': bundle[0]['id']}}}}})
                print(cap, 'turned on', flush=True)
    except (SystemExit, Exception) as e:
        print('capability check failed:', e, flush=True)

    name = 'alemad build %s' % os.environ.get('GITHUB_RUN_NUMBER', int(time.time()))
    prof = call('POST', '/profiles', {'data': {'type': 'profiles', 'attributes': {
        'name': name, 'profileType': 'IOS_APP_STORE'}, 'relationships': {
        'bundleId': {'data': {'type': 'bundleIds', 'id': bundle[0]['id']}},
        'certificates': {'data': [{'type': 'certificates', 'id': cert['id']}]}}}})['data']
    state.update(profile=prof['id'], name=name)
    save(state)
    print('profile made', flush=True)

    uuid = prof['attributes']['uuid']
    content = base64.b64decode(prof['attributes']['profileContent'])
    for d in ('~/Library/MobileDevice/Provisioning Profiles', '~/Library/Developer/Xcode/UserData/Provisioning Profiles'):
        d = os.path.expanduser(d)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, uuid + '.mobileprovision'), 'wb') as f:
            f.write(content)

    tmp = os.environ.get('RUNNER_TEMP', '/tmp')
    pw = base64.b16encode(os.urandom(12)).decode()
    enc = (serialization.PrivateFormat.PKCS12.encryption_builder().kdf_rounds(50000)
           .key_cert_algorithm(pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC).hmac_hash(hashes.SHA1()).build(pw.encode()))
    p12 = os.path.join(tmp, 'dist.p12')
    with open(p12, 'wb') as f:
        f.write(pkcs12.serialize_key_and_certificates(
            b'alemad', key, x509.load_der_x509_certificate(base64.b64decode(cert['attributes']['certificateContent'])), None, enc))
    kc = os.path.join(tmp, 'build.keychain-db')
    run = lambda *c: subprocess.run(c, check=True, stdout=subprocess.DEVNULL)
    run('security', 'create-keychain', '-p', pw, kc)
    run('security', 'set-keychain-settings', '-lut', '7200', kc)
    run('security', 'unlock-keychain', '-p', pw, kc)
    run('security', 'import', p12, '-k', kc, '-P', pw, '-T', '/usr/bin/codesign', '-T', '/usr/bin/security')
    run('security', 'set-key-partition-list', '-S', 'apple-tool:,apple:', '-s', '-k', pw, kc)
    run('security', 'list-keychains', '-d', 'user', '-s', kc, os.path.expanduser('~/Library/Keychains/login.keychain-db'))
    os.remove(p12)
    with open(os.path.join(tmp, 'profile_name.txt'), 'w') as f:
        f.write(name)
    # the app is signed while it is built, so its entitlements (notifications, Apple sign-in) stay in it
    pbx = 'ios/Runner.xcodeproj/project.pbxproj'
    with open(pbx) as f:
        t = f.read()
    extra = ('\n\t\t\t\tDEVELOPMENT_TEAM = %s;\n\t\t\t\tCODE_SIGN_STYLE = Manual;\n\t\t\t\t"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "Apple Distribution";'
             '\n\t\t\t\tPROVISIONING_PROFILE_SPECIFIER = "%s";') % (clean(os.environ['TEAM']), name)
    line = 'PRODUCT_BUNDLE_IDENTIFIER = %s;' % BUNDLE
    print('targets signed:', t.count(line))
    with open(pbx, 'w') as f:
        f.write(t.replace(line, line + extra))
    print('signing is ready', flush=True)


def clean_up():
    if not os.path.exists(STATE):
        return
    with open(STATE) as f:
        state = json.load(f)
    for kind, path in (('profile', '/profiles/'), ('cert', '/certificates/')):
        if state.get(kind):
            try:
                call('DELETE', path + state[kind])
                print(kind, 'removed', flush=True)
            except SystemExit:
                print(kind, 'could not be removed', flush=True)


if __name__ == '__main__':
    make() if sys.argv[1] == 'make' else clean_up()
