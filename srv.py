import http.server,time,os
T0=time.time(); D=86*1024/44100
class H(http.server.BaseHTTPRequestHandler):
    protocol_version='HTTP/1.1'
    def log_message(s,f,*a): print(round(time.time()-T0,1),s.path,s.headers.get('Range'),flush=True)
    def do_GET(s):
        if s.path=='/live.m3u8':
            n=min(17,3+int((time.time()-T0)/D)); a=max(0,n-8)
            b=('#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2\n#EXT-X-MEDIA-SEQUENCE:%d\n'%a+''.join('#EXTINF:%.4f,\n%d.aac\n'%(D,i) for i in range(a,n))).encode(); t='application/vnd.apple.mpegurl'
        elif s.path=='/c.m4a': b=open('c.m4a','rb').read(); t='audio/mp4'
        else: b=open('p'+s.path,'rb').read(); t='audio/aac'
        s.send_response(200); s.send_header('content-type',t); s.send_header('content-length',str(len(b))); s.end_headers(); s.wfile.write(b)
http.server.ThreadingHTTPServer(('127.0.0.1',8111),H).serve_forever()
