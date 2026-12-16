#!/usr/bin/env python3
"""اختبار تدفق Google OAuth في v2 (إخفاء الزر عند التعطيل، النجاح، الإلغاء، الفشل). مزوّد Google نفسه محاكى عبر اعتراض الطلبات؛ الاختبار يثبت سلوك الواجهة لا تسجيل Google الحقيقي."""
import os,sys,json,urllib.request
sys.path.insert(0,os.path.dirname(__file__))
import shim
from playwright.sync_api import sync_playwright
P=F=0
def ck(c,m):
    global P,F
    if c:P+=1
    else:F+=1;print('FAIL',m)
def post(base,path,body):
    r=urllib.request.Request(base+path,data=json.dumps(body).encode(),headers={'Content-Type':'application/json','apikey':'x'});return json.loads(urllib.request.urlopen(r).read())
def main():
    srv=shim.start();base='http://127.0.0.1:%d'%srv.server_port;url=base+'/v2/'
    tok=post(base,'/auth/v1/signup',{'email':'goog%d@example.test'%__import__('time').time_ns(),'password':'Pass123456'})['access_token']
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        def run(google,redirect):
            ctx=b.new_context(viewport={'width':390,'height':844},locale='ar');pg=ctx.new_page();seen=[]
            ctx.route('**/auth/v1/settings',lambda r:r.fulfill(status=200,content_type='application/json',body=json.dumps({'external':{'google':google,'email':True}})))
            def auth(r):
                seen.append(r.request.url);r.fulfill(status=302,headers={'Location':base+'/v2/'+redirect})
            ctx.route('**/auth/v1/authorize**',auth)
            pg.add_init_script("localStorage.setItem('exv2.intro','1')");pg.goto(url);return ctx,pg,seen
        # 1) معطّل: لا زر
        ctx,pg,seen=run(False,'');pg.wait_for_selector('#em');pg.wait_for_timeout(800);ck(pg.locator('#gg').count()==0,'no Google button when provider disabled');ctx.close()
        # 2) مفعّل: زر + طلب authorize بمزوّد google وredirect_to الصحيح
        ctx,pg,seen=run(True,'?error=access_denied&error_code=access_denied&error_description=User+cancelled');pg.wait_for_selector('#gg',timeout=6000);ck(True,'Google button shown when enabled')
        pg.click('#gg');pg.wait_for_selector('#er:not(:empty)',timeout=8000);ck(len(seen)==1 and 'provider=google' in seen[0] and 'redirect_to=' in seen[0],'authorize called with provider=google + redirect_to')
        ck('أُلغي' in pg.inner_text('#er'),'cancel message shown: '+pg.inner_text('#er'));ck(pg.evaluate("sessionStorage.getItem('exv2.oauth')")is None,'oauth marker cleared');ctx.close()
        # 3) فشل عام
        ctx,pg,seen=run(True,'#error=server_error&error_code=unexpected_failure&error_description=Unable+to+exchange+external+code');pg.wait_for_selector('#gg');pg.click('#gg');pg.wait_for_selector('#er:not(:empty)',timeout=8000);ck('تعذّر الدخول عبر Google' in pg.inner_text('#er'),'failure message: '+pg.inner_text('#er'));ctx.close()
        # 4) نجاح: العودة بالرمز ⇒ جلسة محفوظة وتخطّي شاشة الدخول
        ctx,pg,seen=run(True,'#access_token=%s&refresh_token=rt&expires_in=3600&token_type=bearer'%tok);pg.wait_for_selector('#gg');pg.click('#gg');pg.wait_for_timeout(2500)
        ck(pg.evaluate("!!localStorage.getItem('exv2.session')"),'session stored after Google return');ck(pg.locator('#em').count()==0,'login screen skipped after Google return');ck('access_token' not in pg.url,'token removed from URL');ctx.close()
        b.close()
    print('v2-auth-google: pass=%d fail=%d'%(P,F));sys.exit(1 if F else 0)
main()
