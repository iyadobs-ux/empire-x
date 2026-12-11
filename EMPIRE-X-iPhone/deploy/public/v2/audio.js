/* صوت EMPIRE X: موسيقى سينمائية مولَّدة برمجيًا + مؤثرات. كلها قابلة للإيقاف (إعداد محفوظ). */
(function(){
var A={on:localStorage.getItem('exv2.snd')!=='0',ctx:null,m:null,vol:.5};
function C(){if(!A.ctx){try{A.ctx=new(window.AudioContext||window.webkitAudioContext)()}catch(e){}}if(A.ctx&&A.ctx.state==='suspended')A.ctx.resume();return A.ctx}
function tone(f,d,type,g,t0,dest,det){var c=C();if(!c)return;var o=c.createOscillator(),v=c.createGain();o.type=type||'sine';o.frequency.value=f;if(det)o.detune.value=det;var t=(t0||c.currentTime);v.gain.setValueAtTime(.0001,t);v.gain.exponentialRampToValueAtTime(g||.05,t+Math.min(.06,d/4));v.gain.exponentialRampToValueAtTime(.0001,t+d);o.connect(v);v.connect(dest||c.destination);o.start(t);o.stop(t+d+.05)}
A.set=function(v){A.on=!!v;try{localStorage.setItem('exv2.snd',v?'1':'0')}catch(e){}if(!v)A.stopMusic();else if(A.want)A.music(A.want)};
A.sfx=function(k){if(!A.on)return;var c=C();if(!c)return;var t=c.currentTime;
 if(k==='tap')tone(520,.08,'triangle',.04,t);
 else if(k==='build'){for(var i=0;i<3;i++)tone(120+i*10,.12,'square',.05,t+i*.13);tone(900,.05,'triangle',.03,t+.4)}
 else if(k==='done'){[523,659,784].forEach(function(f,i){tone(f,.3,'triangle',.06,t+i*.09)})}
 else if(k==='claim'){[659,784,988,1318].forEach(function(f,i){tone(f,.35,'sine',.06,t+i*.08)});tone(2000,.4,'sine',.02,t+.3)}
 else if(k==='fanfare'){[392,392,523,659,784].forEach(function(f,i){tone(f,.55,'sawtooth',.035,t+i*.16);tone(f/2,.6,'triangle',.05,t+i*.16)});tone(1046,1.2,'sine',.05,t+.9)}
 else if(k==='whoosh'){var n=c.createBufferSource(),b=c.createBuffer(1,c.sampleRate*.7,c.sampleRate),d=b.getChannelData(0);for(var j=0;j<d.length;j++)d[j]=(Math.random()*2-1)*(1-j/d.length);n.buffer=b;var f=c.createBiquadFilter();f.type='bandpass';f.frequency.setValueAtTime(300,t);f.frequency.exponentialRampToValueAtTime(2400,t+.6);var v=c.createGain();v.gain.value=.06;n.connect(f);f.connect(v);v.connect(c.destination);n.start(t)}
 else if(k==='error')tone(160,.25,'square',.04,t);
 try{if(navigator.vibrate&&(k==='claim'||k==='fanfare'))navigator.vibrate([25,40,25])}catch(e){}};
// موسيقى: وسادة هارمونية بطيئة + نبض طبل منخفض + لحن قصير متقطع
A.music=function(mode){A.want=mode;if(!A.on)return;var c=C();if(!c||A.m)return;
 var out=c.createGain();out.gain.value=0;out.connect(c.destination);out.gain.linearRampToValueAtTime(A.vol*(mode==='city'?.5:1),c.currentTime+3);
 var lp=c.createBiquadFilter();lp.type='lowpass';lp.frequency.value=900;lp.connect(out);
 var lfo=c.createOscillator(),lg=c.createGain();lfo.frequency.value=.08;lg.gain.value=300;lfo.connect(lg);lg.connect(lp.frequency);lfo.start();
 var chords=[[110,165,220,261.6],[87.3,130.8,174.6,261.6],[98,146.8,196,246.9],[110,164.8,220,277.2]],step=0,timer;
 function bar(){var ch=chords[step++%chords.length],t=c.currentTime;ch.forEach(function(f,i){tone(f,6.2,'sawtooth',.012,t,lp,i*5-8);tone(f*2,6.2,'triangle',.008,t,lp)});
  if(mode!=='city'){tone(55,.5,'sine',.12,t,out);tone(55,.5,'sine',.1,t+3,out)}
  [0,1.5,3,4.5].forEach(function(o,i){if(Math.random()<.7)tone(ch[(i+1)%4]*2,1.4,'sine',.02,t+o,lp)})}
 bar();timer=setInterval(bar,6000);A.m={out:out,timer:timer,lfo:lfo}};
A.stopMusic=function(){var m=A.m;if(!m)return;A.m=null;clearInterval(m.timer);try{m.out.gain.linearRampToValueAtTime(0,A.ctx.currentTime+.6);setTimeout(function(){try{m.lfo.stop()}catch(e){}},900)}catch(e){}};
window.AUD=A;
})();
