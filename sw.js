// Offline support for Yehuda's Luach. Leaves leah/, recorder/ and music/ alone.
const V="luach-md-20261224", FONTS="luach-fonts", FILES=["./", "index.html", "manifest.json", "luach-icon-180.png", "luach-icon-192.png", "luach-icon-512.png", "siddur.json", "my.json", "mb/idx.json", "ksa/0.json", "ksa/1.json", "ksa/2.json", "ksa/3.json", "ksa/4.json", "ksa/5.json", "ksa/6.json", "ksa/7.json", "ksa/8.json", "hd/achrei-mot.json", "hd/balak.json", "hd/bamidbar.json", "hd/bechukotai.json", "hd/beha-alotcha.json", "hd/behar.json", "hd/bereshit.json", "hd/beshalach.json", "hd/bo.json", "hd/chayei-sara.json", "hd/chukat.json", "hd/devarim.json", "hd/eikev.json", "hd/emor.json", "hd/ha-azinu.json", "hd/kedoshim.json", "hd/ki-tavo.json", "hd/ki-teitzei.json", "hd/ki-tisa.json", "hd/korach.json", "hd/lech-lecha.json", "hd/masei.json", "hd/matot.json", "hd/metzora.json", "hd/miketz.json", "hd/mishpatim.json", "hd/nasso.json", "hd/nitzavim.json", "hd/noach.json", "hd/pekudei.json", "hd/pinchas.json", "hd/re-eh.json", "hd/sh-lach.json", "hd/shemot.json", "hd/shmini.json", "hd/shoftim.json", "hd/tazria.json", "hd/terumah.json", "hd/tetzaveh.json", "hd/toldot.json", "hd/tzav.json", "hd/vaera.json", "hd/vaetchanan.json", "hd/vayakhel.json", "hd/vayechi.json", "hd/vayeilech.json", "hd/vayera.json", "hd/vayeshev.json", "hd/vayetzei.json", "hd/vayigash.json", "hd/vayikra.json", "hd/vayishlach.json", "hd/vezot-haberakhah.json", "hd/yitro.json"];
self.addEventListener("install",e=>{e.waitUntil(caches.open(V).then(c=>c.addAll(FILES)).then(()=>self.skipWaiting()));});
self.addEventListener("activate",e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k.startsWith("luach-")&&k!==V&&k!==FONTS).map(k=>caches.delete(k)))).then(()=>self.clients.claim()));});
self.addEventListener("fetch",e=>{
  const r=e.request; if(r.method!=="GET") return;
  const u=new URL(r.url);
  if(u.origin!==location.origin){
    if(/^fonts\.(googleapis|gstatic)\.com$/.test(u.hostname)) e.respondWith(caches.open(FONTS).then(c=>c.match(r).then(m=>m||fetch(r).then(n=>{c.put(r,n.clone());return n;}))));
    return;
  }
  const scope=new URL(self.registration.scope).pathname, rel=u.pathname.slice(scope.length);
  if(/^(leah|recorder|music)(\/|$)/.test(rel) || rel==="sw.js") return;
  e.respondWith(caches.open(V).then(c=>c.match(r,{ignoreSearch:true}).then(m=>m||fetch(r).then(n=>{ if(n.ok) c.put(r,n.clone()); return n; })).catch(()=>c.match("index.html"))));
});
