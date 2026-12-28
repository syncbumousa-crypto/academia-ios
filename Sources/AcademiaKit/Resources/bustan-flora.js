/* ============================================================
   البستان — مولّدُ الأشجار (ROADMAP-BUSTAN)
   ============================================================
   عشرةُ أنواعٍ × عشرِ مراحل، تُرسم بالشيفرة لا بالصور. نقله البستانُ من صفحة صاحب الموقع «خلفية الواحة» كما هو: الرسمُ رسمُه لم يُمَسّ.
   ‎BstFlora.make(نوع، مرحلة 1-10)‎ رسمةٌ بوحداتٍ ثابتة (الجذعُ عند س=0 والأرضُ عند ص=0، وص لفوق). والشجرةُ نفسُها تكبر: التفرّعُ
   مبنيٌّ على رقمٍ ثابتٍ لكلّ غصن، فالمرحلةُ الجاية تُكمل التي قبلها.
   ‎
   **ويعمل في عاملٍ (‎Worker‎) لا على خيط الصفحة** (آخرُ الملفّ): الشجرةُ الكبيرةُ ‎2700‎ ورقة، ورسمُها على خيط الصفحة هو التعليقُ بعينه.
   والمتصفّحُ بلا عاملٍ يحمله في الصفحة ويرسم به واحدةً في كلّ فراغ (‎bustan.js‎).
   ‎
   ومن غيّر رسمًا هنا يُشغّل ‎node tools/bustan-meta.mjs‎: جدولُ المقاسات في ‎bustan.js‎ يُولَّد من هذا الملفّ، والنشرُ يُرفض إن افترقا. */
self.BstFlora=(()=>{
const PI=Math.PI,TAU=PI*2,{sin,cos,min,max,abs,sqrt,floor,round,atan2,hypot}=Math,lerp=(a,b,t)=>a+(b-a)*t,cl=(x,a=0,b=1)=>max(a,min(b,x)),STAGES=10;
const hash=(a,b)=>{let h=Math.imul(a^0x9e3779b9,0x85ebca6b)^Math.imul((b+1)|0,0xc2b2ae35);h^=h>>>15;h=Math.imul(h,0x2c1b3c6d);h^=h>>>12;h=Math.imul(h,0x297a2d39);h^=h>>>15;return(h>>>0)/4294967296};
const rng=s=>{let a=s|0;return()=>{a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296}};
/* لوحة: عمليات بالترتيب، والأشكال من نفس اللون تنجمع في مسار واحد */
class Art{constructor(){this.o=[];this.b=[1e9,1e9,-1e9,-1e9]}
  see(x,y,r=0){const b=this.b;if(x-r<b[0])b[0]=x-r;if(y-r<b[1])b[1]=y-r;if(x+r>b[2])b[2]=x+r;if(y+r>b[3])b[3]=y+r}
  fill(c,al=1){const p=new Path2D();this.o.push([0,c,p,al]);return p}
  line(c,w,al=1){const p=new Path2D();this.o.push([1,c,p,al,w]);return p}
  draw(x,ton=c=>c){x.lineCap=x.lineJoin='round';for(const[t,c,p,al,w]of this.o){x.globalAlpha=al;if(t){x.strokeStyle=ton(c);x.lineWidth=w;x.stroke(p)}else{x.fillStyle=ton(c);x.fill(p)}}x.globalAlpha=1}}
/* لونُ الشجرة في المشهد: كان مرشِّحًا على لوحتها (‎brightness(.84) saturate(.92)‎) يُحسب مع كلّ إطار، فصار في ألوانها نفسِها — والنتيجةُ هي هي */
const DUSK=new Map(),dusk=c=>{let r=DUSK.get(c);if(r)return r;const[R,G,B,a=1]=c[0]==='#'?[1,3,5].map(i=>parseInt(c.slice(i,i+2),16)):c.match(/[\d.]+/g).map(Number),b=.84,q=.92,y=(.213*R+.715*G+.072*B)*b*(1-q),f=v=>max(0,min(255,round(y+v*b*q)));DUSK.set(c,r=`rgba(${f(R)},${f(G)},${f(B)},${a})`);return r};
/* أوراق: بيضاوية مدببة. f سمك الورقة عند الثلث */
const leaf=(p,x,y,a,l,w,m=.42)=>{const c=cos(a),s=sin(a),tx=x+c*l,ty=y+s*l,mx=x+c*l*m,my=y+s*l*m,nx=-s*w,ny=c*w;p.moveTo(x,y);p.quadraticCurveTo(mx+nx,my+ny,tx,ty);p.quadraticCurveTo(mx-nx,my-ny,x,y)};
const dot=(p,x,y,r,q=r,a=0)=>{p.moveTo(x+r*cos(a),y+r*sin(a));p.ellipse(x,y,r,q,a,0,TAU)};
const qp=(s,t)=>{const u=1-t;return[u*u*s[0]+2*u*t*s[2]+t*t*s[4],u*u*s[1]+2*u*t*s[3]+t*t*s[5]]},qa=(s,t)=>atan2((1-t)*(s[3]-s[1])+t*(s[5]-s[3]),(1-t)*(s[2]-s[0])+t*(s[4]-s[2]));
/* غصن: مقطع منحني يضيق [x0,y0,cx,cy,x1,y1,w0,w1] مع إزاحة للظل */
const limb=(p,s,k=1,off=0)=>{const a=qa(s,0),b=qa(s,1),m=(s[6]+s[7])/2,am=qa(s,.5),A=[s[6]*k,s[7]*k,m*k],o=[s[6]*off,s[7]*off,m*off],n=(x,y,q,d)=>[x-sin(q)*d,y+cos(q)*d];
  const l0=n(s[0],s[1],a,A[0]+o[0]),lm=n(s[2],s[3],am,A[2]+o[2]),l1=n(s[4],s[5],b,A[1]+o[1]),r1=n(s[4],s[5],b,-A[1]+o[1]),rm=n(s[2],s[3],am,-A[2]+o[2]),r0=n(s[0],s[1],a,-A[0]+o[0]);
  p.moveTo(...l0);p.quadraticCurveTo(...lm,...l1);p.lineTo(...r1);p.quadraticCurveTo(...rm,...r0);p.closePath();if(k===1){p.moveTo(s[4]+s[7],s[5]);p.arc(s[4],s[5],s[7],TAU,0,true)}};
const wood=(A,S,c)=>{S=[...S].sort((a,b)=>a[6]-b[6]);const d=A.fill(c[0]);for(const s of S){limb(d,s);A.see(s[4],s[5],s[7]);A.see(s[0],s[1],s[6])}
  const m=A.fill(c[1]);for(const s of S)limb(m,s,.62,.3);const h=A.fill(c[2],.75);for(const s of S)if(s[6]>1.1)limb(h,s,.2,.52);
  const t=A.line(c[0],.55,.55);for(const s of S)if(s[6]>3.2)for(let i=0,n=round(hypot(s[4]-s[0],s[5]-s[1])/5);i<n;i++){const u=(i+hash(i,round(s[0]*9)))/n,q=qp(s,cl(u)),a=qa(s,u),w=lerp(s[6],s[7],u),o=(hash(i,77)-.5)*1.3*w;const x=q[0]-sin(a)*o,y=q[1]+cos(a)*o,l=3+hash(i,5)*4;t.moveTo(x,y);t.quadraticCurveTo(x+cos(a)*l*.5+.6,y+sin(a)*l*.5,x+cos(a)*l,y+sin(a)*l)}};
/* هيكل متفرع. id ثابت لكل غصن، و D عمق كسري فيكبر الغصن الأخير تدريجي */
const grow=(o,D)=>{const S=[],T=[],B=[];const go=(id,x,y,a,l,w,lev,grp)=>{const rem=D-lev;if(rem<=0)return;const h=k=>hash(id,k+o.seed*31),f=min(1,rem),L=l*f*(.86+.28*h(1)),bend=(h(2)-.5)*2*o.wob*L,
    x1=x+cos(a)*L,y1=y+sin(a)*L,s=[x,y,(x+x1)/2-sin(a)*bend,(y+y1)/2+cos(a)*bend,x1,y1,w,w*(rem<1?.3:o.tap)];s.id=id;s.lev=lev;S.push(s);B.push([id,lev,s]);
    const end=qa(s,1);if(rem<=1){T.push({x:x1,y:y1,a:end,g:grp,lev});return}
    const n=o.kids[min(lev,o.kids.length-1)],sp=o.spread[min(lev,o.spread.length-1)];for(let i=0;i<n;i++){const u=n===1?0:i/(n-1)*2-1,side=o.side&&i&&i<n-1&&lev>0;let na=end+u*sp+(h(10+i)-.5)*o.jit;na+=o.up*(PI/2-na);na=cl(na,.12,PI-.12);
      const nid=(id*7+i+1)%1000003,q=side?qp(s,.6+.25*h(20+i)):[x1,y1];go(nid,q[0],q[1],na,l*o.shr*(1-abs(u)*(o.edge||0)),w*o.tap*(n>2?.74:.82),lev+1,lev<(o.grp||1)?nid:grp)}
    if(o.mid&&lev>=1)for(let i=0;i<o.mid;i++){const q=qp(s,.5+.45*h(30+i));T.push({x:q[0],y:q[1],a:end+(h(40+i)-.5)*2.4,g:grp,lev})}};
  o.stems.forEach((s,i)=>go(i+1,s.x||0,0,s.a,s.l,s.w,0,i+1));return{S,T}};
/* نلبّس الهيكل على العرض والارتفاع المطلوبين */
const fitTo=(K,W,H,sink=0)=>{let x0=1e9,x1=-1e9,y1=1;for(const t of K.T){x0=min(x0,t.x);x1=max(x1,t.x);y1=max(y1,t.y)}const sy=H/y1,sx=W/max(1,x1-x0),ox=0;for(const s of K.S){for(const i of[0,2,4])s[i]=s[i]*sx-ox;for(const i of[1,3,5])s[i]*=sy}for(const t of K.T){t.x*=sx;t.y*=sy}const mx=(x0+x1)/2*sx*.8,sh=y=>mx*cl(y/(H*.75))**1.2;for(const s of K.S)for(const i of[0,2,4])s[i]-=sh(s[i+1]);for(const t of K.T)t.x-=sh(t.y);for(const s of K.S)if(!s[1])s[1]=-5;return K};
const byGroup=T=>{const m=new Map();for(const t of T){let q=m.get(t.g);if(!q)m.set(t.g,q=[]);q.push(t)}return[...m.values()].map(t=>{const x=t.reduce((a,q)=>a+q.x,0)/t.length,y=t.reduce((a,q)=>a+q.y,0)/t.length;return{t,x,y,r:max(6,...t.map(q=>hypot(q.x-x,q.y-y)))}}).sort((a,b)=>b.y-a.y)};
/* كتل الأوراق: كل كتلة من الغامق للفاتح، والكتل من فوق لتحت، فيطلع لها حجم */
const crown=(A,R,T,o)=>{const Gs=byGroup(T),N=T.length,top=max(...T.map(t=>t.y)),bot=min(...T.map(t=>t.y)),mid=(max(...T.map(t=>t.x))+min(...T.map(t=>t.x)))/2,span=max(10,...T.map(t=>abs(t.x-mid)));
  for(const G of Gs){const P=o.c.map(c=>null),put=k=>P[k]||(P[k]=new Path2D()),n=max(1,round(o.n*G.t.length/N));
    for(let i=0;i<n;i++){const t=G.t[floor(R()*G.t.length)],q=R()*TAU,d=sqrt(R())*o.r,x=t.x+cos(q)*d,y=t.y+sin(q)*d*(o.flat||.85);
      const v=.5+.30*(y-G.y)/(G.r+o.r)+.24*((y-bot)/(top-bot+1)-.5)-.13*(x-G.x)/(G.r+o.r)-.10*(x-mid)/span+(R()-.5)*.34,k=cl(floor(v*o.c.length),0,o.c.length-1);
      o.leaf(put(k),x,y,o.dir?o.dir(R,t,x-t.x,y-t.y):R()*TAU,R);A.see(x,y,o.l*.8)}
    P.forEach((p,k)=>{if(p)A.o.push([0,o.c[k],p,1])});o.after&&o.after(G)}};
const Bk={sidr:['#4a3626','#6e523a','#a07d58'],ghaf:['#54432f','#7b6448','#ab9068'],talh:['#5a3b25','#855a38','#b98a5c'],zayt:['#4d483c','#7a7260','#aba48c'],romman:['#59412c','#846344','#b48f66'],loz:['#3a2a2c','#5c4545','#8c6f6b'],arar:['#4b3527','#745540','#a3805f'],ward:['#3f4d2a','#5f7440','#8fa663'],palm:['#523a25','#7f5d3a','#b08a58']};
const stemLeaves=(A,R,s,n,l,w,c,o={})=>{n=round(n*(1+.05*max(0,A.b[3]-95)*.4)); /* أوراق على ساق الشتلة: كبيرة وواضحة، وفيها عرق */
  const P=c.map(()=>new Path2D()),V=new Path2D();for(let i=0;i<n;i++){const t=lerp(o.from??.22,1,(i+.5)/n),q=qp(s,t),a=qa(s,t),sd=i%2?1:-1,aa=a+sd*lerp(o.open??1.15,.35,t**3)+(R()-.5)*.25,L=l*(o.size?o.size(t):lerp(1.05,.8,t)),k=cl(floor((.35+.45*t+(sd<0?.18:-.05)+(R()-.5)*.25)*c.length),0,c.length-1);
    leaf(P[k],q[0],q[1],aa,L,w*L/l,o.m||.42);V.moveTo(q[0],q[1]);V.lineTo(q[0]+cos(aa)*L*.82,q[1]+sin(aa)*L*.82);A.see(q[0]+cos(aa)*L,q[1]+sin(aa)*L,1)}
  P.forEach((p,k)=>A.o.push([0,c[k],p,1]));A.o.push([1,o.vein||'rgba(255,255,230,.28)',V,1,.5])};

/* ============ الأنواع ============ */
const Kinds={};
/* النخلة: من فسيلة سعفها طالع من الأرض، ثم ترتفع بجذع مكرّب وعذوق تمر */
Kinds.palm=(A,g,R)=>{const H=275*lerp(.40,1,g),th=H*lerp(.02,.60,cl((g-.08)/.92)**.85),w=lerp(9,10.5,g),lean=lerp(0,9,g),C=['#254a35','#3a6b45','#5a8f50','#84b35f','#b2d07a'],cx=lean,cy=th+w*.5;
  const n=round(lerp(9,30,g)),FL=(H-th)*lerp(1.0,1.0,g)*1.02,fr=[];
  for(let i=0;i<n;i++){const u=n<2?0:i/(n-1)*2-1,j=hash(i,3)-.5,low=abs(u);fr.push({a:PI/2-u*lerp(.88,2.02,cl(g*1.25))+j*.12,l:FL*lerp(1,.86,low)*(.92+.14*hash(i,9)),k:cl(1.05-low*1.0+(hash(i,4)-.5)*.35),i})}
  fr.sort((a,b)=>a.k-b.k);
  if(th>8){const seg=[0,0,lean*.15,th*.55,lean,th,w*1.06,w*.86],d=A.fill('#4a3421');limb(d,seg);A.see(0,0,w*1.3);A.see(lean,th,w);const rows=max(2,round(th/7.4));
    for(let r=0;r<rows;r++){const t=(r+.2)/rows,q=qp(seg,t),ww=lerp(seg[6],seg[7],t),cols=4;for(let c=0;c<cols;c++){const x=q[0]+((c+(r%2?.5:0))/(cols-.5)*2-1)*ww*.92,sh=(c+(r%2?.5:0))/(cols-.5),p=A.fill(sh<.3?'#b8915c':sh<.62?'#94703f':'#6d4e2c');p.moveTo(x-ww*.33,q[1]);p.lineTo(x-ww*.1,q[1]+7.8);p.lineTo(x+ww*.16,q[1]+7.4);p.lineTo(x+ww*.33,q[1]);p.quadraticCurveTo(x,q[1]-3.4,x-ww*.33,q[1])}}}
  else{const b=A.fill('#6b4c2b');b.moveTo(-w*1.25,0);b.quadraticCurveTo(-w*1.3,w*1.5,cx-w*.3,cy+w*1.0);b.lineTo(cx+w*.3,cy+w*1.0);b.quadraticCurveTo(w*1.3,w*1.5,w*1.25,0);const e=A.line('#a98352',1);for(let i=-3;i<4;i++){e.moveTo(i*w*.32,0);e.quadraticCurveTo(i*w*.36,w*.9,cx+i*w*.1,cy+w*.9)}}
  const frond=f=>{const L=f.l,dr=cos(f.a),x1=cx+cos(f.a)*L*.98,up=sin(f.a),y1=cy+up*L*.86-abs(dr)*L*lerp(.20,.42,g),s=[cx+dr*w*.35,cy+up*3,cx+cos(f.a)*L*.52,cy+up*L*.62+abs(dr)*L*.26,x1,y1];f.s=s;
    const c0=cl(floor(f.k*4.99),0,4),lo=C[max(0,c0-1)],hi=C[c0],a1=A.fill(lo),a2=A.fill(hi),m=round(lerp(17,30,g)),lw=lerp(2.7,2.0,g);
    for(let i=0;i<m;i++){const t=.13+.87*i/(m-1),q=qp(s,t),a=qa(s,t),z=sin(PI*(.12+.80*t))**.8*L*lerp(.36,.27,g),op=lerp(1.0,.42,t),dn=-.16*abs(cos(a));for(const sd of[1,-1]){const aa=a+sd*op,ax=aa+(cos(aa)>0?dn:-dn);leaf(sd*cos(a)>0?a2:a1,q[0],q[1],ax,z*(.93+.14*hash(i,f.i)),lw,.35);A.see(q[0]+cos(ax)*z,q[1]+sin(ax)*z)}}
    const r=A.line(c0>2?'#d4dc97':'#9db06b',lerp(1.7,1.4,g));r.moveTo(s[0],s[1]);r.quadraticCurveTo(s[2],s[3],s[4],s[5])};
  const back=fr.filter(f=>f.k<.42),front=fr.filter(f=>f.k>=.42);
  {const c=A.fill(C[1]);dot(c,cx,cy+w*1.0,w*1.25,w*1.5)}
  back.forEach(frond);
  if(g>.3){const m=cl((g-.3)/.45),n=round(lerp(1,4,m)),pos=[-1,1,-.38,.45].slice(0,max(2,n));pos.forEach((u,i)=>{const bx=cx+u*H*.105,by=cy-H*lerp(.055,.085,i%2),p=A.line('#d89a3c',2.1);p.moveTo(cx+u*3,cy+5);p.quadraticCurveTo(bx+u*4,cy+H*.045,bx,by);const cs=['#7c3b14','#a9561c','#cf7d2a','#eaa84a'],k=round(lerp(14,38,m));for(let c=0;c<4;c++){const q=A.fill(cs[c]);for(let j=c;j<k;j+=4){const a=hash(j,i+3)*TAU,r=sqrt(hash(j,i+7))*H*.038,x=bx+cos(a)*r*.82-c*.5+1,y=by-H*.034+sin(a)*r*1.35+c*.8;dot(q,x,y,2.5,3)}}})}
  front.forEach(frond);{const c=A.fill(C[2]);for(let i=-3;i<4;i++)leaf(c,cx+i*1.6,cy-2,PI/2-i*.2,w*2.7,2.6,.5)}
  const lf=fr.filter(f=>cos(f.a)<-.3&&cos(f.a)>-.72).sort((a,b)=>b.l-a.l)[0];
  return g<.3?{b:[qp(lf.s,.52),qp(lf.s,.86)]}:{t:[lerp(0,lean,.62),th*.8,w*.93]}};
const skT=(o,g)=>grow({seed:1,wob:.12,tap:.72,kids:[2,2,3],spread:[.5],jit:.25,up:.08,shr:.8,mid:0,grp:2,...o},g);
/* السدر: ساق متعرج، أوراق بيضاوية لامعة ونبق أصفر */
Kinds.sidr=(A,g,R)=>{const H=252*lerp(.40,1,g),C=['#1f4429','#31633a','#4c8545','#77a853','#aacb6c'],nb=(p,q,x,y,r)=>{dot(p,x,y,r);dot(q,x-r*.3,y+r*.32,r*.34)};
  if(g<.3){const k=g/.3,s=[0,0,-7,H*.5,3,H*.86,3.1,1.5],S=[s],br=[[.3,-1.0,.40],[.46,.95,.38],[.64,-.8,.30],[.78,.75,.24]].slice(0,k<.4?3:4).map(([t,a,l])=>{const q=qp(s,t),aa=PI/2+a*-1,L=l*H;return[q[0],q[1],q[0]+cos(aa)*L*.5,q[1]+sin(aa)*L*.42,q[0]+cos(aa)*L,q[1]+sin(aa)*L*1.05,1.9,.8]});
    wood(A,[...S,...br],Bk.sidr);for(const b of br)stemLeaves(A,R,b,8,17,5.6,C.slice(1),{from:.3});stemLeaves(A,R,s,11,18,6,C.slice(1),{from:.36});
    const f=A.fill('#c98a2b'),f2=A.fill('#f6d98a');br.forEach((b,i)=>{for(const t of[.5,.8]){const q=qp(b,t);nb(f,f2,q[0]+1,q[1]-5.5,3.3)}});return{b:[qp(br[2],.4),qp(br[2],.92)],r:1.2}}
  const D=lerp(2.7,5.0,cl((g-.25)/.75)),K=fitTo(skT({seed:4,stems:[{a:PI/2+.03,l:60,w:lerp(3.8,10,g)}],spread:[.72,.62,.55],kids:[3,3,2,3],wob:.2,up:.06,shr:.74,side:1,mid:1,jit:.32},D),H*lerp(.78,.78,g),H*.93);
  wood(A,K.S,Bk.sidr);const l=lerp(14,9.6,g),r=lerp(17,17,g);crown(A,R,K.T,{c:C,n:lerp(230,2300,g**1.1),r,l,flat:.8,leaf:(p,x,y,a)=>leaf(p,x,y,a,l,l*.36)});
  const f=A.fill('#b9771f'),f1=A.fill('#e0a640'),f2=A.fill('#fbe3a0');for(let i=0,n=round(lerp(9,60,g));i<n;i++){const t=K.T[floor(R()*K.T.length)],x=t.x+(R()-.5)*r*1.6,y=t.y-R()*r*.8;dot(f,x,y,2.9);dot(f1,x-.4,y+.4,2.2);dot(f2,x-1,y+1,.8)}
  return{S:K.S}};
/* الغاف: أغصان متهدلة وأوراق ريشية رمادية خضراء */
Kinds.ghaf=(A,g,R)=>{const H=250*lerp(.40,1,g),C=['#2c4c42','#456b5b','#668b74','#8fae90','#bccfae'];
  const strand=(x,y,dir,L,k)=>{const s=[x,y,x+dir*L*.34,y+L*.02,x+dir*L*.46,y-L],a=buck(k),n=round(L/3.1),lf=lerp(8.5,5.2,g);lines(k).moveTo(x,y);lines(k).quadraticCurveTo(s[2],s[3],s[4],s[5]);for(let i=2;i<=n;i++){const t=i/n,q=qp(s,t),q1=qa(s,t),l=lf*(1-.4*t);for(const d of[1,-1])leaf(a,q[0],q[1],q1+d*.95,l,1.25,.5)}A.see(s[4]+dir*3,s[5]-2,4)};
  let P,Ln;const flush=()=>{if(P)C.forEach((c,k)=>{Ln[k]&&A.o.push([1,C[max(0,k-1)],Ln[k],1,.7]);P[k]&&A.o.push([0,c,P[k],1])});P=[];Ln=[]},buck=k=>P[k]||(P[k]=new Path2D()),lines=k=>Ln[k]||(Ln[k]=new Path2D());flush();
  if(g<.3){const s=[0,0,6,H*.55,-4,H*.93,3,1],br=[[.34,1,.46],[.42,-1,.48],[.6,1,.40],[.68,-1,.38],[.86,1,.22]].map(([t,d,l])=>{const q=qp(s,t),L=l*H;return[q[0],q[1],q[0]+d*L*.45,q[1]+L*.42,q[0]+d*L*.86,q[1]+L*.16,1.7,.6]});wood(A,[s,...br],Bk.ghaf);
    for(const b of[...br,s])for(let i=0,n=b===s?5:7;i<n;i++){const t=lerp(b===s?.75:.28,1,i/(n-1)),q=qp(b,t),d=b===s?(i%2?1:-1):b[4]>b[0]?1:-1;strand(q[0],q[1],d*(.5+R()*.6)*(R()<.2?-1:1),H*lerp(.15,.24,R()),cl(floor(1+t*2.4+R()*1.4),0,4))}flush();const b=br[1];return{b:[qp(b,.45),qp(b,.9)]}}
  const D=lerp(2.7,4.8,cl((g-.25)/.75)),K=fitTo(skT({seed:9,stems:[{a:PI/2-.04,l:62,w:lerp(3.6,9.6,g)}],spread:[.66,.6,.55],kids:[3,2,3],wob:.2,up:.10,shr:.76,side:1,mid:2,jit:.3},D),H*lerp(.70,.74,g),H*.95);wood(A,K.S,Bk.ghaf);
  const Gs=byGroup(K.T),per=lerp(5,5.2,g);for(const G of Gs){const L=[];for(const t of G.t)for(let i=0;i<per;i++){const d=(t.x>0?1:-1)*(R()<.24?-1:1)*(.35+R()*.7),x=t.x+(R()-.5)*10,y=t.y+(R()-.4)*9,l=lerp(22,34,R())*lerp(.95,1.1,g);L.push([x,y,d,l,cl(floor((.42+.34*(y-G.y)/(G.r+8)+.32*(y/H-.7)+(R()-.5)*.44)*5),0,4)])}for(const q of L)strand(...q);flush()}
  return{S:K.S}};
/* الطلح: مظلّة مسطحة، شوك أبيض وزهر أصفر كروي */
Kinds.talh=(A,g,R)=>{const H=238*lerp(.40,1,g),C=['#33491f','#526b2b','#77903a','#a0b550','#c9d67c'],W=lerp(82,212,g**.9),np=g<.15?3:g<.3?4:g<.6?6:g<.85?8:10,pads=[];
  for(let i=0;i<np;i++){const u=np===1?0:i/(np-1)*2-1,j=hash(i,21)-.5;pads.push({x:u*W*.36+j*6,y:H*(.93-.17*u*u-.07*(i%2)+j*.05),rx:W*lerp(.27,.15,cl(np/9))*(1.05-.2*abs(u)),ry:H*lerp(.060,.055,g)})}
  const ns=g<.15?1:g<.45?2:3,S=[],forks=[],w=lerp(3,6.4,g),th=new Path2D(),thorn=s=>{const n=round(hypot(s[4]-s[0],s[5]-s[1])/lerp(11,24,g));for(let i=1;i<n;i++){const q=qp(s,i/n),a=qa(s,i/n);if(lerp(s[6],s[7],i/n)>lerp(2.4,2.1,g))continue;for(const d of[1,-1]){th.moveTo(q[0],q[1]);th.lineTo(q[0]+cos(a+d*1.05)*lerp(4.4,3.6,g),q[1]+sin(a+d*1.05)*lerp(4.4,3.6,g))}}};
  for(let i=0;i<ns;i++){const u=ns===1?0:i/(ns-1)*2-1,x=u*W*.13,y=H*lerp(.44,.40,abs(u)),s=[u*w*.7,0,u*W*.035,y*.62,x,y,w,w*.62];S.push(s);forks.push([x,y,u])}
  pads.sort((a,b)=>a.x-b.x).forEach((p,i)=>{const f=forks.reduce((a,b)=>abs(b[0]*2.3-p.x)<abs(a[0]*2.3-p.x)?b:a),mx=lerp(f[0],p.x,.58),my=lerp(f[1],p.y,.55)-H*.02,b=[f[0],f[1],lerp(f[0],mx,.62),lerp(f[1],my,.3),mx,my,w*.56,w*.34];S.push(b);p.b=b;for(let k=0;k<4;k++){const v=k/3*2-1,q=k%3?[mx,my]:qp(b,.75);S.push([q[0],q[1],lerp(q[0],p.x+v*p.rx*.7,.45),lerp(q[1],p.y,.62),p.x+v*p.rx*.72,p.y-p.ry*.2,w*.3,.7])}});
  wood(A,S,Bk.talh);for(const s of S)thorn(s);A.o.push([1,'#efe6cf',th,.85,.65]);
  const l=lerp(6.4,4.4,g);pads.sort((a,b)=>b.y-a.y);for(const p of pads){const n=round(p.rx*p.ry*lerp(.62,1.25,g)),P=C.map(()=>new Path2D()),m=A.fill(C[0],.7);dot(m,p.x,p.y-p.ry*.1,p.rx*.86,p.ry*.55);for(let i=0;i<n;i++){const a=R()*TAU,r=sqrt(R()),e=1+.16*sin(a*5+p.x),x=p.x+cos(a)*r*p.rx*e,yy=sin(a)*r,y=p.y+(yy>0?yy*p.ry*1.15:yy*p.ry*.62)+p.ry*.12*sin(x*.3),k=cl(floor((.5+.42*yy+(R()-.5)*.36-.08*cos(a))*5),0,4),q=R()*TAU;for(const d of[-1.6,-.5,.5,1.6])leaf(P[k],x+cos(q)*d*1.5,y+sin(q)*d*1.1,q+PI/2+(d>0?-.35:.35),l,1.05,.5);A.see(x,y,l)}P.forEach((q,k)=>A.o.push([0,C[k],q,1]));
    const f=A.fill('#d9a320'),f1=A.fill('#f7d34e'),f2=A.fill('#fff0a8');for(let i=0,c=round(lerp(3,6,g));i<c;i++){const x=p.x+(R()-.5)*1.7*p.rx,y=p.y+(R()*.9-.1)*p.ry*(1-abs(x-p.x)/p.rx*.6),r=lerp(3.5,2.7,g);dot(f,x,y,r);dot(f1,x-.4,y+.4,r*.74);dot(f2,x-r*.3,y+r*.35,r*.3)}}
  const b=pads.sort((a,b)=>a.x-b.x)[0].b;return g<.15?{b:[qp(b,.55),[pads[0].x-pads[0].rx*.35,pads[0].y-pads[0].ry*.55]],soft:1}:{S,ends:1}};
/* الزيتون: جذع ملتوي سميك وأوراق رمحية فضية */
Kinds.zayt=(A,g,R)=>{const H=228*lerp(.42,1,g),C=['#38493a','#566a52','#7a8e70','#a5b497','#d3dcc5'],ol=(x,y,r,k)=>{const c=[['#23202f','#4a4560'],['#3f5a2b','#8fac58']][k];dot(A.fill(c[0]),x,y,r*.82,r*1.12);dot(A.fill(c[1]),x-r*.28,y+r*.4,r*.24,r*.36)};
  if(g<.3){const s=[0,0,4,H*.5,-2,H*.9,3.2,1.2],br=[[.26,-.85,.46],[.36,.85,.44],[.56,-.62,.34],[.64,.65,.32]].map(([t,a,l])=>{const q=qp(s,t),aa=PI/2-a,L=l*H;return[q[0],q[1],q[0]+cos(aa)*L*.55,q[1]+sin(aa)*L*.36,q[0]+cos(aa)*L,q[1]+sin(aa)*L,1.8,.7]});wood(A,[s,...br],Bk.zayt);
    for(const b of[...br,s])stemLeaves(A,R,b,b===s?17:14,19,3.0,C.slice(1),{from:b===s?.42:.2,open:.85,m:.5});br.forEach((b,i)=>{for(const t of[.42,.72]){const q=qp(b,t);ol(q[0]+(i%2?2:-2),q[1]-5.6,3.6,(i+(t>.5))%2)}});return{b:[qp(br[2],.36),qp(br[2],.92)],r:1.2}}
  const D=lerp(2.6,4.7,cl((g-.25)/.75)),w=lerp(5,17,g),K=fitTo(skT({seed:12,stems:[{a:PI/2+.06,l:lerp(46,40,g),w}],spread:[.86,.6,.55],kids:[3,3,3],wob:.34,up:.05,shr:.86,side:1,mid:1,jit:.4,tap:.62},D),H*lerp(.80,.80,g),H*.93);
  wood(A,K.S,Bk.zayt);const t0=K.S[0],h=t0[5];{const p=A.fill(Bk.zayt[0]),q=A.fill(Bk.zayt[1]),z=A.line(Bk.zayt[0],lerp(.9,1.7,g),.8),e=A.line(Bk.zayt[2],lerp(.6,1.1,g),.6);const ox=qp(t0,.42)[0];for(const d of[-1,1]){p.moveTo(d*w*1.75,0);p.quadraticCurveTo(d*w*.9,h*.12,ox+d*w*.80,h*.42);p.lineTo(ox,h*.42);p.lineTo(0,0);q.moveTo(d*w*1.3,0);q.quadraticCurveTo(d*w*.7,h*.12,ox+d*w*.5,h*.42);q.lineTo(ox,h*.42);q.lineTo(0,0)}
    for(let i=0;i<6;i++){const x=(i/5*2-1)*w*.92,x2=qp(t0,.9)[0]+(1-i/5*2)*w*.42;for(const[l,o]of[[z,0],[e,1.3]]){l.moveTo(x+o,1);l.bezierCurveTo(x*.4+o,h*.32,x2+o+(i%2?5:-5)*g,h*.55,x2+o,h*.95)}}const k=A.fill(Bk.zayt[0]);if(g>.45)dot(k,w*.12,h*.5,w*.15,w*.28,.2);A.see(0,0,w*1.75)}
  const l=lerp(15,11.5,g),r=17;crown(A,R,K.T,{c:C,n:lerp(330,2700,g**1.1),r,l,flat:.85,dir:(R,t)=>t.a+(R()-.5)*2.6,leaf:(p,x,y,a)=>leaf(p,x,y,a,l,l*.15,.5)});
  for(let i=0,n=round(lerp(10,54,g));i<n;i++){const t=K.T[floor(R()*K.T.length)];ol(t.x+(R()-.5)*r*1.7,t.y+(R()-.6)*r*1.2,lerp(3.4,3,g),R()<.6?0:1)}return{S:K.S}};
const pom=(A,x,y,r)=>{const a=A.fill('#7d1c1f'),b=A.fill('#b5302b'),c=A.fill('#dd5a43'),e=A.fill('#ffc3a6',.8),k=A.fill('#8f2623');k.moveTo(x-r*.36,y-r*.82);for(let i=0;i<5;i++){const u=i/4*2-1;k.lineTo(x+u*r*.52,y-r*(1.55+(i%2?-.28:0)))}k.lineTo(x+r*.36,y-r*.82);dot(a,x,y,r,r*.95);dot(b,x-r*.09,y+r*.09,r*.86,r*.82);dot(c,x-r*.26,y+r*.24,r*.5,r*.46);dot(e,x-r*.4,y+r*.42,r*.15,r*.2,.7);A.see(x,y-r*.6,r*1.1)};
const pfl=(A,x,y,r,a)=>{const c=A.fill('#a92a1c'),p=A.fill('#e8512c'),q=A.fill('#ff8a55'),y2=A.fill('#ffd772');leaf(c,x,y,a,r*1.2,r*.8,.7);for(const d of[-.8,-.3,.3,.8])leaf(p,x+cos(a)*r*.5,y+sin(a)*r*.5,a+d,r*1.35,r*.62,.65);leaf(q,x+cos(a)*r*.6,y+sin(a)*r*.6,a+.15,r,r*.4,.6);dot(y2,x+cos(a)*r*1.05,y+sin(a)*r*1.05,r*.26)};
/* الرمان: شجيرة متعددة السيقان، ثمر أحمر بتاج وزهر برتقالي */
Kinds.romman=(A,g,R)=>{const H=226*lerp(.42,1,g),C=['#234a28','#386c36','#579046','#84b258','#b7d37a'],gl=(p,x,y,a,l)=>leaf(p,x,y,a,l,l*.22,.5);
  if(g<.3){const br=[[-.62,.80],[.02,.97],[.6,.76]].map(([a,l],i)=>{const aa=PI/2-a*.72,L=l*H;return[i-1,0,cos(aa)*L*.18+(i-1),sin(aa)*L*.58,cos(aa)*L*.92,sin(aa)*L*.95,2.6,.9]});wood(A,br,Bk.romman);br.forEach((b,i)=>stemLeaves(A,R,b,17,16,3.7,C.slice(1),{from:.24,open:.95,m:.5}));
    const q=qp(br[2],.88);const st=A.line(Bk.romman[1],1.2);st.moveTo(q[0],q[1]);st.quadraticCurveTo(q[0]+7,q[1]+2,q[0]+8,q[1]-6);pom(A,q[0]+8,q[1]-14,9.2);const e=qp(br[1],1);pfl(A,e[0],e[1],5.6,PI/2+.2);const e0=qp(br[0],1);pfl(A,e0[0],e0[1],5,PI/2+.7);return{b:[qp(br[0],.72),qp(br[0],.98)],r:1.2}}
  const D=lerp(2.5,4.5,cl((g-.25)/.75)),ns=g<.4?3:g<.75?4:5,stems=[...Array(ns)].map((_,i)=>{const u=i/(ns-1)*2-1;return{x:u*3.4*lerp(.8,1.8,g),a:PI/2-u*.62,l:52,w:lerp(3,5.6,g)*(1-.2*abs(u))}}),K=fitTo(skT({seed:21,stems,spread:[.42,.52,.5],kids:[2,3,2],wob:.16,up:.03,shr:.72,side:1,mid:1,jit:.3},D),H*lerp(.86,.84,g),H*.92);
  wood(A,K.S,Bk.romman);const l=lerp(13.5,10.5,g),r=16;crown(A,R,K.T,{c:C,n:lerp(330,2500,g**1.1),r,l,leaf:(p,x,y,a)=>gl(p,x,y,a,l)});
  const T=[...K.T].sort((a,b)=>a.x-b.x),n=round(lerp(3,15,g));for(let i=0;i<n;i++){const t=T[floor((i+.5+(R()-.5)*.6)/n*T.length)];pom(A,t.x+(R()-.5)*8,t.y-lerp(3,12,R()),lerp(8.4,7.8,g)*(.86+.28*R()))}for(let i=0,m=round(lerp(4,16,g));i<m;i++){const t=T[floor(R()*T.length)];pfl(A,t.x+(R()-.5)*20,t.y+R()*12,lerp(4.4,4,g),PI/2+(R()-.5)*1.8)}return{S:K.S}};
/* اللوز: خشب غامق وزهر وردي يغطيه */
const blossom=(P,x,y,r,a,k)=>{for(let i=0;i<5;i++){const q=a+i*TAU/5;dot(P[k],x+cos(q)*r*.56,y+sin(q)*r*.56,r*.5,r*.42,q)}dot(P[5],x,y,r*.27);dot(P[6],x+r*.05,y+r*.05,r*.12)};
Kinds.loz=(A,g,R)=>{const H=246*lerp(.41,1,g),C=['#c26f88','#dc93a6','#efb6c1','#f9d5d9','#fff1ef'],F=[...C,'#a8345a','#ffe08a'];
  if(g<.3){const s=[0,0,-4,H*.5,3,H*.95,3,1],br=[[.3,.62,.52],[.38,-.6,.52],[.58,.5,.36],[.66,-.5,.34]].map(([t,a,l])=>{const q=qp(s,t),aa=PI/2-a,L=l*H;return[q[0],q[1],q[0]+cos(aa)*L*.62,q[1]+sin(aa)*L*.4,q[0]+cos(aa)*L,q[1]+sin(aa)*L,1.9,.8]});wood(A,[s,...br],Bk.loz);
    const P=F.map(()=>new Path2D()),lv=A.fill('#7fa251'),bd=A.fill('#b04a6c');for(const b of[...br,s])for(let i=0,n=b===s?9:7;i<n;i++){const t=lerp(b===s?.42:.2,1,i/(n-1)),q=qp(b,t),d=i%2?1:-1,a=qa(b,t),x=q[0]-sin(a)*d*3.4,y=q[1]+cos(a)*d*3.4;if(i%4===3)leaf(lv,q[0],q[1],a+d*.7,10,2.6);if(i%5===2){dot(bd,x,y,2.2,3,a);A.see(x,y,3)}else{blossom(P,x,y,lerp(7.6,6.4,t),R()*TAU,cl(floor(2+R()*3),2,4));A.see(x,y,7.6)}}P.forEach((p,k)=>A.o.push([0,F[k],p,1]));return{b:[qp(br[1],.42),qp(br[1],.86)]}}
  const D=lerp(2.7,4.9,cl((g-.25)/.75)),K=fitTo(skT({seed:33,stems:[{a:PI/2-.03,l:54,w:lerp(3.8,9.4,g)}],spread:[.56,.52,.5],kids:[3,2,3],wob:.15,up:.10,shr:.8,side:1,mid:1,jit:.28},D),H*lerp(.76,.78,g),H*.95);wood(A,K.S,Bk.loz);
  const Gs=byGroup(K.T),top=H*.97,N=lerp(110,900,g**1.1),r=16.5,sz=lerp(6.4,4.9,g);const lv=A.fill('#8aa65a');for(const t of K.T)if(R()<.4)leaf(lv,t.x,t.y,R()*TAU,9,2.4);
  {const m=A.fill('#b9667f',.32);for(const t of K.T)dot(m,t.x,t.y,r*.42,r*.36)}
  for(const G of Gs){const P=F.map(()=>new Path2D()),n=round(N*G.t.length/K.T.length);for(let i=0;i<n;i++){const t=G.t[floor(R()*G.t.length)],q=R()*TAU,d=sqrt(R())*r,x=t.x+cos(q)*d,y=t.y+sin(q)*d*.85,k=cl(floor((.52+.34*(y-G.y)/(G.r+r)+.3*(y/top-.72)-.12*(x-G.x)/(G.r+r)+(R()-.5)*.36)*5),0,4);blossom(P,x,y,sz*(.8+.4*R()),R()*TAU,k);A.see(x,y,sz)}P.forEach((p,k)=>A.o.push([0,F[k],p,1]))}
  const f=A.fill('#f3bcc7');for(let i=0,n=round(lerp(4,16,g));i<n;i++){const x=(R()-.5)*H*.9;leaf(f,x,R()*H*.42+2,R()*TAU,4.6,2)}return{S:K.S}};
/* العرعر: مخروط كثيف من عناقيد حرشفية وتوت أزرق */
Kinds.arar=(A,g,R)=>{const H=272*lerp(.40,1,g),W=lerp(30,64,g**.8),C=['#153a35','#24564b','#3a7462','#5f967c','#94bd9c'],b0=H*lerp(.07,.10,g);const s=[0,0,1,H*.4,0,H*.86,lerp(3,8,g),1];wood(A,[s],Bk.arar);A.see(0,0,8);
  const env=t=>(t<.16?lerp(.72,1,t/.16):(1-(t-.16)/.84)**.72)*(1+.10*sin(t*21+1)+.07*sin(t*47)),m=A.fill(C[0],.92);{m.moveTo(0,H*.95);for(const d of[1,-1])for(let i=0;i<=24;i++){const t=d>0?1-i/24:i/24;m.lineTo(d*W*.72*env(t),b0+t*(H*.93-b0)+(t<.09?9:0))}m.closePath()}
  const n=round(lerp(120,900,g**1.1)),L=[];for(let i=0;i<n;i++){const t=(i/n)**1.18,u=R()*2-1;L.push([t,u,R()])}L.sort((a,b)=>b[0]-a[0]);const row=lerp(16,60,g);let last=-1,P;const fl=()=>{P&&P.forEach((p,k)=>A.o.push([0,C[k],p,1]))};
  for(const[t,u,q]of L){const r=floor(t*row/3);if(r!==last){fl();P=C.map(()=>new Path2D());last=r}const x=u*W*env(t)*.9,y=b0+t*(H*.9-b0)-abs(u)*6,a=PI/2-u*lerp(1.05,.75,t)+(q-.5)*.5,l=lerp(14,12.5,g)*(.8+.4*q),k=cl(floor((.42-.24*u+.12*(t-.5)+(R()-.5)*.52+.05)*5),0,4);for(const[d,z,o]of[[0,1,0],[.42,.72,.25],[-.42,.72,.25],[.7,.5,.1],[-.7,.5,.1]])leaf(P[k],x+cos(a)*l*o,y+sin(a)*l*o,a+d,l*z,l*.115,.55);A.see(x+cos(a)*l,y+sin(a)*l,1)}fl();
  {const p=A.fill(C[3]),q=A.fill(C[4]);for(let i=0;i<7;i++)leaf(i%2?p:q,(i-3)*.7,H*.86,PI/2-(i-3)*.12,H*lerp(.10,.07,g)*(1-.1*abs(i-3)),1.5,.4);A.see(0,H,1)}
  const f=A.fill('#2c4169'),f1=A.fill('#5c7bb0'),f2=A.fill('#b9cdec');for(let i=0,c=round(lerp(9,46,g));i<c;i++){const t=.05+.8*R(),x=(R()*2-1)*W*env(t)*.86,y=b0+t*(H*.86-b0),r=lerp(2.9,2.6,g);dot(f,x,y,r);dot(f1,x-.4,y+.4,r*.72);dot(f2,x-r*.3,y+r*.36,r*.26)}
  const y=H*lerp(.56,.42,g);return{f:[[-W*.42,y],[W*.42,y]]}};
/* الورد الطائفي */
const rose=(A,x,y,r,k=0)=>{const c=[['#8f1f4b','#c13f6d','#e06d92','#f5a3ba','#ffd3dc'],['#a02a5a','#d2557f','#ea85a4','#f9b6c8','#ffe2e7']][k];const o=A.fill(c[0]);for(let i=0;i<6;i++){const a=i*TAU/6+.3;dot(o,x+cos(a)*r*.52,y+sin(a)*r*.48,r*.56,r*.5,a)}for(const[ring,n,d,s]of[[1,5,.46,.5],[2,5,.32,.44],[3,4,.19,.36]]){for(let i=0;i<n;i++){const a=i*TAU/n+ring*.7,p=A.fill(c[min(4,ring+(sin(a)>.1||cos(a)<-.5?1:0))]);dot(p,x+cos(a)*r*d,y+sin(a)*r*d*.95,r*s,r*s*.84,a)}}
  const l=A.line(c[0],max(.5,r*.075),.85);l.moveTo(x+r*.2,y-.02*r);for(let i=0;i<16;i++){const a=i*.52,q=r*(.21-.011*i);l.lineTo(x+cos(a)*q,y+sin(a)*q*.9)}A.see(x,y,r*1.05)};
const rleaf=(P,V,A,x,y,a,l,c)=>{ /* ورقة مركبة: خمس وريقات */const ex=x+cos(a)*l,ey=y+sin(a)*l;V.moveTo(x,y);V.lineTo(ex,ey);const w=l*.42;leaf(P[c],ex,ey,a,w*1.15,w*.42,.42);for(const[t,z]of[[.92,1],[.5,.9]])for(const d of[1,-1])leaf(P[max(0,c-(d<0?1:0))],x+cos(a)*l*t,y+sin(a)*l*t,a+d*1.0,w*z,w*.38*z,.42);A.see(ex+cos(a)*w,ey+sin(a)*w,2)};
Kinds.ward=(A,g,R)=>{const H=222*lerp(.46,1,g),C=['#1f4a2e','#34683c','#528a4a','#80ad5e','#b0cf82'],n=g<.15?3:g<.3?4:g<.55?6:g<.8?8:10,St=[];for(let i=0;i<n;i++){const u=n<2?0:i/(n-1)*2-1,h=hash(i,5),a=PI/2-u*lerp(.40,.56,g)+(h-.5)*.12,L=H*lerp(.95,.74,abs(u))*(i%2?.82:.98);St.push([u*lerp(2,7,g),0,u*lerp(2,7,g)+cos(a)*L*.28,L*.6*sin(a),cos(a)*L*1.05,sin(a)*L-abs(u)*H*.05,lerp(2.5,3.1,g),1.2])}
  wood(A,St,Bk.ward);{const t=A.line('#a35a4a',1);for(const s of St)for(let i=1;i<6;i++){const q=qp(s,i/7),a=qa(s,i/7),d=i%2?1:-1;t.moveTo(q[0],q[1]);t.lineTo(q[0]+cos(a+d*1.7)*4.2,q[1]+sin(a+d*1.7)*4.2)}}
  const lay=(k0,cnt,from)=>{const P=C.map(()=>new Path2D()),V=new Path2D();for(const s of St)for(let i=0;i<cnt;i++){const t=lerp(from,.95,(i+R()*.7)/cnt),q=qp(s,t),a=qa(s,t),d=i%2?1:-1,c=cl(floor(k0+q[1]/H*2.2+(R()-.4)*1.5),0,4);rleaf(P,V,A,q[0],q[1],a+d*(.95+R()*.5),lerp(15,16.5,g)*(.85+.35*R()),c)}A.o.push([1,'#4d7038',V,1,.9]);P.forEach((p,k)=>A.o.push([0,C[k],p,1]))};
  lay(-.2,round(lerp(5,11,g)),.24);lay(.9,round(lerp(3,9,g)),.36);
  const bud=(x,y,a,r)=>{const p=A.fill('#c13f6d'),q=A.fill('#f08bab'),s=A.fill('#5f8c42');leaf(p,x,y,a,r*2.2,r*1.05,.4);leaf(q,x-.4,y+.4,a+.14,r*1.8,r*.5,.4);for(const d of[-.5,.5,0])leaf(s,x-cos(a),y-sin(a),a+d,r*1.35,r*.42,.4);A.see(x+cos(a)*r*2,y+sin(a)*r*2,1)};
  const fl=[];St.forEach((s,i)=>{const e=qp(s,1);if(g<.15?i!==0:hash(i,8)>.16)fl.push([e[0],e[1],lerp(13.5,12.2,g)*(g<.15&&i===2?.78:1)*(.9+.2*hash(i,9)),i%2]);else bud(e[0],e[1],qa(s,1),4.6)});if(g>.25)for(let i=0,m=round(lerp(2,15,g));i<m;i++){const s=St[floor(hash(i,31)*n)],t=lerp(.5,.86,hash(i,32)),q=qp(s,t),x=q[0]+(hash(i,33)-.5)*30,y=q[1]+(hash(i,34)-.3)*14;hash(i,35)<.2?bud(x,y,PI/2+(hash(i,36)-.5),3.8):fl.push([x,y,lerp(8.5,11.4,hash(i,37)),i%2])}
  fl.sort((a,b)=>b[1]-a[1]).forEach(f=>rose(A,...f));const y=H*lerp(.6,.5,g);return g<.15?{b:[qp(St[0],.68),qp(St[0],.97)],r:1.3}:{f:[[-19,y],[19,y]]}};
/* الخزامى: خصلة سنابل بنفسجية */
Kinds.khuz=(A,g,R)=>{const H=225*lerp(.46,1,g),n=round(lerp(7,46,g**1.1)),V=[['#3f3377','#5a4a9c','#7a69bd','#a18fdb','#cdbff0'],['#4a3487','#6a4fae','#8d72cc','#b39ce4','#dccff6']],St=[];
  for(let i=0;i<n;i++){const u=n<2?0:(i+.5)/n*2-1,j=hash(i,2)-.5,a=PI/2-u*lerp(.40,.50,g)+j*.1,L=H*lerp(1,.80,u*u)*(.80+.2*hash(i,3))*(i%3===1?.86:1);St.push({s:[u*lerp(3,9,g),0,u*4+cos(a)*L*.36,L*.62,cos(a)*L*.95,sin(a)*L,1,.6],i,z:hash(i,6)})}St.sort((a,b)=>a.z-b.z);
  const lf=(k,c,m)=>{const p=A.fill(c),v=round(m);for(let i=0;i<v;i++){const u=(i+.5)/v*2-1+(R()-.5)*.1,a=PI/2-u*1.18,l=H*lerp(.30,.46,R())*k;leaf(p,u*lerp(3,10,g),0,a,l,lerp(2.3,2.6,g),.5);A.see(cos(a)*l,sin(a)*l,1)}};lf(1,'#4b6a52',lerp(12,34,g));
  for(const q of St){const s=q.s,p=A.line(q.z<.5?'#5e7c5c':'#83a077',lerp(1.7,1.35,g));p.moveTo(s[0],s[1]);p.quadraticCurveTo(...s.slice(2,6))}lf(.88,'#6c8c6a',lerp(9,26,g));lf(.66,'#94b088',lerp(6,18,g));
  for(const q of St){const s=q.s,c=V[q.i%2],P=c.map(()=>new Path2D()),wh=round(lerp(9,8.5,g)),fr=lerp(.54,.64,g)+.05*hash(q.i,7),big=lerp(4.6,3.9,g);for(let r=0;r<wh;r++){const t=r===0?fr-.10:lerp(fr,1,r/(wh-1)),m=qp(s,t),a=qa(s,t),z=big*lerp(1.1,.55,r/wh);for(const[o,k,w]of[[-1.02,1,1],[1.02,0,1],[-.5,3,.95],[.48,2,.95],[0,3,.9]]){const kk=cl(k+(q.z>.62?1:0)-(q.z<.25?1:0),0,4);leaf(P[kk],m[0]+sin(a)*o*z*.5*-1,m[1]+cos(a)*o*z*.5,a-o*-.75,z*1.55*w,z*.62,.6)}A.see(m[0],m[1],z*1.4)}P.forEach((p,k)=>A.o.push([0,c[k],p,1]))}
  const y=H*lerp(.60,.55,g);return{f:[[-17,y],[17,y]]}};

/* ============ أول ثلاث مراحل: بادرة بثلاث ورقات وثمرة، ثم ساق أورق، ثم ساق بغصنين ============ */
const blade=(A,x,y,a,l,w,c,o={})=>{ /* ورقة كبيرة: نصّين غامق وفاتح وعرق وعروق جانبية. bend انحناء الورقة */
  const N=12,b=(o.bend??.5)*(cos(a)>=0?-1:1),L=[],M=[],Q=[];let px=x,py=y,q=a-b*.35;for(let i=0;i<=N;i++){const t=i/N,e=sin(PI*t**(o.p||.72))**(o.e||.9)*w*(o.jag&&i%2?.88:1);M.push([px,py]);L.push([px-sin(q)*e,py+cos(q)*e]);Q.push([px+sin(q)*e,py-cos(q)*e]);A.see(px,py,e*.6);q+=b/N;px+=cos(q)*l/N;py+=sin(q)*l/N}
  const up=cos(a)>=0,side=(P,col)=>{const p=A.fill(col);p.moveTo(...M[0]);for(let i=1;i<=N;i++)p.lineTo(...P[i]);for(let i=N;i>=0;i--)p.lineTo(...M[i]);p.closePath()};side(up?Q:L,c[1]);side(up?L:Q,c[2]);
  const v=A.line(c[3],.55,.6),m=A.line(c[3],1.1,.95);for(let i=2;i<N-1;i+=2)for(const P of[L,Q]){const j=min(N,i+2);v.moveTo(...M[i]);v.lineTo(lerp(M[j][0],P[j][0],.82),lerp(M[j][1],P[j][1],.82))}M.forEach((p,i)=>i?m.lineTo(...p):m.moveTo(...p))};
const feather=(A,x,y,a,l,c,o={})=>{ /* ورقة ريشية: وريقات على جانبي عرق منحني */
  const d=cos(a)>=0?1:-1,dr=o.drop??.5,s=[x,y,x+cos(a)*l*.55,y+sin(a)*l*.62+l*.05,x+cos(a)*l,y+sin(a)*l-l*dr*(.25+.75*abs(cos(a)))],n=o.n||9,P=[A.fill(c[1]),A.fill(c[2])];for(let i=0;i<=n;i++){const t=lerp(o.from??.2,1,i/n),q=qp(s,t),b=qa(s,t),z=(o.z||.3)*l*(o.shape?o.shape(t):sin(PI*(.18+.66*t)));if(i===n){leaf(P[1],q[0],q[1],b,z,o.w||2.4,.5);A.see(q[0]+cos(b)*z,q[1]+sin(b)*z,1);continue}for(const k of[1,-1]){const e=b+k*lerp(o.open||1.15,.55,t);leaf(P[k*d>0?1:0],q[0],q[1],e,z,o.w||2.4,.5);A.see(q[0]+cos(e)*z,q[1]+sin(e)*z,1)}}
  const r=A.line(o.rib||c[3],o.rw||1.3);r.moveTo(s[0],s[1]);r.quadraticCurveTo(s[2],s[3],s[4],s[5]);return s};
const SP={
 sidr:{c:['#1f4429','#3a7040','#5e9a4c','#b7d48a'],bk:'sidr',leaf:(A,x,y,a,l,c)=>blade(A,x,y,a,l,l*.27,c),fr:(A,x,y)=>{dot(A.fill('#b9771f'),x,y,5.6);dot(A.fill('#e0a640'),x-.7,y+.7,4.4);dot(A.fill('#fbe3a0'),x-2,y+2,1.4)}},
 ghaf:{c:['#2c4c42','#4a7263','#7a9f85','#c3d6bd'],bk:'ghaf',leaf:(A,x,y,a,l,c)=>feather(A,x,y,a,l*1.08,c,{drop:.75,n:9,z:.24,w:2.2}),fr:(A,x,y)=>{const p=A.fill('#8a5a2c'),q=A.fill('#b98245');for(let i=0;i<5;i++){const t=i/4,u=x+sin(t*1.9)*5,v=y+5-t*21;dot(p,u,v,3.1,3.9);dot(q,u-.6,v+.5,2,2.7)}A.see(x,y-18,4)}},
 talh:{c:['#33491f','#5f7a2f','#8ea645','#d0dc98'],bk:'talh',thorn:1,leaf:(A,x,y,a,l,c)=>{const s=[x,y,x+cos(a)*l*.5,y+sin(a)*l*.55,x+cos(a)*l*.86,y+sin(a)*l*.82-abs(cos(a))*l*.12];for(let i=0;i<4;i++){const t=lerp(.4,1,i/3),q=qp(s,t),b=qa(s,t);for(const k of[1,-1])feather(A,q[0],q[1],b+k*.85,l*.36,c,{drop:.05,n:7,z:.24,w:1.5,from:.12,rw:.7,shape:()=>.9})}const r=A.line(c[3],1.2);r.moveTo(s[0],s[1]);r.quadraticCurveTo(s[2],s[3],s[4],s[5])},fr:(A,x,y)=>{const k=A.line('#fbe27a',1);for(let i=0;i<22;i++){const a=i/22*TAU;k.moveTo(x,y);k.lineTo(x+cos(a)*7.4,y+sin(a)*7.4)}dot(A.fill('#d9a320'),x,y,6);dot(A.fill('#f7d34e'),x-.8,y+.8,4.7);dot(A.fill('#fff0a8'),x-2,y+2,1.6);A.see(x,y,7.4)}},
 zayt:{c:['#38493a','#64795f','#9fb092','#e0e8d2'],bk:'zayt',leaf:(A,x,y,a,l,c)=>blade(A,x,y,a,l*1.06,l*.115,c,{bend:.3,p:.8}),fr:(A,x,y)=>{dot(A.fill('#23202f'),x,y,5,7);dot(A.fill('#3c3752'),x-.8,y+.8,3.6,5.2);dot(A.fill('#8f8ab0'),x-1.8,y+2.6,1.1,1.9)}},
 romman:{c:['#234a28','#3f7a3c','#6caa4c','#cfe39a'],bk:'romman',leaf:(A,x,y,a,l,c)=>blade(A,x,y,a,l,l*.165,c,{bend:.35}),fr:(A,x,y)=>pom(A,x,y-6,10.5)},
 loz:{c:['#3c5a2c','#5d8640','#8db45c','#dbe8b0'],bk:'loz',leaf:(A,x,y,a,l,c)=>blade(A,x,y,a,l,l*.15,c,{jag:1,bend:.4}),up:1,fr:(A,x,y)=>{const C=['#dc93a6','#f6c6cf','#fff1ef'];for(let i=0;i<5;i++){const q=PI/2+i*TAU/5;C.forEach((c,j)=>dot(A.fill(c),x+cos(q)*(6.4+j*.2),y+sin(q)*(6.4+j*.2),[6.2,5.5,3.2][j],[5.2,4.6,2.6][j],q))}const f=A.line('#c8557a',.7),g=A.fill('#ffd66e');for(let i=0;i<9;i++){const q=i*TAU/9;f.moveTo(x,y);f.lineTo(x+cos(q)*4.4,y+sin(q)*4.4);dot(g,x+cos(q)*4.6,y+sin(q)*4.6,.9)}dot(A.fill('#a8345a'),x,y,1.9);A.see(x,y,12)}},
 arar:{c:['#153a35','#2f6555','#5b957d','#a4cbaa'],bk:'arar',leaf:(A,x,y,a,l,c)=>feather(A,x,y,a,l*1.02,c,{drop:.12,n:13,z:.21,w:1.7,open:.75,from:.08,shape:t=>1.05-.55*t}),fr:(A,x,y)=>{dot(A.fill('#2c4169'),x,y,5);dot(A.fill('#5c7bb0'),x-.6,y+.7,3.8);dot(A.fill('#b9cdec'),x-1.7,y+1.9,1.3)}},
 ward:{c:['#1f4a2e','#3a7041','#5f9850','#bcd79a'],bk:'ward',top:1,thorn:.8,leaf:(A,x,y,a,l,c)=>{const e=[x+cos(a)*l*.5,y+sin(a)*l*.5],s=A.line('#5f7440',1.3);s.moveTo(x,y);s.lineTo(...e);for(const k of[1,-1])blade(A,lerp(x,e[0],.8),lerp(y,e[1],.8),a+k*.95,l*.4,l*.12,c,{jag:1,bend:.2});blade(A,e[0],e[1],a,l*.55,l*.17,c,{jag:1,bend:.25})},fr:(A,x,y,i)=>rose(A,x,y,i?11:14.5,0)}};
const plume=(A,x,y,u,l,c,o={})=>{ /* سعفة ناعمة: عرق مقوّس ووريقات متراصة تميل مع الوزن، الوجه المضيء فوق والظل تحت */
  const g=sin(u),s=[x,y,x+g*l*.36,y+l*(.56+.26*abs(g)),x+g*l*.92,y+l*(1-.70*abs(u)**1.5)],d=u>=0?1:-1,n=o.n||24,P=c.map(()=>new Path2D()),bl=(p,X,Y,e,z,w)=>{const ex=X+cos(e)*z,ey=Y+sin(e)*z-z*.20*abs(cos(e)),mx=X+cos(e)*z*.5,my=Y+sin(e)*z*.5+z*.06,nx=-sin(e)*w,ny=cos(e)*w;p.moveTo(X,Y);p.quadraticCurveTo(mx+nx,my+ny,ex,ey);p.quadraticCurveTo(mx-nx,my-ny,X,Y);A.see(ex,ey,.5)};
  for(const k of[-d,d]){for(let i=0;i<=n;i++){const t=lerp(.20,.985,i/n),q=qp(s,t),b=qa(s,t),z=l*.30*sin(PI*lerp(.17,.94,t))**.8,e=b+k*lerp(1.02,.30,t**1.2),lit=k===d?0:1;bl(P[cl(lit*2+(i%3===0?1:0)-(t<.35?0:0),0,3)],q[0],q[1],e,z,l*.030)}}
  const e=qa(s,1),q=qp(s,.97);for(const[k,z]of[[.10,.10],[-.10,.10],[0,.17]])bl(P[k<0?1:2],q[0],q[1],e+k,l*z,l*.02);
  P.forEach((p,k)=>A.o.push([0,c[k],p,1]));const r=A.line('#dbe3a0',o.rw||1.5);r.moveTo(s[0],s[1]);r.quadraticCurveTo(...s.slice(2));return s};
const palmling=(A,s)=>{const H=[0,104,116,128][s],w=[0,6.5,8.5,10.5][s],h=[0,13,16,20][s],C=['#2b5d40','#3d7a49','#6bab54','#93c766'];
  const U=[0,[[-1.0,.94],[.90,.86],[.10,1]],[[-1.16,.92],[1.12,.90],[-.66,.96],[.62,.93],[-.10,1]],[[-1.26,.88],[1.24,.90],[-.92,.93],[.88,.92],[-.52,.95],[.46,.95],[.04,1]]][s];let S;
  U.forEach(([u,l],i)=>{const f=plume(A,u*2.4,h*.8,u,H*l*.93,C,{n:22});if(i===0)S=f});
  // قاعدة مدوّرة بليفها، وتطلع منها السعف
  const b=A.fill('#5d4027'),m=A.fill('#7f5a35'),k=A.line('#b08a58',.9,.9),v=A.fill('#6f9c4c');b.moveTo(-w*.8,-1);b.bezierCurveTo(-w*1.35,h*.45,-w*.8,h*.9,-w*.3,h*1.12);b.lineTo(w*.3,h*1.12);b.bezierCurveTo(w*.8,h*.9,w*1.35,h*.45,w*.8,-1);b.closePath();
  m.moveTo(-w*.72,-1);m.bezierCurveTo(-w*1.15,h*.45,-w*.7,h*.85,-w*.24,h*1.05);m.quadraticCurveTo(w*.35,h*.5,w*.2,-1);m.closePath();for(const x of[-.55,-.15,.25,.6]){k.moveTo(x*w,0);k.quadraticCurveTo(x*w*1.35,h*.5,x*w*.45,h*.98)}for(const x of[-.5,0,.5])leaf(v,x*w*.7,h*.62,PI/2-x*.5,h*.85,2.3,.4);A.see(w,h);A.see(-w,h);
  for(const[x,y,r]of[[14,16,1],[-14,17,.95],[20,24,.9]].slice(0,s)){const st=A.line('#d89a3c',1.5);st.moveTo(x>0?3:-3,h*.95);st.quadraticCurveTo(x*.75,y+11,x,y+5);dot(A.fill('#7c3b14'),x,y,3.6*r,5.3*r);dot(A.fill('#c8742a'),x-.5,y+.5,2.7*r,4.2*r);dot(A.fill('#f0b95c'),x-1.2,y+1.9,.8,1.5)}
  return{b:[qp(S,.50),qp(S,.80)],r:.9}};
const sprout=(kind,A,s,R)=>{const H=[0,104,116,128][s];
  if(kind==='palm')return palmling(A,s);
  if(kind==='khuz'){const g=[0,1,2,4][s],n=[0,3,6,10][s],c=['#4b6a52','#6c8c6a','#94b088','#cfe0c0'],V=['#4a3487','#6a4fae','#8d72cc','#b39ce4','#dccff6'];for(let i=0;i<n;i++){const u=i/(n-1)*2-1;if(s>1||u)blade(A,u*2,0,PI/2-u*.95,H*(.50-.08*abs(u)),3.6,c,{bend:.35,p:.85})}if(s===1)blade(A,0,0,PI/2+.34,H*.56,3.6,c,{bend:.2,p:.85});
    for(let i=0;i<g;i++){const u=g<2?.0:i/(g-1)*2-1,a=PI/2-u*.3,L=H*(g<2?1:i%2?.88:1),e=[0,0,cos(a)*L*.3+1.5,L*.5,cos(a)*L*.9,L*.985],p=A.line('#7f9c72',2);p.moveTo(0,0);p.quadraticCurveTo(e[2],e[3],e[4],e[5]);const P=V.map(()=>new Path2D());for(let r=0;r<9;r++){const t=lerp(.60,.985,r/8),m=qp(e,t),b=qa(e,t),z=lerp(6.6,3.6,r/8);for(const[o,k]of[[-1,1],[1,0],[-.5,3],[.5,2],[0,4]])leaf(P[k],m[0]-sin(b)*o*z*.5,m[1]+cos(b)*o*z*.5,b+o*.75,z*1.5,z*.6,.6);A.see(m[0],m[1],z*1.5)}P.forEach((q,k)=>A.o.push([0,V[k],q,1]))}
    return g<2?{t:[1.2,H*.5,1.4]}:{f:[[-9,H*.5],[9,H*.5]]}}
  const K=SP[kind],c=K.c,top=K.top?.86:kind==='arar'?.66:.70,S=[0,0,-3,H*.4,2,H*top,[0,2,2.4,3][s],1.1],stems=[S];
  if(s===3)for(const[t,d,l]of[[.40,1,.42],[.56,-1,.38]]){const q=qp(S,t);stems.push([q[0],q[1],q[0]+d*H*l*.42,q[1]+H*l*.28,q[0]+d*H*l*.62,q[1]+H*l*.72,1.9,.9])}
  wood(A,stems,Bk[K.bk]);if(K.thorn){const t=A.line(kind==='ward'?'#a35a4a':'#efe6cf',1.1);for(const u of s>1?[.22,.36]:[.3])for(const d of[1,-1]){const q=qp(S,u);t.moveTo(q[0],q[1]);t.lineTo(q[0]+d*5.5,q[1]+3)}}
  const l=H*[0,.42,.35,.27][s],fr=[],hangFr=(x,y,d,i)=>{const st=A.line(Bk[K.bk][1],1.3),ex=x+d*11,ey=K.up?y+9:y-3;st.moveTo(x,y);st.quadraticCurveTo(x+d*8,y+5,ex,ey);fr.push([ex,K.up?ey+3:ey-5,i])};
  // [موضع على الساق، الجهة]
  const nodes=s===1?[[K.top?.70:.78,-1],[K.top?.82:.90,1]]:s===2?[[.46,-1],[.58,1],[.72,-1],[.84,1],...(K.top?[]:[[.94,-1]])]:[[.68,1],[.80,-1],[.92,1]];
  for(const[t,d]of nodes){const q=qp(S,t);K.leaf(A,q[0],q[1],PI/2-d*(s===1&&!K.top&&d<0?1.3:lerp(1.15,.78,t)),l*lerp(1,.92,t),c)}
  if(s===3)stems.slice(1).forEach((b,j)=>{const d=b[4]>b[0]?1:-1;for(const[t,k]of[[.45,1],[.75,-1]]){const q=qp(b,t);K.leaf(A,q[0],q[1],qa(b,t)-k*d*.85,l*.9,c)}if(!K.top||j)K.leaf(A,b[4],b[5],PI/2-d*.4,l*.9,c)});
  if(!K.top)K.leaf(A,S[4],S[5],PI/2+(s===1?.10:-.06),l,c);else if(s===1){const q=qp(S,.62);K.leaf(A,q[0],q[1],PI/2-1.1,l*.85,c)}else if(s===2){const q=qp(S,.34);K.leaf(A,q[0],q[1],PI/2-1.1,l*.85,c)}
  if(K.top){fr.push([S[4]+.5,S[5]+7,0]);if(s===3)fr.push([stems[1][4],stems[1][5]+4,1])}
  else{if(s===1){const a=qp(S,.95),st=A.line(Bk[K.bk][1],1.4),ex=a[0]-19,ey=a[1]+6;st.moveTo(a[0],a[1]);st.quadraticCurveTo(a[0]-14,a[1]+15,ex,ey);fr.push([ex,ey-(K.up?2:4),0])}else{const a=qp(S,.52);hangFr(a[0],a[1],1,0)}if(s===2){const b=qp(S,.66);hangFr(b[0],b[1],-1,1)}if(s===3)stems.slice(1).forEach((b,i)=>{const q=qp(b,.6);hangFr(q[0],q[1],b[4]>b[0]?1:-1,i+1)})}
  for(const f of fr)K.fr(A,...f);
  return s===3?{b:[qp(stems[1],.22),qp(stems[1],.88)],r:1.5}:{t:[...qp(S,K.top?(s<2?.58:.47):s<2?.74:.60),S[6]]}};

/* نقطتين لربط اللوح على غصن: غصن مايل للأفقي وتحته مساحة */
const branchPts=(S,H,ends)=>{let best=null;for(const s of S){const L=abs(s[4]-s[0]);if((s.lev===0&&!ends)||s[6]<.9||s[6]>7.5)continue;const c=s.lev===undefined?s[7]>.75:1;if(!c)continue;const a=qp(s,.24),b=qp(s,.92),dx=abs(b[0]-a[0]),y=(a[1]+b[1])/2,dy=abs(b[1]-a[1]);if(dx<9||y<H*.26||y>H*.74)continue;const v=-abs(dx-34)/34-dy/max(12,dx)*.8-abs(y/H-.46)*1.5+(a[0]+b[0]<0?.12:0)+s[6]*.03;if(!best||v>best[0])best=[v,a,b,s]}return best&&{b:best[1][0]<best[2][0]?[best[1],best[2]]:[best[2],best[1]],r:lerp(best[3][6],best[3][7],.5)}};
const memo=new Map(),KEEP=6,SEED={palm:3,sidr:11,ghaf:17,talh:23,zayt:29,romman:37,loz:41,arar:47,ward:53,khuz:59};
const make=(k,s)=>{s=cl(round(s),1,STAGES);const id=k+s;let q=memo.get(id);if(q)return q;if(memo.size>=KEEP)memo.delete(memo.keys().next().value); /* الرسمةُ أوراقُها ألوف: يبقى آخرُها ولا تُكدَّس المئة */
  const A=new Art(),g=s<5?.2:lerp(.32,1,(s-5)/(STAGES-5)),R=rng(SEED[k]*1009+s),h=(s<4?sprout(k,A,s,R):Kinds[k](A,g,R))||{},b=A.b,pad=2.5;
  let hang=h;if(h.S){const p=branchPts(h.S,b[3],h.ends);hang=p||{t:[0,b[3]*.34,h.S[0][6]]}}
  q={k,s,x:-b[0]+pad,w:b[2]-b[0]+pad*2,h:b[3]+pad,hang,art:A};memo.set(id,q);return q};
/* صورةٌ جاهزة: z بكسلُ الجهاز لكلّ وحدة، والأرضُ عند آخر الصورة. look: ‎s‎ في المشهد (ألوانُها بضوئه) · ‎f‎ في التقويم (عليها صبغةٌ تهدّئها) · ‎p‎ في المنتقي كما هي */
const paint=(k,s,z,look,c)=>{const m=make(k,s),w=Math.ceil(m.w*z),h=Math.ceil(m.h*z);if(!c)c=new OffscreenCanvas(w,h);else{c.width=w;c.height=h}
  const x=c.getContext('2d',{willReadFrequently:true}); /* يُرسم بالمعالج في خيطه هو، فلا يزاحم بطاقةَ الرسم وهي ترسم الصفحة */
  x.setTransform(z,0,0,-z,m.x*z,m.h*z);m.art.draw(x,look==='s'?dusk:undefined);
  if(look==='f'){x.setTransform(1,0,0,1,0,0);x.globalCompositeOperation='source-atop';x.fillStyle='rgba(24,18,30,.15)';x.fillRect(0,0,w,h)}return c};
/* طول واحد لكل الأنواع في كل مرحلة. TOP أعلى نقطة مرسومة فعلًا لكل نوع ومرحلة (مقاسة من الصورة)، وعليها نوحّد
   at: v من 0 لين 10. يرجع رقم المرحلة والتكبير المطلوب لرسمتها */
const TOP=/*TOP*/{"palm":[112.5,128,145,143,159,189.5,214,234,256.5,270],"sidr":[114.5,120,122.5,126,160.5,176,196.5,209,234.5,250.5],"ghaf":[113.5,119.5,122.5,121,144,163,182.5,201.5,221,240.5],"talh":[121.5,126,128,123.5,142.5,160,178,200.5,220,239],"zayt":[116,121,123,120,153,169.5,184.5,201.5,214,230.5],"romman":[114,119.5,122,121,145,158.5,175.5,193,209.5,226],"loz":[113.5,119,121,130,157.5,178,196.5,214,231,247.5],"arar":[114,119,120.5,138.5,156,173,196,216,234,256.5],"ward":[111.5,121.5,132,117.5,136,150,167,181,197.5,212],"khuz":[106,117.5,130,127.5,137.5,155,171.5,189,206.5,224]}/*END*/,tall=s=>lerp(86,250,(s-1)/(STAGES-1)),mul=(k,s)=>tall(s)/(TOP[k]?.[s-1]||make(k,s).h),at=(k,v)=>{const s=cl(Math.ceil(v-1e-6),1,STAGES),h0=s>1?tall(s-1):tall(1);return[s,mul(k,s)*(h0+(tall(s)-h0)*(v-s+1))/tall(s)]};
const KINDS=['palm','sidr','ghaf','talh','zayt','romman','loz','arar','ward','khuz'];

/* ===== رسّامُ التقويم =====
   سنةٌ كاملةٌ ثلاثمئةٌ وخمسٌ وستّون شجرة. فالصفحةُ لا ترسمها: تكتب دفترًا بما يُرسم وأين (‎bustan.js · tape‎) وهذا يرسمه على اللوحة، في العامل.
   ‎page‎ دفترٌ جديد {seq,w,h,d,ops} والأحدثُ يحلّ محلَّ ما لم يُرسم. و‎warm‎ أشجارٌ تُجهَّز بهدوء. والشجرةُ التي لم تُجهَّز بعد تُترك ثمّ تُرسم حين تجهز، و‎say‎ يُخبَر كم بقي */
const book=(x,say)=>{const have=new Map(),line=[],web=typeof document!=='undefined',soon=web?f=>(window.requestIdleCallback||setTimeout)(f):f=>setTimeout(f,0);let pen=null,want=[],late=0,busy=false,at=0,face=true;
  const pic=(k,m,z)=>{const q=make(k,m),b=web?paint(k,m,z,'f',document.createElement('canvas')):paint(k,m,z,'f').transferToImageBitmap();have.get(k+m)?.b.close?.();have.set(k+m,{b,z,x:q.x,h:q.h,W:b.width/z,H:b.height/z})};
  const draw=()=>{late=0;const p=pen;if(!p)return;at=performance.now();const c=x.canvas,need=new Map();if(c.width!==p.w||c.height!==p.h){c.width=p.w;c.height=p.h}x.setTransform(p.d,0,0,p.d,0,0);
    for(const[n,a,b]of p.ops){
      if(n==='rects'){x.fillStyle=a;x.beginPath();for(let i=0;i<b.length;i+=5)x.roundRect(b[i],b[i+1],b[i+2],b[i+3],b[i+4]);x.fill()}
      else if(n==='trees'){for(let i=0;i<b.length;i+=6){const k=KINDS[b[i]],m=b[i+1],e=have.get(k+m),z=b[i+4];if(!e||e.z<a*.995)need.set(k+m,[k,m,a]);if(!e)continue;x.globalAlpha=b[i+5];x.drawImage(e.b,b[i+2]-e.x*z,b[i+3]+1-e.h*z,e.W*z,e.H*z)}x.globalAlpha=1}
      else if(Array.isArray(a))x[n](...a);else x[n]=n==='font'&&!face?a.replace('BstH,',''):a}
    want=[...need.values()];say(p.seq,want.length);run()};
  const run=()=>{if(busy||!(want.length||line.length))return;busy=true;soon(()=>{busy=false;const w=want.shift()||line.shift();if(w){const e=have.get(w[0]+w[1]);if(!e||e.z<w[2]*.995){pic(...w);if(pen&&!late&&(performance.now()-at>90||!want.length))draw()}}run()})};
  return{page(p){pen=p;if(!late)late=setTimeout(draw,0)},warm(l){line.push(...l);run()},close(){pen=null;want=[];x.canvas.width=x.canvas.height=1},free(){line.length=0;for(const e of have.values())e.b.close?.();have.clear()},/* الخطُّ لم يصل: يُكتب بخطّ الجهاز ولا يُذكر اسمُه — فمن سأل عنه قبل وصوله حُفظ له البديلُ إلى الأبد */fonts(ok){face=ok;if(pen&&!late)late=setTimeout(draw,0)}}};
return{make,paint,book,at,mul,tall,TOP,STAGES,KINDS}})();

/* ===== العامل =====
   يأتيه طلبُ شجرةٍ {id,k,s,z,look} ويردّ {id,bmp} صورةً تنتقل ملكيّتُها بلا نسخ.
   ويصبغ السحابَ أيضًا بلون الساعة: {id,cloud,w,h,faces} أشكالُه أوّلَ مرّة (أشباحٌ بشفافيّتها)، ثمّ {id,cloud,cols,need} لونُ كلّ شكلٍ والعرضُ المطلوب، ويردّ صورةً يتكرّر فيها.
   وتُسلَّم إليه لوحةُ التقويم {canvas,fonts} فيرسم عليها ما يأتيه من دفاتر {farm,a} */
if(typeof WorkerGlobalScope!=='undefined'&&self instanceof WorkerGlobalScope){
  const sheet=(w,h)=>new OffscreenCanvas(w,h).getContext('2d',{willReadFrequently:true}),clouds={};
  const dye=(c,cols,need)=>{const{w,h,faces}=c,one=c.one||=sheet(w,h),part=c.part||=sheet(w,h),x=c.all&&c.all.canvas.width===need?c.all:c.all=sheet(need,h);
    faces.forEach((f,i)=>{const y=i?part:one;y.globalCompositeOperation='copy';y.drawImage(f,0,0,w,h);y.globalCompositeOperation='source-in';y.fillStyle=cols[i];y.fillRect(0,0,w,h);if(i){one.globalCompositeOperation='source-over';one.drawImage(part.canvas,0,0)}});
    for(let a=0;a<need;a+=w)x.drawImage(one.canvas,a,0);return x.canvas.transferToImageBitmap()};
  let farm=null,face=null;const here='FontFace'in self&&self.fonts&&'roundRect'in OffscreenCanvasRenderingContext2D.prototype; /* أيقدر هذا العاملُ على لوحة التقويم: خطٌّ ومستطيلٌ مدوّر */
  self.postMessage({here:!!here});
  self.onmessage=e=>{const d=e.data;
    try{if(d.faces){clouds[d.cloud]={w:d.w,h:d.h,faces:d.faces};return}
      if(d.canvas){farm=self.BstFlora.book(d.canvas.getContext('2d'),(seq,left)=>self.postMessage({seq,left}));
        let slow=false;const all=Promise.all(d.fonts.map(([w,u])=>{const f=new FontFace('BstH',`url(${u}) format("woff2")`,{weight:w});return f.load().then(()=>self.fonts.add(f))})).then(()=>{if(slow)farm.fonts(true)},()=>{slow=true;farm.fonts(false)});
        face=Promise.race([all,new Promise(r=>setTimeout(r,800,1))]).then(v=>{if(v===1){slow=true;farm.fonts(false)}});return}
      if(d.farm){face.then(()=>farm[d.farm](d.a));return}
      const bmp=d.cloud?dye(clouds[d.cloud],d.cols,d.need):self.BstFlora.paint(d.k,d.s,d.z,d.look).transferToImageBitmap();self.postMessage({id:d.id,bmp},[bmp])}catch(err){self.postMessage({id:d.id,err:String(err)})}}}
