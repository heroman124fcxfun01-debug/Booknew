import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Trình phát YouTube chính chủ chạy trong WebView ẩn (khung nhúng IFrame API).
///
/// Lấy link luồng bằng thư viện bên thứ ba ngày càng hay bị YouTube trả 403
/// (đòi "PO token"). Trình phát của chính YouTube trong WebView tự lo mọi thứ
/// đó nên ổn định hơn; đổi lại chỉ phát được video cho phép nhúng.
class YtWebPlayer {
  YtWebPlayer({
    required this.onTime,
    required this.onState,
    required this.onError,
  });

  /// Vị trí hiện tại và tổng thời lượng, tính bằng giây (khoảng 2 lần/giây).
  final void Function(double position, double duration) onTime;

  /// Trạng thái của YouTube: 0 hết video, 1 đang phát, 2 tạm dừng, 3 đang đệm.
  final void Function(int state) onState;

  /// Mã lỗi của YouTube (100, 101, 150, 152, 153...).
  final void Function(int code) onError;

  // YouTube chỉ nhúng khi trang nhúng có nguồn (Referer) và nguồn đó không
  // được giả là youtube.com (lỗi 153 khi thiếu, 152 khi giả).
  static const _origin = 'https://com.booknew.booknew';

  /// Cho trình phát YouTube tưởng trang vẫn đang hiện, để không tự tạm dừng
  /// khi tắt màn hình hoặc thoát ra màn hình chính (nghe nền).
  static const _bgScript = r'''
(function(){
  var h=location.hostname;
  if(!/(^|\.)youtube(-nocookie)?\.com$/.test(h))return;
  if(window.__bnBg)return;window.__bnBg=1;
  try{
    var vis=function(o,k,v){try{Object.defineProperty(o,k,{configurable:true,get:function(){return v;}});}catch(e){}};
    vis(document,'hidden',false);vis(document,'webkitHidden',false);
    vis(document,'visibilityState','visible');vis(document,'webkitVisibilityState','visible');
    var stop=function(e){e.stopImmediatePropagation();};
    ['visibilitychange','webkitvisibilitychange','pagehide','freeze'].forEach(function(t){
      window.addEventListener(t,stop,true);
      document.addEventListener(t,stop,true);
    });
    document.hasFocus=function(){return true;};
  }catch(e){}
})();
''';

  /// Chặn quảng cáo cho riêng người dùng (dùng cá nhân trên máy mình).
  /// Chạy trong MỌI khung của trang, kể cả khung nhúng của YouTube:
  /// 1) bỏ phần "adPlacements/playerAds/adSlots" khỏi dữ liệu trình phát,
  /// 2) nếu vẫn lọt quảng cáo thì tua thẳng tới cuối và bấm "Bỏ qua",
  /// 3) ẩn lớp quảng cáo phủ lên video.
  static const _adScript = r'''
(function(){
  var h=location.hostname;
  if(!/(^|\.)youtube(-nocookie)?\.com$/.test(h))return;
  if(window.__bnAd)return;window.__bnAd=1;
  var K=['adPlacements','playerAds','adSlots','adBreakHeartbeatParams','adBreakParams'];
  function clean(o,d){
    try{
      if(!o||typeof o!=='object'||(d||0)>3)return o;
      for(var i=0;i<K.length;i++){if(K[i] in o)delete o[K[i]];}
      if(o.playerResponse)clean(o.playerResponse,(d||0)+1);
    }catch(e){}
    return o;
  }
  var jp=JSON.parse;
  JSON.parse=function(){return clean(jp.apply(this,arguments),0);};
  if(window.Response&&Response.prototype.json){
    var rj=Response.prototype.json;
    Response.prototype.json=function(){
      return rj.apply(this,arguments).then(function(o){return clean(o,0);});
    };
  }
  function tick(){
    try{
      var p=document.querySelector('.html5-video-player');
      var v=document.querySelector('video');
      var ad=p&&(p.classList.contains('ad-showing')||p.classList.contains('ad-interrupting'));
      if(ad&&v&&isFinite(v.duration)&&v.duration>0)v.currentTime=v.duration;
      var b=document.querySelector('.ytp-skip-ad-button,.ytp-ad-skip-button,.ytp-ad-skip-button-modern');
      if(b)b.click();
      var c=document.querySelector('.ytp-ad-overlay-close-button');
      if(c)c.click();
    }catch(e){}
  }
  setInterval(tick,250);
  try{
    var st=document.createElement('style');
    st.textContent='.video-ads,.ytp-ad-module,.ytp-ad-overlay-container,.ytp-ad-image-overlay,.ytp-ad-player-overlay{display:none!important}';
    (document.head||document.documentElement).appendChild(st);
  }catch(e){}
})();
''';

  /// Chặn ở mức mạng các địa chỉ quảng cáo/theo dõi quảng cáo.
  static final _blockers = <ContentBlocker>[
    for (final f in const [
      r'.*doubleclick\.net.*',
      r'.*googlesyndication\.com.*',
      r'.*googleadservices\.com.*',
      r'.*youtube\.com/pagead/.*',
      r'.*google\.com/pagead/.*',
      r'.*youtube\.com/api/stats/ads.*',
      r'.*youtube\.com/ptracking.*',
      r'.*youtube\.com/get_midroll.*',
    ])
      ContentBlocker(
        trigger: ContentBlockerTrigger(urlFilter: f),
        action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
      ),
  ];

  static const _html = '''
<!doctype html><html><head><meta charset="utf-8">
<meta name="referrer" content="strict-origin-when-cross-origin">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;background:#000}#p{width:100vw;height:56vw}</style>
</head><body><div id="p"></div>
<script>
var player=null;
function send(o){try{if(window.bnYt){window.bnYt.post(JSON.stringify(o))}else{window.flutter_inappwebview.callHandler('yt',o)}}catch(e){}}
var tag=document.createElement('script');
tag.src='https://www.youtube.com/iframe_api';
tag.onerror=function(){send({t:'apifail'})};
document.head.appendChild(tag);
function onYouTubeIframeAPIReady(){send({t:'api'})}
function ytLoad(id,start,rate){
  if(player){player.loadVideoById({videoId:id,startSeconds:start});player.setPlaybackRate(rate);return}
  player=new YT.Player('p',{
    host:'https://www.youtube-nocookie.com',
    videoId:id,
    playerVars:{autoplay:1,playsinline:1,controls:0,rel:0,start:start,enablejsapi:1,origin:location.origin},
    events:{
      onReady:function(e){e.target.setPlaybackRate(rate);e.target.playVideo();send({t:'ready'})},
      onStateChange:function(e){send({t:'state',v:e.data})},
      onError:function(e){send({t:'error',v:e.data})}
    }
  });
}
function ytCmd(c,a){
  if(!player)return;
  if(c==='play')player.playVideo();
  else if(c==='pause')player.pauseVideo();
  else if(c==='seek')player.seekTo(a,true);
  else if(c==='rate')player.setPlaybackRate(a);
  else if(c==='stop')player.stopVideo();
}
setInterval(function(){
  if(player&&player.getCurrentTime){send({t:'time',p:player.getCurrentTime(),d:player.getDuration()})}
},500);
</script></body></html>
''';

  // [KOTLIN-IOS-6] Android: WebView riêng viết bằng Kotlin (YtPlayer.kt) để
  // thoát app vẫn nghe. Máy khác: WebView ẩn của flutter_inappwebview.
  static const _native = MethodChannel('booknew/yt');
  bool _nativeOn = false;

  HeadlessInAppWebView? _view;
  InAppWebViewController? _web;
  Completer<void>? _api;
  Completer<void>? _ready;

  void _onMessage(List<dynamic> args) {
    if (args.isEmpty || args.first is! Map) return;
    final m = args.first as Map;
    switch (m['t']) {
      case 'api':
        if (_api?.isCompleted == false) _api!.complete();
      case 'apifail':
        if (_api?.isCompleted == false) {
          _api!.completeError('Không tải được trình phát YouTube (kiểm tra mạng).');
        }
      case 'ready':
        if (_ready?.isCompleted == false) _ready!.complete();
      case 'state':
        onState((m['v'] as num?)?.toInt() ?? -1);
      case 'time':
        final p = (m['p'] as num?)?.toDouble() ?? 0;
        final d = (m['d'] as num?)?.toDouble() ?? 0;
        onTime(p, d.isNaN ? 0 : d);
      case 'error':
        final code = (m['v'] as num?)?.toInt() ?? 0;
        if (_ready?.isCompleted == false) _ready!.completeError(code);
        onError(code);
    }
  }

  Future<void> _onNative(MethodCall call) async {
    if (call.method == 'message') {
      _onMessage([jsonDecode(call.arguments as String)]);
    } else if (call.method == 'gone') {
      _nativeOn = false;
      onError(5);
    }
  }

  Future<void> _ensure() async {
    if (_view != null || _nativeOn) return;
    final api = Completer<void>();
    _api = api;
    if (Platform.isAndroid) {
      // [KOTLIN-IOS-6]
      _native.setMethodCallHandler(_onNative);
      try {
        await _native.invokeMethod<void>('start', {
          'html': _html,
          'origin': _origin,
          'scripts': [_adScript, _bgScript],
          'block': [for (final b in _blockers) b.trigger.urlFilter],
        });
        _nativeOn = true;
        await api.future.timeout(const Duration(seconds: 20),
            onTimeout: () =>
                throw 'Trình phát YouTube không khởi động được (quá 20 giây).');
      } catch (_) {
        await dispose();
        rethrow;
      }
      return;
    }
    final view = HeadlessInAppWebView(
      initialSize: const Size(360, 203),
      initialData: InAppWebViewInitialData(
        data: _html,
        baseUrl: WebUri(_origin),
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: _bgScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
          allowedOriginRules: {'*'},
        ),
        UserScript(
          source: _adScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
          allowedOriginRules: {'*'},
        ),
      ]),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        contentBlockers: _blockers,
      ),
      onWebViewCreated: (c) {
        _web = c;
        c.addJavaScriptHandler(handlerName: 'yt', callback: _onMessage);
      },
    );
    _view = view;
    try {
      await view.run();
      await api.future.timeout(const Duration(seconds: 20),
          onTimeout: () => throw 'Trình phát YouTube không khởi động được (quá 20 giây).');
    } catch (_) {
      await dispose();
      rethrow;
    }
  }

  /// Mở video [id] và phát từ giây [startSec]. Xong khi trình phát báo sẵn sàng.
  Future<void> load(String id, {int startSec = 0, double rate = 1}) async {
    await _ensure();
    final ready = Completer<void>();
    _ready = ready;
    await _eval('ytLoad(${jsonEncode(id)},$startSec,$rate)');
    await ready.future.timeout(const Duration(seconds: 25),
        onTimeout: () => throw 'YouTube không phản hồi (quá 25 giây).');
  }

  Future<void> _eval(String js) async {
    if (_nativeOn) {
      await _native.invokeMethod<void>('eval', {'js': js}); // [KOTLIN-IOS-6]
    } else {
      await _web?.evaluateJavascript(source: js);
    }
  }

  Future<void> _cmd(String c, [Object? arg]) =>
      _eval('ytCmd(${jsonEncode(c)},${jsonEncode(arg)})');

  Future<void> play() => _cmd('play');
  Future<void> pause() => _cmd('pause');
  Future<void> seek(double seconds) => _cmd('seek', seconds);
  Future<void> setRate(double r) => _cmd('rate', r);
  Future<void> stop() => _cmd('stop');

  /// Nhả WebView (giải phóng bộ nhớ); lần phát sau tự dựng lại.
  Future<void> dispose() async {
    final v = _view;
    _view = null;
    _web = null;
    try {
      if (_nativeOn) {
        _nativeOn = false;
        await _native.invokeMethod<void>('dispose'); // [KOTLIN-IOS-6]
      }
      await v?.dispose();
    } catch (_) {}
  }

  /// Lời giải thích tiếng Việt cho mã lỗi của YouTube.
  static String describeError(int code) {
    switch (code) {
      case 2:
        return 'YouTube báo mã video không hợp lệ.';
      case 5:
        return 'Trình phát HTML5 của YouTube gặp lỗi.';
      case 100:
        return 'Video đã bị xóa hoặc để riêng tư.';
      case 101:
      case 150:
        return 'Chủ video không cho phát ngoài YouTube (cấm nhúng).';
      case 152:
        return 'YouTube từ chối phát nhúng (mã 152: nguồn trang không hợp lệ).';
      case 153:
        return 'YouTube từ chối phát nhúng (mã 153: thiếu thông tin nguồn Referer).';
      default:
        return 'YouTube báo lỗi mã $code.';
    }
  }
}
