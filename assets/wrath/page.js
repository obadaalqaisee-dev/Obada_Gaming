// Start page of WRATH: downloads the game behind the cover, then waits for a click. Browsers allow sound, full screen and
// turning the phone sideways only after one.
(() => {
  const $ = (id) => document.getElementById(id);
  const TEXT = {
    ar: {
      load: (n) => `جارٍ التحميل ${n}%`, prepare: 'جارٍ التجهيز…', start: 'ابدأ اللعب', starting: 'جارٍ التشغيل…', retry: 'حاول مرة أخرى', home: 'العودة إلى الموقع',
      note: (mb) => `تنزيل نحو ${mb} ميغابايت في المرة الأولى. اللعبة فيها عنف ومشاهد مفاجئة.`, turn: 'أدر هاتفك بالعرض لتلعب',
      pc: 'الحركة WASD، التصويب بالفأرة، الإطلاق بالزر الأيسر، التلقيم R، المراوغة Space، الإيقاف Esc',
      phone: 'يسار الشاشة للحركة ويمينها للتصويب. الأفضل أن يكون الهاتف بالعرض.',
      old: 'هذا المتصفح لا يدعم WebGL 2. حدّثه، أو افتح الصفحة في Chrome أو Edge أو Firefox أو Safari حديث.',
      net: 'تعذّر تحميل اللعبة. تحقّق من الاتصال ثم حاول مرة أخرى.', crash: 'توقفت اللعبة. قد تكون ذاكرة الجهاز ممتلئة: أغلق الصفحات الأخرى ثم حاول مرة أخرى.',
    },
    en: {
      load: (n) => `Loading ${n}%`, prepare: 'Preparing…', start: 'Start playing', starting: 'Starting…', retry: 'Try again', home: 'Back to the site',
      note: (mb) => `Downloads about ${mb} MB the first time. Contains violence and jump scares.`, turn: 'Turn your phone sideways to play',
      pc: 'WASD to move, mouse to aim, left button to fire, R to reload, Space to dodge, Esc to pause',
      phone: 'Left side of the screen moves, right side aims. Best played sideways.',
      old: 'This browser does not support WebGL 2. Update it, or open the page in a recent Chrome, Edge, Firefox or Safari.',
      net: 'The game could not be downloaded. Check your connection and try again.', crash: 'The game stopped. The device may be out of memory: close other pages and try again.',
    },
  };
  const asked = new URLSearchParams(location.search).get('lang');
  const lang = TEXT[asked] ? asked : (navigator.language || '').startsWith('ar') ? 'ar' : 'en';
  const t = TEXT[lang], build = window.WRATH_BUILD, go = $('go'), bar = $('bar');
  const phone = matchMedia('(pointer: coarse)').matches;
  document.documentElement.lang = lang;
  document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr';
  $('keys').textContent = phone ? t.phone : t.pc;
  $('home').textContent = t.home;
  $('turn').textContent = t.turn;
  // The program travels compressed, to about a quarter of its size; the pack is compressed already.
  $('note').textContent = t.note(Math.round((build.pack + build.wasm * 0.26) / 1e6));

  let failed = false;
  function fail(message, err) {
    if (err) console.error(err);
    if (failed) return;
    failed = true;
    document.body.classList.remove('playing');
    $('gate').hidden = false; bar.hidden = true;
    $('note').textContent = message;
    go.textContent = t.retry; go.disabled = false;
    go.onclick = () => location.reload();
  }

  if (!window.Engine || !Engine.isWebGLAvailable(2)) { fail(window.Engine ? t.old : t.net); return; }

  const pack = 'wrath.pck';
  const engine = new Engine({
    executable: 'wrath', mainPack: pack, canvas: $('canvas'), canvasResizePolicy: 2, focusCanvas: true, args: ['--main-pack', pack],
    fileSizes: { [`${pack}?v=${build.stamp}`]: build.pack, 'wrath.wasm': build.wasm },
    onProgress(now, total) {
      const n = total > 0 ? Math.min(100, Math.floor((now / total) * 100)) : 0;
      bar.firstElementChild.style.width = `${n}%`; bar.setAttribute('aria-valuenow', n);
      if (go.disabled && !failed) go.textContent = n < 100 ? t.load(n) : t.prepare;
    },
    onExit: (code) => { if (code) fail(t.crash); else location.href = '../../index.html'; },
  });

  go.textContent = t.load(0);
  Promise.all([engine.init('wrath'), engine.preloadFile(`${pack}?v=${build.stamp}`, pack)]).then(() => {
    if (failed) return;
    bar.hidden = true;
    go.disabled = false; go.textContent = t.start; go.focus();
    go.onclick = async () => {
      go.disabled = true; go.textContent = t.starting;
      if (phone) {
        try { await document.documentElement.requestFullscreen({ navigationUI: 'hide' }); await screen.orientation.lock('landscape'); } catch { /* iPhones have neither */ }
      }
      document.body.classList.add('playing');
      engine.start({}).then(() => { $('gate').hidden = true; $('canvas').focus(); }, (err) => fail(t.crash, err));
    };
  }, (err) => fail(t.net, err));
  $('canvas').addEventListener('webglcontextlost', () => fail(t.crash));
  addEventListener('keydown', (e) => { if (e.code === 'F11') e.stopPropagation(); }, true); // the game would swallow it
  $('canvas').addEventListener('contextmenu', (e) => e.preventDefault());
})();
