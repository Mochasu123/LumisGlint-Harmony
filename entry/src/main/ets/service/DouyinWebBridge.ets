import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AccountStatus,
  AuthorPostsPage,
  AuthorProfile,
  AwemeFetchOutcome,
  AwemeWork,
  CommentImageItem,
  CommentItem,
  CommentRepliesResult,
  CommentsLoadResult,
} from '../model/DouyinModels';
import {
  asRecord,
  getBool,
  getNestedArray,
  getNestedRecord,
  getNumber,
  getString,
  parseJsonObject,
} from '../utils/JsonHelper';
import { extractAwemeWork, extractCommentItem, extractCommentsAndImages } from '../utils/MediaExtractor';

const DOUYIN_HOME = 'https://www.douyin.com/';
// douyin.com/ JS-redirects to /jingxuan ~4s after load (a second full navigation that resets the
// signing SDK). Booting straight into /jingxuan removes that extra round trip.
const DOUYIN_BOOT_URL = 'https://www.douyin.com/jingxuan';
const DESKTOP_CHROME_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Safari/537.36';
const ESSENTIAL_COOKIE_KEYS: string[] = ['sessionid', 'sid_tt', 'uid_tt', 'odin_tt'];
const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'DouyinBridge';
const FETCH_CHUNK_SIZE = 16000;

interface PendingBridgeCall {
  resolve: (resp: BridgeFetchResult) => void;
  timerId: number;
}

class BridgeFetchResult {
  httpStatus: number = 0;
  text: string = '';
  errorMsg: string = '';
}

export class JsonFetchOutcome {
  httpStatus: number = 0;
  data: Record<string, Object> = {};
  textLen: number = 0;
  errorMsg: string = '';
}

export class NativeJsProxyTarget {
  onFetchStage(reqId: string, stage: string): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'stage req=%{public}s %{public}s', reqId, stage);
  }

  onFetchReady(reqId: string, status: number, totalLen: number, errorMsg: string): void {
    DouyinWebBridge.getInstance().handleJsFetchReady(reqId, status, totalLen, errorMsg);
  }

  onCaptchaState(reqId: string, active: boolean): void {
    DouyinWebBridge.getInstance().handleJsCaptchaState(reqId, active);
  }

  onFetchChunk(reqId: string, chunk: string): void {
    DouyinWebBridge.getInstance().handleJsFetchChunk(reqId, chunk);
  }
}

export class DouyinWebBridge {
  private static instance: DouyinWebBridge | null = null;
  readonly webController: webview.WebviewController = new webview.WebviewController();
  readonly jsProxyTarget: NativeJsProxyTarget = new NativeJsProxyTarget();

  private pageReady: boolean = false;
  private readyWaiters: Array<() => void> = [];
  private pendingCalls: Map<string, PendingBridgeCall> = new Map();
  private pushedChunks: Map<string, string[]> = new Map();
  private reqSeq: number = 0;
  private loadGeneration: number = 0;
  private requestedHomeGen: number = -1;
  private sdkPollSeq: number = 0;
  private sdkPollActive: boolean = false;
  private lastLoadedUrl: string = '';
  private savedCookieMap: Map<string, string> = new Map();
  private captchaListener: ((visible: boolean) => void) | null = null;
  private activeCaptchaReqId: string = '';
  // Anti-ban comment pacing & circuit-breaker state
  private commentSerialChain: Promise<void> = Promise.resolve();
  private lastCommentReqAt: number = 0;
  private commentReqTimestamps: number[] = [];
  private commentCooldownUntil: number = 0;

  static getInstance(): DouyinWebBridge {
    if (!DouyinWebBridge.instance) {
      DouyinWebBridge.instance = new DouyinWebBridge();
    }
    return DouyinWebBridge.instance;
  }

  setCaptchaListener(listener: (visible: boolean) => void): void {
    this.captchaListener = listener;
  }

  private notifyCaptchaVisible(visible: boolean): void {
    if (this.captchaListener) {
      this.captchaListener(visible);
    }
  }

  cancelActiveCaptcha(): void {
    const reqId = this.activeCaptchaReqId;
    this.activeCaptchaReqId = '';
    this.notifyCaptchaVisible(false);
    if (!reqId) {
      return;
    }
    const reqIdLiteral = JSON.stringify(reqId);
    try {
      void this.webController.runJavaScript(
        `(function(){try{if(window.__dyAbortMap&&window.__dyAbortMap[${reqIdLiteral}]){window.__dyAbortMap[${reqIdLiteral}].abort('CAPTCHA_CANCELLED');delete window.__dyAbortMap[${reqIdLiteral}];}}catch(e){}})()`
      );
    } catch {
      // ignore
    }
    const pending = this.pendingCalls.get(reqId);
    if (pending) {
      clearTimeout(pending.timerId);
      this.pendingCalls.delete(reqId);
      const res = new BridgeFetchResult();
      res.httpStatus = 0;
      res.errorMsg = 'CAPTCHA_CANCELLED';
      pending.resolve(res);
    }
  }

  handleJsCaptchaState(reqId: string, active: boolean): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'captchaState req=%{public}s active=%{public}s', reqId, String(active));
    if (active && this.pendingCalls.has(reqId)) {
      const pending = this.pendingCalls.get(reqId);
      if (pending) {
        clearTimeout(pending.timerId);
        const extTimer = setTimeout(() => {
          if (this.pendingCalls.has(reqId)) {
            this.pendingCalls.delete(reqId);
            if (this.activeCaptchaReqId === reqId) {
              this.activeCaptchaReqId = '';
              this.notifyCaptchaVisible(false);
            }
            const timeoutRes = new BridgeFetchResult();
            timeoutRes.httpStatus = 0;
            timeoutRes.errorMsg = '安全验证等待超时';
            pending.resolve(timeoutRes);
          }
        }, 95000);
        this.pendingCalls.set(reqId, { resolve: pending.resolve, timerId: extTimer });
      }
      this.activeCaptchaReqId = reqId;
      this.notifyCaptchaVisible(true);
    } else if (!active && this.activeCaptchaReqId === reqId) {
      this.activeCaptchaReqId = '';
      this.notifyCaptchaVisible(false);
    }
  }

  logWebConsole(level: number, msg: string): void {
    if (level >= 3) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'webConsole lv=%{public}d %{public}s', level, msg.slice(0, 220));
    }
  }

  private async sleepMs(ms: number): Promise<void> {
    await new Promise<void>((resolve: () => void) => {
      setTimeout(() => {
        resolve();
      }, ms);
    });
  }

  onControllerAttached(savedCookies: string): void {
    this.loadGeneration += 1;
    this.sdkPollSeq += 1;
    this.sdkPollActive = false;
    this.pageReady = false;
    const gen = this.loadGeneration;
    try {
      this.webController.setCustomUserAgent(DESKTOP_CHROME_UA);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'setCustomUserAgent desktop Chrome applied');
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'setCustomUserAgent failed: %{public}s', String(err));
    }
    if (savedCookies && savedCookies.trim().length > 0) {
      this.writeCookiesIntoContainer(savedCookies, false);
    }
    // Let Web({ src: 'about:blank' }) finish initial commit before loading douyin.com
    setTimeout(() => {
      if (this.loadGeneration === gen && this.requestedHomeGen !== gen) {
        this.requestedHomeGen = gen;
        try {
          this.webController.loadUrl(DOUYIN_BOOT_URL);
        } catch (err) {
          hilog.warn(LOG_DOMAIN, LOG_TAG, 'initial loadUrl failed: %{public}s', String(err));
        }
      }
    }, 120);
  }

  private async waitForWebSdkReady(gen: number, pollSeq: number, maxWaitMs: number = 8000): Promise<void> {
    const started = Date.now();
    this.sdkPollActive = true;
    try {
      await this.pollWebSdk(gen, pollSeq, maxWaitMs, started);
    } finally {
      if (pollSeq === this.sdkPollSeq) {
        this.sdkPollActive = false;
      }
    }
  }

  private async pollWebSdk(gen: number, pollSeq: number, maxWaitMs: number, started: number): Promise<void> {
    while (Date.now() - started < maxWaitMs) {
      if (gen !== this.loadGeneration || pollSeq !== this.sdkPollSeq) {
        return;
      }
      try {
        // Wait until the signing SDK (bdms/acrawler) AND device cookies are present AND
        // window.fetch has been wrapped by the signing SDK (prevents unsigned cold-start 403s).
        // After 2.8s fall back to s && u so we never stall if Douyin changes fetch wrapping.
        const elapsed = Date.now() - started;
        const requireHook = elapsed < 2800 ? 'true' : 'false';
        const res = await this.webController.runJavaScript(
          '(function(){var s=Boolean(window.bdms||window.byted_acrawler);' +
            'var c=document.cookie||"";var u=c.indexOf("UIFID")>=0||c.indexOf("s_v_web_id")>=0;' +
            'var h=false;try{h=typeof window.fetch==="function"&&String(window.fetch).indexOf("[native code]")<0;}catch(e){}' +
            `return document.readyState!=="loading"&&s&&u&&(h||!${requireHook});})()`
        );
        if (res === 'true') {
          if (Date.now() - started < 450) {
            await this.sleepMs(250);
            if (gen !== this.loadGeneration || pollSeq !== this.sdkPollSeq) {
              return;
            }
          }
          hilog.info(LOG_DOMAIN, LOG_TAG, 'web SDK ready in %{public}dms', Date.now() - started);
          break;
        }
      } catch {
        // controller might still be settling
      }
      await this.sleepMs(150);
    }
    if (gen !== this.loadGeneration || pollSeq !== this.sdkPollSeq) {
      return;
    }
    this.pageReady = true;
    this.installMediaGuard();
    const waiters = this.readyWaiters.slice();
    this.readyWaiters = [];
    for (let i = 0; i < waiters.length; i++) {
      waiters[i]();
    }
  }

  /**
   * The hidden desktop page is douyin's video feed: left alone it autoplays videos in the
   * background forever (network + decoder + GPU), which competes with our own UI. Mute and
   * pause every media element periodically; the signing SDK does not need them.
   */
  private installMediaGuard(): void {
    try {
      void this.webController.runJavaScript(
        '(function(){try{if(window.__dyMediaGuard){return;}window.__dyMediaGuard=1;' +
          'var k=function(){var v=document.querySelectorAll("video,audio");for(var i=0;i<v.length;i++){' +
          'try{v[i].muted=true;v[i].autoplay=false;v[i].preload="none";if(!v[i].paused){v[i].pause();}}catch(e){}}};' +
          'k();setInterval(k,1200);}catch(e){}})()'
      );
    } catch {
      // ignore
    }
    try {
      this.webController.pauseAllMedia();
    } catch {
      // ignore (API not available / no media)
    }
  }

  /**
   * Start probing for the signing SDK as soon as a douyin.com navigation begins: the SDK and
   * device cookies are usually in place long before onPageEnd (which waits for the whole feed,
   * ~3s on device), so parsing can start earlier.
   */
  onPageStarted(url: string): void {
    if (!url || url.indexOf('douyin.com') < 0) {
      return;
    }
    this.lastLoadedUrl = url;
    this.sdkPollSeq += 1;
    this.pageReady = false;
    this.failPendingForNavigation();
    void this.waitForWebSdkReady(this.loadGeneration, this.sdkPollSeq, 15000);
  }

  onPageFinished(url: string): void {
    this.lastLoadedUrl = url;
    hilog.info(LOG_DOMAIN, LOG_TAG, 'onPageFinished url=%{public}s', url);
    if (url === 'about:blank' && this.requestedHomeGen !== this.loadGeneration) {
      this.requestedHomeGen = this.loadGeneration;
      try {
        this.webController.setCustomUserAgent(DESKTOP_CHROME_UA);
        this.webController.loadUrl(DOUYIN_BOOT_URL);
      } catch (err) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'deferred loadUrl failed: %{public}s', String(err));
      }
      return;
    }
    if (url.indexOf('douyin.com') >= 0) {
      if (this.pageReady || this.sdkPollActive) {
        // Already polling/ready since onPageBegin for this navigation.
        return;
      }
      this.sdkPollSeq += 1;
      this.pageReady = false;
      this.failPendingForNavigation();
      const gen = this.loadGeneration;
      const pollSeq = this.sdkPollSeq;
      void this.waitForWebSdkReady(gen, pollSeq);
    } else if (url && url !== 'about:blank') {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'unexpected non-douyin URL in bridge, restoring: %{public}s', url.slice(0, 120));
      this.refreshBridge();
    }
  }

  refreshBridge(): void {
    this.loadGeneration += 1;
    this.requestedHomeGen = this.loadGeneration;
    this.sdkPollSeq += 1;
    this.sdkPollActive = false;
    this.pageReady = false;
    this.failPendingForNavigation();
    try {
      this.webController.setCustomUserAgent(DESKTOP_CHROME_UA);
      this.webController.loadUrl(DOUYIN_BOOT_URL);
    } catch {
      // web controller may not yet be attached
    }
  }

  /** Reset readiness when a host Web component (e.g. ShareReceiver) is torn down. */
  markDetached(): void {
    this.loadGeneration += 1;
    this.requestedHomeGen = -1;
    this.sdkPollSeq += 1;
    this.sdkPollActive = false;
    this.pageReady = false;
    this.lastLoadedUrl = '';
    this.failPendingForNavigation();
  }

  /**
   * A main-frame navigation destroys the JS context, so in-flight page fetches will never
   * call back. Fail them fast (fetchJsonDetailed retries once after the SDK is ready again)
   * instead of letting each one sit until its 14s timeout.
   */
  private failPendingForNavigation(): void {
    if (this.pendingCalls.size === 0) {
      return;
    }
    const ids: string[] = [];
    this.pendingCalls.forEach((_v: PendingBridgeCall, k: string) => {
      if (k !== this.activeCaptchaReqId) {
        ids.push(k);
      }
    });
    for (let i = 0; i < ids.length; i++) {
      const pending = this.pendingCalls.get(ids[i]);
      if (!pending) {
        continue;
      }
      clearTimeout(pending.timerId);
      this.pendingCalls.delete(ids[i]);
      this.pushedChunks.delete(ids[i]);
      const res = new BridgeFetchResult();
      res.errorMsg = 'PAGE_NAVIGATED';
      pending.resolve(res);
    }
  }

  handleJsFetchChunk(reqId: string, chunk: string): void {
    if (!this.pendingCalls.has(reqId)) {
      return;
    }
    const list = this.pushedChunks.get(reqId);
    if (list) {
      list.push(chunk);
    } else {
      this.pushedChunks.set(reqId, [chunk]);
    }
  }

  handleJsFetchReady(reqId: string, status: number, totalLen: number, errorMsg: string): void {
    if (this.activeCaptchaReqId === reqId) {
      this.activeCaptchaReqId = '';
      this.notifyCaptchaVisible(false);
    }
    if (status === 200) {
      try {
        webview.WebCookieManager.saveCookieSync();
      } catch {
        try {
          webview.WebCookieManager.saveCookieAsync();
        } catch {
          // ignore
        }
      }
    }
    const pending = this.pendingCalls.get(reqId);
    if (!pending) {
      return;
    }
    clearTimeout(pending.timerId);
    this.pendingCalls.delete(reqId);
    void this.resolveChunkedFetch(reqId, status, totalLen, errorMsg, pending.resolve);
  }

  private decodeJsStringResult(raw: string): string {
    if (!raw || raw === 'null' || raw === 'undefined') {
      return '';
    }
    try {
      const parsed = JSON.parse(raw) as Object;
      if (typeof parsed === 'string') {
        return parsed as string;
      }
    } catch {
      // fall through
    }
    return raw;
  }

  private async resolveChunkedFetch(
    reqId: string,
    status: number,
    totalLen: number,
    errorMsg: string,
    resolve: (resp: BridgeFetchResult) => void
  ): Promise<void> {
    const result = new BridgeFetchResult();
    result.httpStatus = status;
    result.errorMsg = errorMsg;

    if (errorMsg.length > 0 || totalLen <= 0) {
      this.pushedChunks.delete(reqId);
      resolve(result);
      return;
    }

    const reqIdLiteral = JSON.stringify(reqId);
    // Fast path: the page already pushed the body through __dyNativeBridge.onFetchChunk
    // (one bridge call per 64KB instead of one runJavaScript round trip per 16KB).
    const pushed = this.pushedChunks.get(reqId);
    this.pushedChunks.delete(reqId);
    if (pushed && pushed.length > 0) {
      const joined = pushed.join('');
      if (joined.length === totalLen) {
        result.text = joined;
        try {
          void this.webController.runJavaScript(
            `(function(){if(window.__dyFetchStore){delete window.__dyFetchStore[${reqIdLiteral}];}})()`
          );
        } catch {
          // ignore cleanup errors
        }
        resolve(result);
        return;
      }
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'pushed body len mismatch %{public}d/%{public}d, pulling', joined.length, totalLen);
    }

    const chunks: string[] = [];
    try {
      let offset = 0;
      while (offset < totalLen) {
        const end = Math.min(offset + FETCH_CHUNK_SIZE, totalLen);
        const readScript =
          `(function(){var st=window.__dyFetchStore;var s=st?st[${reqIdLiteral}]:"";` +
          `return s?s.slice(${offset},${end}):"";})()`;
        const rawChunk = await this.webController.runJavaScript(readScript);
        chunks.push(this.decodeJsStringResult(rawChunk));
        offset = end;
      }
      result.text = chunks.join('');
    } catch (err) {
      result.errorMsg = `读取响应分片失败: ${String(err)}`;
    } finally {
      try {
        void this.webController.runJavaScript(
          `(function(){if(window.__dyFetchStore){delete window.__dyFetchStore[${reqIdLiteral}];}})()`
        );
      } catch {
        // ignore cleanup errors
      }
    }
    resolve(result);
  }

  private logTimeoutDiagnostic(reqId: string): void {
    const diagScript =
      `(function(){try{var ifs=[];var nodes=document.querySelectorAll('iframe');` +
      `for(var i=0;i<nodes.length;i++){if(nodes[i].src){ifs.push(nodes[i].src.slice(0,90));}}` +
      `var ck=[];var parts=(document.cookie||'').split(';');` +
      `for(var j=0;j<parts.length;j++){var p=parts[j].trim();var eq=p.indexOf('=');if(eq>0){ck.push(p.slice(0,eq));}}` +
      `return JSON.stringify({href:location.href,iframes:ifs,cookies:ck});}catch(e){return String(e);}})()`;
    try {
      this.webController.runJavaScript(diagScript).then((raw: string) => {
        hilog.warn(
          LOG_DOMAIN,
          LOG_TAG,
          'timeout diag req=%{public}s info=%{public}s',
          reqId,
          this.decodeJsStringResult(raw)
        );
      }).catch(() => {
        // ignore diagnostic error
      });
    } catch {
      // ignore
    }
  }

  private async ensurePageReady(timeoutMs: number = 15000): Promise<void> {
    if (this.pageReady) {
      return;
    }
    await new Promise<void>((resolve: () => void) => {
      let settled = false;
      const done = () => {
        if (!settled) {
          settled = true;
          resolve();
        }
      };
      this.readyWaiters.push(done);
      setTimeout(done, timeoutMs);
    });
  }

  private buildRelativeUrl(path: string, params: Record<string, string>): string {
    const cleanPath = path.startsWith('/') ? path : `/${path}`;
    const keys = Object.keys(params);
    const parts: string[] = [];
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      const v = params[k];
      if (k === 'a_bogus' || k === 'X-Bogus') {
        continue;
      }
      if ((k === 'uifid' || k === 'msToken') && v.length === 0) {
        continue;
      }
      parts.push(`${encodeURIComponent(k)}=${encodeURIComponent(v)}`);
    }
    return parts.length > 0 ? `${cleanPath}?${parts.join('&')}` : cleanPath;
  }

  private defaultParams(): Record<string, string> {
    return {
      'device_platform': 'webapp',
      'aid': '6383',
      'channel': 'channel_pc_web',
      'update_version_code': '170400',
      'pc_client_type': '1',
      'pc_libra_divert': 'Windows',
      'version_code': '290100',
      'version_name': '29.1.0',
      'cookie_enabled': 'true',
      'screen_width': '1536',
      'screen_height': '864',
      'browser_language': 'zh-CN',
      'browser_platform': 'Win32',
      'browser_name': 'Chrome',
      'browser_version': '139.0.0.0',
      'browser_online': 'true',
      'engine_name': 'Blink',
      'engine_version': '139.0.0.0',
      'os_name': 'Windows',
      'os_version': '10',
      'cpu_core_num': '16',
      'device_memory': '8',
      'platform': 'PC',
      'downlink': '10',
      'effective_type': '4g',
      'round_trip_time': '200',
      'support_h265': '1',
      'support_dash': '1',
    };
  }

  private async executeBridgeFetch(
    relUrl: string,
    timeoutMs: number = 14000,
    allowCaptcha: boolean = true
  ): Promise<BridgeFetchResult> {
    await this.ensurePageReady();
    this.reqSeq += 1;
    const reqId = `dy_${Date.now()}_${this.reqSeq}`;
    const abortMs = Math.max(timeoutMs - 2000, 6000);
    const payloadJson = JSON.stringify({
      id: reqId,
      url: relUrl,
      abortMs: abortMs,
      allowCaptcha: allowCaptcha,
    });

    return await new Promise<BridgeFetchResult>((resolve: (r: BridgeFetchResult) => void) => {
      const timerId = setTimeout(() => {
        if (this.pendingCalls.has(reqId)) {
          this.pendingCalls.delete(reqId);
          this.pushedChunks.delete(reqId);
          if (this.activeCaptchaReqId === reqId) {
            this.activeCaptchaReqId = '';
            this.notifyCaptchaVisible(false);
          }
          this.logTimeoutDiagnostic(reqId);
          const timeoutRes = new BridgeFetchResult();
          timeoutRes.httpStatus = 0;
          timeoutRes.errorMsg = '页面脚本请求超时';
          resolve(timeoutRes);
        }
      }, timeoutMs);

      this.pendingCalls.set(reqId, { resolve, timerId });

      const script =
        `(function(){var req=${payloadJson};` +
        `var br=window.__dyNativeBridge;` +
        `var settled=false;` +
        `var pollTimer=0;` +
        `var abTimer=0;` +
        `function stage(s){try{if(br&&br.onFetchStage){br.onFetchStage(req.id,s);}}catch(e){}}` +
        `function ifrList(){try{var a=[];var n=document.querySelectorAll('iframe');for(var i=0;i<n.length;i++){if(n[i].src){a.push(n[i].src.slice(0,80));}}return a.join('|');}catch(e){return '';}}` +
        `function cleanup(){if(pollTimer){clearInterval(pollTimer);pollTimer=0;}if(abTimer){clearTimeout(abTimer);abTimer=0;}if(window.__dyAbortMap){delete window.__dyAbortMap[req.id];}}` +
        `function done(st,len,err){if(settled){return;}settled=true;cleanup();try{if(br&&br.onFetchReady){br.onFetchReady(req.id,st,len,err);}}catch(e){}}` +
        `try{` +
        `if(location.href.indexOf('douyin.com')<0){done(0,0,'抖音页面容器尚未就绪，请稍后重试');return;}` +
        `var ctrl=new AbortController();` +
        `if(!window.__dyAbortMap){window.__dyAbortMap={};}` +
        `window.__dyAbortMap[req.id]=ctrl;` +
        `var captchaShown=false;` +
        `var goneAt=0;` +
        `pollTimer=setInterval(function(){` +
        `if(settled){cleanup();return;}` +
        `var cap=document.querySelector('iframe[src*="verifycenter/captcha"], iframe[src*="captcha/v2"]');` +
        `if(cap&&!captchaShown){` +
        `captchaShown=true;` +
        `if(!req.allowCaptcha){stage('captcha_silent_abort');ctrl.abort('CAPTCHA_REQUIRED');done(0,0,'CAPTCHA_REQUIRED');return;}` +
        `if(abTimer){clearTimeout(abTimer);}` +
        `abTimer=setTimeout(function(){stage('abort_captcha_timeout');ctrl.abort('TIMEOUT');},90000);` +
        `try{window.scrollTo(0,0);}catch(e){}` +
        `stage('captcha_shown');` +
        `try{if(br&&br.onCaptchaState){br.onCaptchaState(req.id,true);}}catch(e){}` +
        `}else if(captchaShown&&!cap){` +
        `if(!goneAt){goneAt=Date.now();}` +
        `else if(Date.now()-goneAt>=2500){` +
        `stage('captcha_solved_retry');` +
        `ctrl.abort('CAPTCHA_SOLVED_RETRY');` +
        `done(0,0,'CAPTCHA_SOLVED_RETRY');` +
        `}}` +
        `},400);` +
        `abTimer=setTimeout(function(){stage('abort_js');ctrl.abort('TIMEOUT');},req.abortMs);` +
        `stage('start');` +
        `fetch(req.url,{method:'GET',credentials:'include',headers:{'Accept':'application/json, text/plain, */*'},signal:ctrl.signal})` +
        `.then(function(resp){stage('resp:'+resp.status);return resp.text().then(function(txt){stage('text:'+txt.length);if(!window.__dyFetchStore){window.__dyFetchStore={};}window.__dyFetchStore[req.id]=txt;` +
        `try{if(br&&br.onFetchChunk){for(var o=0;o<txt.length;o+=65536){br.onFetchChunk(req.id,txt.slice(o,o+65536));}}}catch(e){}` +
        `done(resp.status,txt.length,'');});})` +
        `.catch(function(err){var m=String(err&&err.message?err.message:err);stage('err:'+m+' iframes='+ifrList());done(0,0,m);});` +
        `}catch(e){var em=String(e&&e.message?e.message:e);stage('catch:'+em+' iframes='+ifrList());done(0,0,em);}` +
        `})();`;

      try {
        this.webController.runJavaScript(script);
      } catch (err) {
        if (this.pendingCalls.has(reqId)) {
          clearTimeout(timerId);
          this.pendingCalls.delete(reqId);
          const errRes = new BridgeFetchResult();
          errRes.errorMsg = `ArkWeb 脚本执行异常: ${String(err)}`;
          resolve(errRes);
        }
      }
    });
  }

  async fetchJsonDetailed(
    path: string,
    extraParams: Record<string, string>,
    allowCaptcha: boolean = true
  ): Promise<JsonFetchOutcome> {
    const params = this.defaultParams();
    const keys = Object.keys(extraParams);
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      params[k] = extraParams[k];
    }
    const relUrl = this.buildRelativeUrl(path, params);
    if (this.lastLoadedUrl.length > 0 && this.lastLoadedUrl !== 'about:blank' && this.lastLoadedUrl.indexOf('douyin.com') < 0) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'bridge drifted to %{public}s, recovering before %{public}s', this.lastLoadedUrl.slice(0, 80), path);
      this.refreshBridge();
      await this.ensurePageReady(12000);
    }
    const maxAttempts = 3;
    let res: BridgeFetchResult = new BridgeFetchResult();
    for (let attempt = 1; attempt <= maxAttempts; attempt++) {
      res = await this.executeBridgeFetch(relUrl, 14000, allowCaptcha);
      if (res.errorMsg === 'CAPTCHA_CANCELLED' || res.errorMsg === 'CAPTCHA_REQUIRED') {
        break;
      }
      if (res.httpStatus === 200 && res.text.length > 0 && !res.errorMsg) {
        break;
      }
      if (attempt >= maxAttempts) {
        break;
      }
      if (res.errorMsg === 'CAPTCHA_SOLVED_RETRY' && allowCaptcha) {
        await this.sleepMs(500);
        continue;
      }
      if (res.errorMsg === 'PAGE_NAVIGATED') {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'retry %{public}d after PAGE_NAVIGATED on %{public}s', attempt, path);
        await this.ensurePageReady(12000);
        continue;
      }
      if (res.errorMsg.indexOf('抖音页面容器尚未就绪') >= 0) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'bridge not ready on %{public}s, refreshing and retrying', path);
        this.refreshBridge();
        await this.ensurePageReady(12000);
        continue;
      }
      const errLow = (res.errorMsg || '').toLowerCase();
      const isTransient =
        errLow.indexOf('failed to fetch') >= 0 ||
        errLow.indexOf('load failed') >= 0 ||
        errLow.indexOf('network') >= 0 ||
        errLow.indexOf('aborted') >= 0 ||
        res.httpStatus === 403 ||
        (res.httpStatus === 200 && res.text.length === 0);
      if (isTransient) {
        hilog.warn(
          LOG_DOMAIN,
          LOG_TAG,
          'transient error (status=%{public}d err=%{public}s) on %{public}s, auto-retry %{public}d/%{public}d',
          res.httpStatus,
          res.errorMsg || '-',
          path,
          attempt,
          maxAttempts - 1
        );
        if (attempt === 2) {
          this.refreshBridge();
        } else {
          await this.sleepMs(650);
        }
        await this.ensurePageReady(12000);
        continue;
      }
      break;
    }
    const outcome = new JsonFetchOutcome();
    outcome.httpStatus = res.httpStatus;
    outcome.textLen = res.text.length;
    outcome.errorMsg = res.errorMsg;

    hilog.info(
      LOG_DOMAIN,
      LOG_TAG,
      'fetch path=%{public}s status=%{public}d len=%{public}d page=%{public}s err=%{public}s',
      path,
      res.httpStatus,
      res.text.length,
      this.lastLoadedUrl || '-',
      res.errorMsg || '-'
    );

    if (res.httpStatus === 200 && res.text.length > 0) {
      const parsed = parseJsonObject(res.text);
      if (parsed) {
        outcome.data = parsed;
      } else {
        outcome.errorMsg = `返回非 JSON 内容 (len=${res.text.length})`;
      }
    } else if (!outcome.errorMsg && res.httpStatus !== 200) {
      outcome.errorMsg = `HTTP ${res.httpStatus || 0}`;
    } else if (!outcome.errorMsg) {
      outcome.errorMsg = `空响应 (page=${this.lastLoadedUrl || 'not_loaded'})`;
    }
    return outcome;
  }

  async fetchJson(path: string, extraParams: Record<string, string>): Promise<Record<string, Object>> {
    const out = await this.fetchJsonDetailed(path, extraParams);
    return out.data;
  }

  parseCookieMap(rawInput: string): Map<string, string> {
    const map = new Map<string, string>();
    let cleaned = rawInput.trim();
    if (!cleaned) {
      return map;
    }
    if (cleaned.startsWith('{')) {
      const jsonObj = parseJsonObject(cleaned);
      if (jsonObj) {
        const keys = Object.keys(jsonObj);
        for (let i = 0; i < keys.length; i++) {
          const k = keys[i].trim();
          const v = getString(jsonObj, keys[i]).trim();
          if (k && v) {
            map.set(k, v);
          }
        }
        return map;
      }
    }
    if (cleaned.toLowerCase().startsWith('cookie:')) {
      cleaned = cleaned.slice(7).trim();
    }
    if (
      (cleaned.startsWith('"') && cleaned.endsWith('"')) ||
      (cleaned.startsWith("'") && cleaned.endsWith("'"))
    ) {
      cleaned = cleaned.slice(1, cleaned.length - 1).trim();
    }
    const normalized = cleaned.replace(/[\r\n]+/g, '; ');
    const segments = normalized.split(';');
    for (let i = 0; i < segments.length; i++) {
      const item = segments[i].trim();
      const eq = item.indexOf('=');
      if (eq > 0) {
        const k = item.slice(0, eq).trim();
        const v = item.slice(eq + 1).trim();
        if (k && v) {
          map.set(k, v);
        }
      }
    }
    return map;
  }

  private writeCookiesIntoContainer(rawCookie: string, clearExisting: boolean = false): number {
    const parsedMap = this.parseCookieMap(rawCookie);
    this.savedCookieMap = parsedMap;
    if (clearExisting) {
      try {
        webview.WebCookieManager.clearAllCookiesSync();
      } catch {
        // ignore
      }
    }
    const targetUrl = 'https://www.douyin.com';
    let writtenCount = 0;
    parsedMap.forEach((v: string, k: string) => {
      const candidates: string[] = [
        `${k}=${v}; Domain=.douyin.com; Path=/`,
        `${k}=${v}; Path=/`,
        `${k}=${v}`,
      ];
      for (let c = 0; c < candidates.length; c++) {
        try {
          webview.WebCookieManager.configCookieSync(targetUrl, candidates[c], false, true);
          writtenCount += 1;
          break;
        } catch {
          try {
            webview.WebCookieManager.configCookieSync(targetUrl, candidates[c]);
            writtenCount += 1;
            break;
          } catch {
            // try simpler cookie syntax
          }
        }
      }
    });
    try {
      webview.WebCookieManager.saveCookieSync();
    } catch {
      try {
        webview.WebCookieManager.saveCookieAsync();
      } catch {
        // ignore
      }
    }
    const persisted = this.readCookieString();
    hilog.info(
      LOG_DOMAIN,
      LOG_TAG,
      'wrote %{public}d cookie pairs (written=%{public}d, hasSessionid=%{public}s, hasOdin=%{public}s)',
      parsedMap.size,
      writtenCount,
      String(persisted.indexOf('sessionid=') >= 0),
      String(persisted.indexOf('odin_tt=') >= 0)
    );
    return parsedMap.size;
  }

  async applyCookieString(rawCookie: string): Promise<number> {
    const count = this.writeCookiesIntoContainer(rawCookie, false);
    if (count > 0) {
      this.refreshBridge();
      await this.ensurePageReady(15000);
    }
    return count;
  }

  readCookieString(): string {
    try {
      return webview.WebCookieManager.fetchCookieSync(DOUYIN_HOME) || '';
    } catch {
      return '';
    }
  }

  clearCookies(): void {
    this.savedCookieMap = new Map();
    try {
      webview.WebCookieManager.clearAllCookiesSync();
      webview.WebCookieManager.saveCookieAsync();
    } catch {
      // ignore
    }
    this.refreshBridge();
  }

  async checkAccountStatus(allowInteractiveCaptcha: boolean = true): Promise<AccountStatus> {
    await this.ensurePageReady(15000);
    const status = new AccountStatus();
    status.bridgeUrl = this.lastLoadedUrl;

    const mergedCookies = new Map<string, string>();
    const webMap = this.parseCookieMap(this.readCookieString());
    webMap.forEach((v: string, k: string) => mergedCookies.set(k, v));
    this.savedCookieMap.forEach((v: string, k: string) => mergedCookies.set(k, v));

    status.cookieCount = this.savedCookieMap.size > 0 ? this.savedCookieMap.size : mergedCookies.size;
    status.hasCookie = mergedCookies.size > 0;

    let essential = 0;
    for (let i = 0; i < ESSENTIAL_COOKIE_KEYS.length; i++) {
      if (mergedCookies.has(ESSENTIAL_COOKIE_KEYS[i])) {
        essential += 1;
      }
    }
    status.essentialPresent = essential;

    if (!status.hasCookie) {
      status.verified = false;
      status.loggedIn = false;
      status.statusTitle = '尚未配置 Cookie';
      status.statusDetail = '请粘贴 PC 端复制的抖音 Cookie，点击「保存并验证」';
      return status;
    }

    const out = await this.fetchJsonDetailed('/aweme/v1/web/user/profile/self/', {}, allowInteractiveCaptcha);
    const userRec = getNestedRecord(out.data, 'user');
    const sc = getNumber(out.data, 'status_code', -1);

    if (userRec && getString(userRec, 'uid')) {
      status.verified = true;
      status.loggedIn = true;
      status.uid = getString(userRec, 'uid');
      status.secUid = getString(userRec, 'sec_uid');
      status.nickname = getString(userRec, 'nickname') || '已登录用户';
      const avatarRec = getNestedRecord(userRec, 'avatar_thumb');
      const avatarUrls = getNestedArray(avatarRec, 'url_list');
      if (avatarUrls.length > 0 && typeof avatarUrls[0] === 'string') {
        status.avatarUrl = avatarUrls[0] as string;
      }
      status.statusTitle = 'Cookie 验证成功';
      status.statusDetail = `已连接账号 @${status.nickname}（检测到 ${essential}/4 项核心凭证），可正常解析作品与评论`;
      return status;
    }

    // Minimal PC Cookies often return status_code=8 on /user/profile/self/ while
    // aweme/detail and comment/list work normally; run live functional probes instead.
    let detailProbe = await this.fetchJsonDetailed(
      '/aweme/v1/web/aweme/detail/',
      {
        'aweme_id': '7711726340378049359',
        'aid': '6383',
      },
      allowInteractiveCaptcha
    );
    if (detailProbe.errorMsg === 'CAPTCHA_REQUIRED') {
      status.verified = false;
      status.needsCaptcha = true;
      status.loggedIn = essential >= 2;
      status.statusTitle = '待完成一次安全验证';
      status.statusDetail =
        `已加载电脑端 Cookie（核心字段 ${essential}/4），点击下方「重测」或在解析页直接解析时完成一次抖音人机验证即可`;
      return status;
    }
    if (detailProbe.errorMsg === 'CAPTCHA_CANCELLED') {
      status.verified = false;
      status.needsCaptcha = true;
      status.loggedIn = essential >= 2;
      status.statusTitle = '已取消安全验证';
      status.statusDetail = '抖音接口需要完成一次滑块验证后放行，点击「重测」可重新弹出验证窗口';
      return status;
    }

    let probeDetail = getNestedRecord(detailProbe.data, 'aweme_detail');
    if (!probeDetail && (detailProbe.httpStatus === 403 || detailProbe.textLen === 0)) {
      await this.sleepMs(1200);
      detailProbe = await this.fetchJsonDetailed(
        '/aweme/v1/web/aweme/detail/',
        {
          'aweme_id': '7711726340378049359',
          'aid': '1128',
        },
        allowInteractiveCaptcha
      );
      if (detailProbe.errorMsg === 'CAPTCHA_REQUIRED' || detailProbe.errorMsg === 'CAPTCHA_CANCELLED') {
        status.verified = false;
        status.needsCaptcha = true;
        status.loggedIn = essential >= 2;
        status.statusTitle =
          detailProbe.errorMsg === 'CAPTCHA_CANCELLED' ? '已取消安全验证' : '待完成一次安全验证';
        status.statusDetail =
          detailProbe.errorMsg === 'CAPTCHA_CANCELLED'
            ? '抖音接口需要完成一次滑块验证后放行，点击「重测」可重新弹出验证窗口'
            : `已加载电脑端 Cookie（核心字段 ${essential}/4），点击下方「重测」或在解析页直接解析时完成一次抖音人机验证即可`;
        return status;
      }
      probeDetail = getNestedRecord(detailProbe.data, 'aweme_detail');
    }

    if (probeDetail && getString(probeDetail, 'aweme_id')) {
      const commentProbe = await this.fetchJsonDetailed(
        '/aweme/v1/web/comment/list/',
        {
          'aweme_id': '7711726340378049359',
          'cursor': '0',
          'count': '5',
          'item_type': '0',
          'cut_version': '1',
        },
        allowInteractiveCaptcha
      );
      const commentOk =
        Object.keys(commentProbe.data).length > 0 &&
        getNumber(commentProbe.data, 'status_code', -1) === 0;
      hilog.info(
        LOG_DOMAIN,
        LOG_TAG,
        'verify probe profile_sc=%{public}d detail_ok=true comment_ok=%{public}s essential=%{public}d',
        sc,
        String(commentOk),
        essential
      );
      status.verified = true;
      status.needsCaptcha = false;
      status.loggedIn = essential >= 2;
      if (essential >= 2 && commentOk) {
        status.nickname = 'PC 凭证已就绪';
        status.statusTitle = 'Cookie 验证成功';
        status.statusDetail =
          '实测作品解析与评论接口均正常可用（精简版 Cookie 不返回昵称，不影响解析与下载）';
      } else if (essential >= 2) {
        status.nickname = '基础解析已就绪';
        status.statusTitle = 'Cookie 验证通过';
        status.statusDetail =
          '作品解析接口实测正常可用（如需完整个人资料或受限评论，可复制浏览器完整 Cookie）';
      } else {
        status.nickname = '访客通道';
        status.statusTitle = '接口连通（访客通道）';
        status.statusDetail = '公开作品可解析；粘贴电脑端 Cookie 可解锁评论与博主主页';
      }
      return status;
    }

    hilog.warn(
      LOG_DOMAIN,
      LOG_TAG,
      'verify failed profile_sc=%{public}d detail_http=%{public}d err=%{public}s',
      sc,
      detailProbe.httpStatus,
      detailProbe.errorMsg || '-'
    );
    status.verified = false;
    status.needsCaptcha = false;
    status.loggedIn = false;
    status.statusTitle = 'Cookie 验证失败';
    status.statusDetail =
      `作品接口实测异常（${detailProbe.errorMsg || `HTTP ${detailProbe.httpStatus || 0}`}，profile/self status_code=${sc}），请重新复制完整 Cookie`;
    status.errorMsg = status.statusDetail;
    return status;
  }

  async getAwemeDetailDetailed(awemeId: string): Promise<AwemeFetchOutcome> {
    const outcome = new AwemeFetchOutcome();
    const aids: string[] = ['6383', '1128'];
    let lastErr = '';

    for (let i = 0; i < aids.length; i++) {
      if (i > 0) {
        await this.sleepMs(350);
      }
      const resp = await this.fetchJsonDetailed('/aweme/v1/web/aweme/detail/', {
        'aweme_id': awemeId,
        'aid': aids[i],
      });
      outcome.httpStatus = resp.httpStatus;
      const detail = getNestedRecord(resp.data, 'aweme_detail');
      if (detail) {
        outcome.work = extractAwemeWork(detail, '单个作品');
        return outcome;
      }
      if (resp.errorMsg === 'CAPTCHA_CANCELLED') {
        outcome.errorMsg = '已取消安全验证，请重试解析并完成验证';
        return outcome;
      }
      if (resp.errorMsg) {
        lastErr = resp.errorMsg;
      } else {
        const filter = getNestedRecord(resp.data, 'filter_detail');
        const reason = filter ? getString(filter, 'filter_reason') : '';
        const sc = getNumber(resp.data, 'status_code', 0);
        lastErr = reason ? `被过滤(${reason})` : `aweme_detail 为空 (status_code=${sc})`;
      }
    }
    outcome.errorMsg = lastErr || '未获取到作品详情';
    return outcome;
  }

  async getAwemeDetail(awemeId: string): Promise<AwemeWork | null> {
    const out = await this.getAwemeDetailDetailed(awemeId);
    return out.work;
  }

  async getUserProfile(secUid: string): Promise<AuthorProfile | null> {
    if (!secUid) {
      return null;
    }
    const resp = await this.fetchJsonDetailed('/aweme/v1/web/user/profile/other/', {
      'sec_user_id': secUid,
    });
    const userRec = getNestedRecord(resp.data, 'user');
    if (!userRec) {
      return null;
    }
    const profile = new AuthorProfile();
    profile.secUid = getString(userRec, 'sec_uid') || secUid;
    profile.uid = getString(userRec, 'uid');
    profile.nickname = getString(userRec, 'nickname') || '未知作者';
    profile.signature = getString(userRec, 'signature');
    profile.uniqueId = getString(userRec, 'unique_id') || getString(userRec, 'short_id');
    profile.followerCount = getNumber(userRec, 'follower_count', getNumber(userRec, 'mplatform_followers_count', 0));
    profile.followingCount = getNumber(userRec, 'following_count', 0);
    profile.totalFavorited = getNumber(userRec, 'total_favorited', 0);
    profile.awemeCount = getNumber(userRec, 'aweme_count', 0);
    const avRec = getNestedRecord(userRec, 'avatar_larger') || getNestedRecord(userRec, 'avatar_thumb');
    const avUrls = getNestedArray(avRec, 'url_list');
    if (avUrls.length > 0 && typeof avUrls[0] === 'string') {
      profile.avatarUrl = avUrls[0] as string;
    }
    return profile;
  }

  async getUserPostsPage(secUid: string, cursor: number = 0, count: number = 18): Promise<AuthorPostsPage> {
    const page = new AuthorPostsPage();
    if (!secUid) {
      page.errorMsg = '缺少作者标识';
      return page;
    }
    const resp = await this.fetchJsonDetailed('/aweme/v1/web/aweme/post/', {
      'sec_user_id': secUid,
      'max_cursor': String(cursor),
      'count': String(count),
      'locate_query': 'false',
      'show_live_replay_strategy': '1',
      'need_time_list': '1',
      'time_list_query': '0',
      'whale_cut_token': '',
      'cut_version': '1',
      'publish_video_strategy_type': '2',
    });
    const keys = Object.keys(resp.data);
    if (keys.length === 0) {
      page.errorMsg = resp.errorMsg || '未获取到作者作品列表';
      return page;
    }
    const statusCode = getNumber(resp.data, 'status_code', 0);
    if (statusCode !== 0) {
      page.errorMsg = `作者作品接口异常 (status_code=${statusCode})`;
      return page;
    }
    const list = getNestedArray(resp.data, 'aweme_list');
    for (let i = 0; i < list.length; i++) {
      const rec = asRecord(list[i]);
      if (!rec) {
        continue;
      }
      const work = extractAwemeWork(rec, '博主作品');
      if (work) {
        page.works.push(work);
      }
    }
    page.hasMore = getBool(resp.data, 'has_more', false);
    page.nextCursor = getNumber(resp.data, 'max_cursor', 0);
    return page;
  }

  async getUserPosts(secUid: string, maxItems: number = 30): Promise<AwemeWork[]> {
    const works: AwemeWork[] = [];
    let cursor = 0;
    let guard = 0;
    while (guard < 6 && works.length < maxItems) {
      guard += 1;
      const data = await this.fetchJson('/aweme/v1/web/aweme/post/', {
        'sec_user_id': secUid,
        'max_cursor': String(cursor),
        'count': '18',
        'locate_query': 'false',
        'show_live_replay_strategy': '1',
        'need_time_list': '1',
        'time_list_query': '0',
        'whale_cut_token': '',
        'cut_version': '1',
        'publish_video_strategy_type': '2',
      });
      const list = getNestedArray(data, 'aweme_list');
      if (list.length === 0) {
        break;
      }
      for (let i = 0; i < list.length; i++) {
        const rec = asRecord(list[i]);
        if (!rec) {
          continue;
        }
        const work = extractAwemeWork(rec, '博主作品');
        if (work) {
          works.push(work);
          if (works.length >= maxItems) {
            break;
          }
        }
      }
      if (!getBool(data, 'has_more', false)) {
        break;
      }
      const nextCursor = getNumber(data, 'max_cursor', 0);
      if (nextCursor <= 0 || nextCursor === cursor) {
        break;
      }
      cursor = nextCursor;
    }
    return works;
  }

  async getMixAwemes(mixId: string, maxItems: number = 30): Promise<AwemeWork[]> {
    const works: AwemeWork[] = [];
    let cursor = 0;
    let guard = 0;
    while (guard < 6 && works.length < maxItems) {
      guard += 1;
      const data = await this.fetchJson('/aweme/v1/web/mix/aweme/', {
        'mix_id': mixId,
        'cursor': String(cursor),
        'count': '20',
      });
      const list = getNestedArray(data, 'aweme_list');
      if (list.length === 0) {
        break;
      }
      for (let i = 0; i < list.length; i++) {
        const rec = asRecord(list[i]);
        if (!rec) {
          continue;
        }
        const work = extractAwemeWork(rec, '合集作品');
        if (work) {
          works.push(work);
          if (works.length >= maxItems) {
            break;
          }
        }
      }
      if (!getBool(data, 'has_more', false)) {
        break;
      }
      const nextCursor = getNumber(data, 'cursor', getNumber(data, 'max_cursor', 0));
      if (nextCursor === cursor) {
        break;
      }
      cursor = nextCursor;
    }
    return works;
  }

  /**
   * Anti-ban comment guard:
   * - Strictly serializes comment & reply API requests (concurrency = 1).
   * - Injects human-like jitter (1200-2400ms) between consecutive comment calls (0ms on idle first hit).
   * - Enforces a soft sliding-window cap (12 requests / 60s) and a 20s circuit breaker on risk signals.
   */
  private async runWithCommentGuard<T>(task: () => Promise<T>, onBlocked: (msg: string) => T): Promise<T> {
    let resultHolder: T | null = null;
    const nextRun = this.commentSerialChain.then(async () => {
      const now = Date.now();
      if (now < this.commentCooldownUntil) {
        const remainSec = Math.max(1, Math.ceil((this.commentCooldownUntil - now) / 1000));
        resultHolder = onBlocked(`接口保护冷却中，请 ${remainSec} 秒后再试`);
        return;
      }
      const cutoff = now - 60000;
      const recent: number[] = [];
      for (let i = 0; i < this.commentReqTimestamps.length; i++) {
        if (this.commentReqTimestamps[i] > cutoff) {
          recent.push(this.commentReqTimestamps[i]);
        }
      }
      this.commentReqTimestamps = recent;
      if (this.commentReqTimestamps.length >= 12) {
        resultHolder = onBlocked('为保护账号安全已放慢评论加载节奏，请稍候片刻再拉取更多');
        return;
      }
      if (this.lastCommentReqAt > 0) {
        const elapsed = now - this.lastCommentReqAt;
        const minGap = 1200 + Math.floor(Math.random() * 1200);
        if (elapsed < minGap) {
          await this.sleepMs(minGap - elapsed);
        }
      }
      const reqNow = Date.now();
      this.lastCommentReqAt = reqNow;
      this.commentReqTimestamps.push(reqNow);
      resultHolder = await task();
    });
    this.commentSerialChain = nextRun.then(() => undefined).catch(() => undefined);
    await nextRun;
    return resultHolder as T;
  }

  /**
   * Fetches strictly ONE page of comments (`count = 20`) through the anti-ban guard.
   * Replaces multi-page burst loops so initial load returns in ~350ms with human-like traffic.
   */
  async getAwemeCommentsPage(
    awemeId: string,
    cursor: number = 0,
    count: number = 20
  ): Promise<CommentsLoadResult> {
    return await this.runWithCommentGuard<CommentsLoadResult>(
      async (): Promise<CommentsLoadResult> => {
        const safeCount = Math.max(5, Math.min(20, count));
        const resp = await this.fetchJsonDetailed('/aweme/v1/web/comment/list/', {
          'aweme_id': awemeId,
          'cursor': String(Math.max(0, cursor)),
          'count': String(safeCount),
          'item_type': '0',
          'insert_ids': '',
          'whale_cut_token': '',
          'cut_version': '1',
          'rcFT': '',
        });
        const data = resp.data;
        const keys = Object.keys(data);
        const result = new CommentsLoadResult();
        result.awemeId = awemeId;
        result.cachedAt = Date.now();

        if (keys.length === 0) {
          result.complete = false;
          result.hasMore = false;
          result.warning = `评论接口返回空响应（${resp.errorMsg || '可能需要登录 Cookie'}）`;
          if (resp.httpStatus === 403 || resp.errorMsg === 'CAPTCHA_CANCELLED') {
            this.commentCooldownUntil = Date.now() + 20000;
          }
          return result;
        }
        const statusCode = getNumber(data, 'status_code', 0);
        if (statusCode !== 0) {
          result.complete = false;
          result.hasMore = false;
          result.warning = `评论接口异常 status_code=${statusCode}`;
          this.commentCooldownUntil = Date.now() + 20000;
          return result;
        }

        const rawComments: Object[] = [];
        const seen = new Set<string>();
        const items = getNestedArray(data, 'comments');
        for (let i = 0; i < items.length; i++) {
          const cRec = asRecord(items[i]);
          if (!cRec) {
            continue;
          }
          const cid = getString(cRec, 'cid') || getString(cRec, 'comment_id');
          if (cid && seen.has(cid)) {
            continue;
          }
          if (cid) {
            seen.add(cid);
          }
          rawComments.push(cRec);
        }

        const extracted = extractCommentsAndImages(rawComments);
        let voiceCount = 0;
        for (let i = 0; i < extracted[0].length; i++) {
          if (extracted[0][i].hasAudio) {
            voiceCount += 1;
          }
        }
        const hasMoreFlag = getBool(data, 'has_more', false);
        const nextCursor = getNumber(data, 'cursor', cursor + rawComments.length);
        result.comments = extracted[0];
        result.images = extracted[1];
        result.voiceCount = voiceCount;
        result.hasMore = hasMoreFlag && items.length > 0 && nextCursor !== cursor;
        result.nextCursor = nextCursor;
        result.complete = !result.hasMore;
        return result;
      },
      (blockedMsg: string): CommentsLoadResult => {
        const limited = new CommentsLoadResult();
        limited.awemeId = awemeId;
        limited.complete = false;
        limited.hasMore = true;
        limited.nextCursor = cursor;
        limited.rateLimited = true;
        limited.warning = blockedMsg;
        return limited;
      }
    );
  }

  /** Backward-compatible entry point; strictly fetches a single guarded page (20 comments). */
  async getAwemeComments(
    awemeId: string,
    _includeReplies: boolean = false,
    maxComments: number = 20
  ): Promise<CommentsLoadResult> {
    return await this.getAwemeCommentsPage(awemeId, 0, Math.min(20, Math.max(5, maxComments)));
  }

  async getCommentReplies(
    awemeId: string,
    commentId: string,
    cursor: number = 0,
    count: number = 20
  ): Promise<CommentRepliesResult> {
    if (!awemeId || !commentId) {
      const empty = new CommentRepliesResult();
      empty.errorMsg = '缺少作品或评论标识';
      return empty;
    }
    return await this.runWithCommentGuard<CommentRepliesResult>(
      async (): Promise<CommentRepliesResult> => {
        const out = new CommentRepliesResult();
        const resp = await this.fetchJsonDetailed('/aweme/v1/web/comment/list/reply/', {
          'item_id': awemeId,
          'comment_id': commentId,
          'cursor': String(cursor),
          'count': String(Math.min(20, Math.max(5, count))),
        });
        const keys = Object.keys(resp.data);
        if (keys.length === 0) {
          out.errorMsg = resp.errorMsg || '未获取到楼中楼回复';
          if (resp.httpStatus === 403 || resp.errorMsg === 'CAPTCHA_CANCELLED') {
            this.commentCooldownUntil = Date.now() + 20000;
          }
          return out;
        }
        const statusCode = getNumber(resp.data, 'status_code', 0);
        if (statusCode !== 0) {
          out.errorMsg = `回复接口异常 status_code=${statusCode}`;
          this.commentCooldownUntil = Date.now() + 20000;
          return out;
        }
        const items = getNestedArray(resp.data, 'comments');
        for (let i = 0; i < items.length; i++) {
          const rRec = asRecord(items[i]);
          if (!rRec) {
            continue;
          }
          const replyItem: CommentItem = extractCommentItem(rRec, `${commentId}_r${cursor}_${i}`);
          out.replies.push(replyItem);
          if (replyItem.hasAudio) {
            out.voiceCount += 1;
          }
          for (let j = 0; j < replyItem.images.length; j++) {
            const rImg: CommentImageItem = replyItem.images[j];
            out.images.push(rImg);
          }
        }
        out.nextCursor = getNumber(resp.data, 'cursor', cursor + out.replies.length);
        out.hasMore = getBool(resp.data, 'has_more', false);
        return out;
      },
      (blockedMsg: string): CommentRepliesResult => {
        const limited = new CommentRepliesResult();
        limited.errorMsg = blockedMsg;
        return limited;
      }
    );
  }
}
