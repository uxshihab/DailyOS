// What every page shares: which computer this is, the download buttons, the bar, the moving landscapes, the footer.
const Site = (() => {
  const $ = (q, el = document) => el.querySelector(q), $$ = (q, el = document) => [...el.querySelectorAll(q)];
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches, root = document.documentElement;
  const wait = ms => new Promise(r => setTimeout(r, ms));
  root.classList.add('js');

  // Which computer this is. An iPad says it's a Mac, but a Mac has no touch screen.
  const os = (() => {
    const ua = navigator.userAgent, p = (navigator.userAgentData?.platform || navigator.platform || '') + ' ' + ua;
    if (navigator.userAgentData?.mobile || /iPhone|iPad|iPod|Android/i.test(ua) || (/Mac/i.test(p) && navigator.maxTouchPoints > 1)) return 'phone';
    return /Mac/i.test(p) ? 'mac' : /Win/i.test(p) ? 'windows' : 'other';
  })();
  const PAGE = 'https://github.com/uxshihab/Dayglim/releases/latest', FILE = { mac: PAGE + '/download/Dayglim.dmg', windows: PAGE + '/download/Dayglim-Setup.exe' };
  root.classList.add('on-' + os);
  $$('[data-i]').forEach(el => el.innerHTML = Icons.fill(el.dataset.i));

  // The download buttons
  const name = { mac: 'Download for Mac', windows: 'Download for Windows', phone: 'Send it to my computer', other: 'Download free' }[os];
  const toast = text => { const t = $('#toast'); t.textContent = text; t.classList.add('on'); clearTimeout(toast.t); toast.t = setTimeout(() => t.classList.remove('on'), 4200); };
  const sendLink = async () => {
    try { if (navigator.share) return await navigator.share({ title: 'Dayglim', text: 'A free break reminder for Mac and Windows', url: PAGE }); } catch (e) { if (e.name === 'AbortError') return; }
    try { await navigator.clipboard.writeText(PAGE); toast('Link copied. Open it on your computer.'); } catch { toast('On your computer, open github.com/uxshihab/Dayglim'); }
  };
  const shut = () => $$('.more').forEach(b => { b.setAttribute('aria-expanded', false); b.nextElementSibling.hidden = true; });
  $$('.get').forEach(get => {
    const main = $('[data-main]', get), more = $('.more', get), menu = $('.menu', get);
    $('[data-label]', get).textContent = name;
    if (FILE[os]) { main.href = FILE[os]; main.dataset.os = os; $('[data-logo]', get).innerHTML = Icons.fill(os); } else $('[data-logo]', get).remove();
    const toggle = e => { e.preventDefault(); const open = menu.hidden; shut(); menu.hidden = !open; more.setAttribute('aria-expanded', open); if (open) $('a', menu).focus({ preventScroll: true }); };
    more.onclick = toggle;
    if (os === 'phone') main.onclick = e => { e.preventDefault(); sendLink(); };
    if (os === 'other') main.onclick = toggle;
  });
  // On the download page the bar's button downloads; everywhere else it leads there
  const top = $('.dl'); if (document.body.dataset.page === 'download') { if (FILE[os]) { top.href = FILE[os]; top.dataset.os = os; } else top.href = '#top'; }
  addEventListener('click', e => { if (!e.target.closest('.get')) shut(); }); addEventListener('keydown', e => { if (e.key === 'Escape') shut(); });

  // Right after Download: what the computer will ask
  const after = $('#after'); $('.x', after).innerHTML = Icons.line('x');
  const called = { mac: 'Mac', windows: 'Windows' };
  // Someone on a Mac who takes the Windows file, or the other way round, hears that first. The steps are for the other computer.
  const explain = (kind, anyway) => {
    const other = !anyway && !!FILE[os] && kind !== os, mine = $('[data-mine]', after);
    $$('[data-after]', after).forEach(d => d.hidden = d.dataset.after !== (other ? 'other' : kind));
    $('[data-title]', after).textContent = other ? `That’s the ${called[kind]} version` : 'Dayglim is on its way';
    $('.again', after).hidden = other; $('[data-again]', after).href = FILE[kind];
    if (other) {
      $('[data-note]', after).textContent = os === 'mac' ? 'You’re on a Mac, and that file only opens on a Windows PC. Here’s yours:' : 'You’re on Windows, and that file only opens on a Mac. Here’s yours:';
      mine.href = FILE[os]; mine.dataset.os = os; $('[data-mine-logo]', after).innerHTML = Icons.fill(os); $('[data-mine-name]', after).textContent = `Download for ${called[os]}`;
      const steps = $('[data-steps]', after); steps.textContent = kind === 'mac' ? 'It’s for another Mac' : 'It’s for another PC'; steps.onclick = () => explain(kind, true);
    }
    if (!after.open) after.showModal();
  };
  addEventListener('click', e => { const a = e.target.closest('a[data-os]'); if (a) setTimeout(() => { shut(); explain(a.dataset.os); }, 350); });
  $('.x', after).onclick = () => after.close(); after.onclick = e => { if (e.target === after) after.close(); };
  // Yours comes first
  if (os === 'windows') $('.setup .two')?.append($('.setup [data-for=mac]'));

  addEventListener('scroll', () => $('#bar').classList.toggle('on', scrollY > 40), { passive: true }); $('#bar').classList.toggle('on', scrollY > 40);

  // Things that only move while they're looked at
  const watch = (el, on, margin = '0px') => new IntersectionObserver(es => es.forEach(e => on(e.isIntersecting)), { rootMargin: margin }).observe(el);
  $$('section').forEach(s => watch(s, seen => s.classList.toggle('away', !seen), '80px'));
  const once = (el, go, at = .25) => { const io = new IntersectionObserver(es => { if (es.some(e => e.isIntersecting)) { io.disconnect(); go(); } }, { threshold: at }); io.observe(el); };

  /** One of the app's landscapes on a canvas, moving at the app's own twelve pictures a second. */
  const live = (canvas, scene, opt = {}) => {
    const cx = canvas.getContext('2d'); let seen = false, last = 0;
    const paint = now => { const r = Scenes.draw(scene, 4 + now / 1000, opt); if (canvas.width !== r.w || canvas.height !== r.h) { canvas.width = r.w; canvas.height = r.h; } cx.putImageData(new ImageData(r.data, r.w, r.h), 0, 0); };
    const tick = now => { if (!seen) return; if (now - last > 82 && !document.hidden) { last = now; paint(now); } requestAnimationFrame(tick); };
    paint(0); if (!calm) watch(canvas, on => { if (on && !seen) { seen = true; requestAnimationFrame(tick); } else seen = on; });
  };

  // Footer friends, and the pixel arrow in the pictures
  $('#line').innerHTML = Friends.keys.map((k, i) => Friends.icon(k).replace('style="', `style="--d:${i * .08}s;`)).join('');
  const a = 'X|XX|XOX|XOOX|XOOOX|XOOOOX|XOOOOOX|XOOOOOOX|XOOOOOOOX|XOOOOOXXXX|XOOXOOX|XOX XOOX|XX  XOOX|X    XOOX|     XXXX'; let o = ''; a.split('|').forEach((r, y) => [...r].forEach((c, x) => { if (c !== ' ') o += `<rect x="${x}" y="${y}" width="1.05" height="1.05" fill="${c === 'X' ? '%2314203d' : '%23fff'}"/>`; }));
  root.style.setProperty('--arrow', `url('data:image/svg+xml,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 15" shape-rendering="crispEdges">${o.replaceAll('<', '%3C').replaceAll('>', '%3E')}</svg>')`.replaceAll('<', '%3C').replaceAll('%3E%3C', '%3E%3C'));

  // Sections come in as they're reached, a step apart when they stand side by side
  const reveal = (now, later) => {
    if (calm) return; const first = $$(now), rest = $$(later);
    first.forEach((el, i) => { el.classList.add('rise'); el.style.setProperty('--d', i * .12 + 's'); }); requestAnimationFrame(() => requestAnimationFrame(() => first.forEach(el => el.classList.add('in'))));
    const io = new IntersectionObserver(es => es.filter(e => e.isIntersecting).forEach((e, i) => { io.unobserve(e.target); e.target.style.setProperty('--d', i * .08 + 's'); e.target.classList.add('in'); setTimeout(() => e.target.classList.remove('rise', 'in'), 1500 + i * 80); }), { rootMargin: '0px 0px -8% 0px' });
    rest.forEach(el => { if (el.getBoundingClientRect().top > innerHeight) { el.classList.add('rise'); io.observe(el); } });
    setTimeout(() => first.forEach(el => el.classList.remove('rise', 'in')), 1600);
  };

  return { $, $$, calm, wait, os, FILE, PAGE, watch, once, live, reveal, sendLink };
})();
