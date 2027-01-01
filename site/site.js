{
  const { $, $$, calm, wait, watch, once, live, reveal } = Site, after = $('#after');

  // Cards, as in the app
  const say = { water: ['Drink a glass of water', 'Small sips add up.'], eyes: ['Rest your eyes', 'Look at something far away.'], stretch: ['Stand up and stretch', 'Roll your shoulders and stretch your back.'], meals: ['Lunch break', 'Step away from your desk and eat.'], calm: ['Read a page', 'Any page. The book is right there.'], sleep: ['Wind down', 'Dim the lights and put screens away.'], other: ['Take vitamins', 'With a glass of water.'] };
  const pale = { water: '#bfe0ff', eyes: '#a3e8ea', stretch: '#ffd3ad', meals: '#bfeec9', calm: '#ffc6d6', sleep: '#d3cdff', other: '#ffe3a1' };
  const main = { eyes: 'Start' };
  const card = (look, who, { stays = false } = {}) => {
    const [t, d] = say[who], yes = main[who] || 'Done', px = look === 'pixel';
    const words = `<strong>${t}</strong><p>${d}</p><div class="dots">${'<i></i>'.repeat(5)}</div><div class="acts"><button type="button" data-yes>${px || main[who] ? '' : Icons.line('check')}${yes}</button><button type="button" data-later>Later${Icons.line('down')}</button></div>`;
    const el = document.createElement('div'); el.className = `card k-${look}${stays ? ' stays' : ''}`; el.style.cssText = `--c:${Friends.G[who][0]};--p:${pale[who]}`;
    el.innerHTML = look === 'scene' ? `<div class="bd"><div class="pic">${Friends.scene(who)}</div><div class="in">${words}</div></div>` : px ? `<div class="bd"><div class="in0">${Friends.icon(who, `does ${who} looks`)}<div class="in">${words}</div></div></div>` : `${Friends.icon(who, `does ${who} looks`)}<div class="bd">${words}</div>`;
    return el;
  };
  /** Shows a card in `host` for five seconds. It stays while it's pointed at, and leaves when it's answered. */
  const pop = (host, el, { secs = 5, alive = () => true, onAnswer } = {}) => new Promise(async done => {
    const me = host.turn = (host.turn || 0) + 1; host.classList.add('pop');
    if (host.firstChild) { host.classList.remove('up'); await wait(260); if (host.turn !== me) return done(false); }
    host.replaceChildren(el); void el.offsetWidth; host.classList.add('up');
    let left = secs, last = performance.now(), timer = 0; const dots = $$('.dots i', el);
    const leave = async answered => { clearInterval(timer); if (host.turn !== me) return done(false); host.classList.remove('up'); await wait(420); if (host.turn === me) el.remove(); done(answered); };
    $$('.acts button', el).forEach(b => b.onclick = () => { onAnswer?.(b.hasAttribute('data-yes')); leave(true); });
    timer = setInterval(() => { const now = performance.now(), d = Math.min(now - last, 400) / 1000; last = now; if (host.turn !== me) { clearInterval(timer); return done(false); } if (document.hidden || !alive() || el.matches(':hover') || el.contains(document.activeElement) || secs === Infinity) return; left -= d; dots.forEach((i, k) => i.classList.toggle('no', k >= Math.ceil(left / secs * 5))); if (left <= 0) leave(false); }, 100);
  });

  // The first screen
  $$('.sunny').forEach(s => { s.setAttribute('viewBox', '0 0 12 10'); s.innerHTML = Friends.who('other', 1); });
  live($('#forest'), 'forest', { low: 24 });
  const demo = ['water', 'eyes', 'stretch', 'meals', 'other', 'sleep', 'calm'], looks = ['scene', 'pixel', 'top']; let turn = 0;
  const showCard = (who, look) => pop($('#live'), card(look || looks[turn % 3], who || demo[turn % 7])).then(() => {}, turn++);
  $('#show').onclick = () => showCard();
  // One comes by itself, as it would at your desk
  if (!calm) once($('.words'), async () => { await wait(4200); if (scrollY < innerHeight && !turn && !after.open) showCard('water', 'scene'); });

  {
    const now = new Date(), date = now.toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' }).replace(/^(\w+),? /, '$1, ');
    const pals = [['water', 'Water', 'Every hour', '5 of 5 so far'], ['eyes', 'Eyes', 'Every 2 hours', '2 of 2 so far'], ['stretch', 'Stretch', 'Every 2 hours', '0 of 2 so far'], ['meals', 'Meals', 'Three times a day', '1 of 2 so far'], ['calm', 'Calm', 'Every evening', 'Next at 8:30 PM'], ['sleep', 'Sleep', 'Every night', 'Next at 10:00 PM']];
    // hour, who, 1 ticked or 0 left blank, on the row above
    const day = [[8, 'meals', 1], [9, 'water', 1], [9.5, 'stretch', 0], [10, 'water', 1], [10.5, 'eyes', 1], [11, 'water', 1], [11.5, 'stretch', 0], [12, 'water', 1], [12.25, 'eyes', 1, 1], [12.5, 'meals', 0], [13, 'water', 1], [13.5, 'stretch'], [14, 'water'], [14.5, 'eyes'], [15, 'water'], [15, 'stretch', , 1], [16, 'water'], [16.5, 'eyes'], [17, 'water'], [17.5, 'stretch'], [18, 'water'], [18.5, 'eyes'], [19.5, 'meals'], [20.5, 'calm'], [22, 'sleep']];
    const at = h => (h - 6.8) / 16.4 * 100;
    $('#win').innerHTML = `<div class="shell"><div class="side"><div class="lights"><i style="--c:#ff5f57"></i><i style="--c:#febc2e"></i><i style="--c:#28c840"></i></div>${['today', 'reminders', 'schedule', 'habits', 'report', 'settings'].map((k, i) => `<a class="${i ? '' : 'on'}">${Icons.tile(k)}<span>${k[0].toUpperCase() + k.slice(1)}</span></a>`).join('')}</div>
<div class="main"><div class="view"><canvas id="kite"></canvas><div class="t"><div class="d">${date}</div><div class="h">Good afternoon</div><div class="n">Next up: a stretch in 18 minutes.</div></div><div class="add">${Icons.line('plus')}<span>Add Reminder</span></div></div>
<div class="body"><div class="pals">${pals.map(([k, n, o, s]) => `<button type="button" class="pal card0" tabindex="-1"><span class="p">${Friends.scene(k)}</span><span class="c"><b>${n}</b><span>${o}</span><em>${s}</em></span><i class="sw"></i></button>`).join('')}</div>
<div class="day card0"><div class="dt">The day <small>11 came by, 14 to come</small></div><div class="q">Quiet for an hour</div><div class="rail">${day.map(([h, k, done, up]) => Friends.icon(k, `${up ? 'up2' : ''} ${done === 0 ? 'no' : ''}`).replace('style="', `data-h="${h}" style="left:${at(h)}%;`) + (done ? `<s data-h="${h}" style="left:${at(h)}%${up ? ';bottom:3.4em' : ''}"></s>` : '')).join('')}<i class="mk" id="mk"></i>${[8, 10, 12, 14, 16, 18, 20, 22].map(h => `<u style="left:${at(h)}%">${(h + 11) % 12 + 1} ${h < 12 ? 'AM' : 'PM'}</u>`).join('')}</div></div>
<div class="fx"><div class="card0"><b>32 min</b><span>since your last break</span></div><div class="card0"><b>2</b><span>breaks noticed today</span></div><div class="card0"><b>10:00 PM</b><span>quiet hours begin</span></div><div class="card0"><b>8 of 11</b><span>answered, the rest left blank</span></div></div></div></div></div>`;
    live($('#kite'), 'kite'); $$('.pal').forEach(p => p.onclick = () => p.classList.toggle('off')); $$('#win .act').forEach((a, i) => { if (i !== 2 && i !== 4) a.parentNode.classList.add('still'); });
    const mk = $('#mk'), marks = $$('#win [data-h]'), put = h => { mk.style.left = at(h) + '%'; marks.forEach(m => m.classList.toggle('in', +m.dataset.h <= h || h >= 13.2)); };
    put(calm ? 13.2 : 6.8);
    if (!calm) once($('.day'), () => { const t0 = performance.now(), go = now => { const u = Math.min(1, (now - t0) / 1900); put(6.8 + 6.4 * (1 - (1 - u) ** 2)); if (u < 1) requestAnimationFrame(go); }; requestAnimationFrame(go); });
  }

  // One sentence, a line at a time
  // Each word turns from grey to ink as the page scrolls, and back again on the way up
  if (!calm) {
    const lit = $('.lit');
    $$('span', lit).forEach(line => [...line.childNodes].forEach(n => { if (n.nodeType === 3) n.replaceWith(...n.data.split(/(\s+)/).filter(Boolean).map(w => { if (!w.trim()) return w; const i = document.createElement('i'); i.textContent = w; return i; })); }));
    const words = $$('i, .e', lit), soft = 4;
    const light = () => {
      const r = lit.getBoundingClientRect(), from = innerHeight * .86, to = innerHeight * .46;
      const p = Math.max(0, Math.min(1, (from - r.top) / (from - to + r.height))) * (words.length + soft);
      words.forEach((w, i) => { const l = Math.max(0, Math.min(1, (p - i) / soft)); w.style.setProperty('--l', l.toFixed(3)); if (w.matches('.e')) w.classList.toggle('on', l > .5); });
    };
    light(); addEventListener('scroll', light, { passive: true }); addEventListener('resize', light);
  }

  // Starter set
  {
    const shapes = [['.....XXXXX........', '..XXXXXXXXXX.XXX..', '.XXXXXXXXXXXXXXXX.', '.XXXXXXXXXXXXXXXX.', 'XXXXXXXXXXXXXXXXXX'], ['....XXXX.......', '..XXXXXXXX.XX..', '.XXXXXXXXXXXXX.', 'XXXXXXXXXXXXXXX']];
    const url = rows => { const c = document.createElement('canvas'); c.width = rows[0].length; c.height = rows.length; const g = c.getContext('2d'); g.fillStyle = '#fff'; rows.forEach((r, y) => [...r].forEach((v, x) => v === 'X' && g.fillRect(x, y, 1, 1))); return `url(${c.toDataURL()})`; }, u = shapes.map(url);
    $('#clouds').innerHTML = [[0, 128, 120, .52], [1, 262, 95, .88], [0, 268, 140, .1], [1, 300, 110, .47], [1, 316, 128, .3]].map(([k, y, s, p]) => `<i style="top:${y}px;width:${k ? 150 : 180}px;height:${k ? 40 : 48}px;background:${u[k]} 0 0/100% 100%;--s:${s}s;animation-delay:-${s * p}s${calm ? `;left:${p * 100}%` : ''}"></i>`).join('');
    const signs = { water: 'Drink some water', eyes: 'Look away', stretch: 'Stand up', meals: 'Eat lunch', calm: 'Read a page', sleep: 'Screens off', other: 'Get some daylight' };
    $('#crew').innerHTML = Object.entries(signs).map(([k, t], i) => `<button type="button" data-who="${k}" style="--d:${i * .09}s" aria-label="${t}: show its card"><span class="sign">${t}</span><i class="tip"></i>${Friends.icon(k)}</button>`).join('');
    $$('#crew button').forEach(b => b.onclick = async () => { showCard(b.dataset.who, 'top'); b.classList.add('hop'); await wait(1000); b.classList.remove('hop'); });
    once($('#crew'), () => $('#crew').classList.add('in'));
    // The meadow: bands of green, two steps deep, blades swaying on top
    const c = $('#grass'), g = c.getContext('2d'), tones = ['#b8f06a', '#8fe257', '#6fdb4a', '#4ccb52', '#35c15a', '#2aaf55', '#1fa050'], N = 160; c.width = N * 2; c.height = 22;
    const rnd = (i, s) => { const v = Math.sin(i * 127.1 + s * 311.7) * 43758.5453; return v - Math.floor(v); };
    const grass = t => { g.clearRect(0, 0, c.width, 22); for (let x = 0; x < N * 2; x++) { const high = Math.round(1.6 + Math.sin(x / 23) * .9 + Math.sin(x / 9.5) * .7 + 0); tones.forEach((k, i) => { g.fillStyle = k; g.fillRect(x, high + 2 + i * 2, 1, 22); }); if (rnd(x, 2) > .86) { g.fillStyle = tones[0]; const lean = Math.round(Math.sin(t * 1.6 + x * .1) * .8); g.fillRect(x, high + 1, 1, 1); g.fillRect(x + lean, high, 1, 1); } if (rnd(x, 4) > .965) { g.fillStyle = ['#fff', '#ff9ec4', '#ffd23f', '#b9a6ff'][x % 4]; g.fillRect(x, high + 5 + (x % 3), 1, 1); } for (let y = 18; y < 22; y++) if (rnd(x >> 1, y >> 1) < (y - 17) * .19) { g.fillStyle = '#fff'; g.fillRect(x, y, 1, 1); } } };
    grass(0); if (!calm) { let on = false; watch(c, v => on = v); setInterval(() => { if (on && !document.hidden) grass(performance.now() / 1000); }, 160); }
  }

  // The corner you pick
  {
    const doc = $('#doc'), spot = $('#spot'), places = ['Top left', 'Top right', 'Bottom left', 'Bottom right']; let seen = false, at = 3, run = 0;
    $('#corners').innerHTML = places.map(p => `<button type="button" aria-label="${p}"></button>`).join(''); const dots = $$('#corners button');
    watch(doc, v => { seen = v; if (v && !run) loop(++run); });
    const loop = async me => { while (me === run) { spot.className = `spot pop c${at}`; dots.forEach((d, i) => d.classList.toggle('on', i === at)); await pop(spot, card('top', 'stretch'), { alive: () => seen, secs: calm ? Infinity : 5 }); if (me !== run) return; await wait(700); while (!seen && me === run) await wait(400); at = [1, 3, 0, 2][at]; } };
    dots.forEach((d, i) => d.onclick = async () => { const me = ++run; spot.classList.remove('up'); dots.forEach((x, k) => x.classList.toggle('on', k === i)); await wait(240); if (me === run) { at = i; loop(me); } });
  }

  const row = (icon, title, sub, end, tag = 'div', c = '') => `<${tag} class="rw"${tag === 'button' ? ' type="button"' : ''}${c ? ` style="--c:${c}"` : ''}>${Icons.line(icon)}<div><b>${title}</b><span>${sub}</span></div>${end}</${tag}>`;
  $('#moments').innerHTML = [['keyboard', 'While you’re typing', 'Until you pause'], ['video', 'Full-screen calls', 'Until you hang up'], ['play', 'Full-screen video', 'Until it ends'], ['moon', 'Quiet hours', '10 PM to 7 AM']].map(r => row(...r, `<i class="sw${calm ? '' : ' off'}"></i>`, 'button')).join('');
  $$('#moments button').forEach(b => { const s = $('.sw', b), set = on => { s.classList.toggle('off', !on); b.setAttribute('aria-pressed', on); }; set(!s.classList.contains('off')); b.onclick = () => set(s.classList.contains('off')); b.turnOn = () => set(true); });
  if (!calm) once($('#moments'), async () => { for (const b of $$('#moments button')) { await wait(170); b.turnOn(); } }, .5);

  // It stays until it's answered
  {
    const box = $('#stay'); box.innerHTML = row('bell', 'Wait until I answer', 'On for this reminder', '<i class="sw"></i>') + '<div class="holder"><div></div></div>'; const host = $('.holder > div', box);
    const go = async () => { for (;;) { await pop(host, card('top', 'other', { stays: true }), { secs: Infinity }); await wait(1300); } };
    host.style.setProperty('--x', 0); host.style.minHeight = '190px'; once(box, go, .4);
  }

  // Streaks: the last square is today
  {
    const habits = [['book', 'Read 20 minutes', '#ff7f1f', 1, 12], ['person', 'Morning walk', '#34c759', 6, 7], ['leaf', 'Meditate', '#6c5ce7', 4, 9], ['drop', 'Drink 8 glasses', '#2f86ff', 9, 4]];
    $('#streaks').innerHTML = habits.map(([icon, t, c, miss, n], r) => row(icon, t, `<em style="font-style:normal">${n}</em> days in a row`, `<div class="sq">${Array.from({ length: 14 }, (_, i) => i < 13 ? `<i class="${i === miss ? 'no' : ''}" style="--d:${r * .08 + i * .035}s"></i>` : `<button type="button" style="--d:${r * .08 + i * .035}s" aria-label="${t}, today" aria-pressed="true"></button>`).join('')}</div>`, 'div', c)).join('');
    $$('#streaks .rw').forEach((r, k) => { const b = $('.sq button', r), n = habits[k][4]; b.onclick = () => { b.style.setProperty('--d', '0s'); const on = b.classList.toggle('no') === false; b.setAttribute('aria-pressed', on); $('em', r).textContent = on ? n : n - 1; }; });
    once($('#streaks'), () => $('#streaks').classList.add('in'));
  }

  // The break: twenty real seconds
  {
    const glyph = ['.XXXXX.|XXXXXXX|XXX.XXX|XX...XX|XX...XX|XX...XX|XXX.XXX|XXXXXXX|.XXXXX.', '..XXX..|.XXXX..|XXXXX..|..XXX..|..XXX..|..XXX..|..XXX..|XXXXXXX|XXXXXXX', '.XXXXX.|XXXXXXX|XX..XXX|....XXX|...XXX.|..XXX..|.XXX...|XXXXXXX|XXXXXXX', 'XXXXXX.|XXXXXXX|....XXX|.XXXXX.|.XXXXX.|....XXX|....XXX|XXXXXXX|XXXXXX.', '...XXXX|..XXXXX|.XXX.XX|XXX..XX|XX...XX|XXXXXXX|XXXXXXX|.....XX|.....XX', 'XXXXXXX|XXXXXXX|XX.....|XXXXXX.|XXXXXXX|.....XX|XX..XXX|XXXXXXX|.XXXXX.', '.XXXXX.|XXXXXX.|XX.....|XXXXXX.|XXXXXXX|XX...XX|XX...XX|XXXXXXX|.XXXXX.', 'XXXXXXX|XXXXXXX|....XXX|....XX.|...XXX.|...XX..|..XXX..|..XXX..|..XXX..', '.XXXXX.|XXX.XXX|XX...XX|XXX.XXX|.XXXXX.|XXX.XXX|XX...XX|XXX.XXX|.XXXXX.', '.XXXXX.|XXXXXXX|XX...XX|XX...XX|XXXXXXX|.XXXXXX|.....XX|.XXXXXX|.XXXXX.'], colon = '..|XX|XX|..|..|XX|XX|..|..';
    const draw = rows => { const r = rows.split('|'); return `<svg viewBox="0 0 ${r[0].length} 9" shape-rendering="crispEdges" fill="#fff" aria-hidden="true">${r.map((l, y) => [...l].map((c, x) => c === 'X' ? `<rect x="${x}" y="${y}" width="1.03" height="1.03"/>` : '').join('')).join('')}</svg>`; };
    const time = $('#time'), bar = $('#secs'), hint = $('#hint'), yes = $('#done'), no = $('#notnow'); let left = 20, on = false, going = true, shown = -1, last = 0;
    $('#keeper').innerHTML = Friends.icon('eyes', 'looks'); bar.innerHTML = '<i></i>'.repeat(20);
    const show = () => { const n = Math.ceil(left); if (n === shown) return; shown = n; time.innerHTML = draw(glyph[0]) + draw(colon) + draw(glyph[n / 10 | 0]) + draw(glyph[n % 10]); $$('i', bar).forEach((i, k) => i.classList.toggle('no', k >= n)); };
    const start = () => { left = 20; going = true; shown = -1; hint.textContent = 'Look at something 20 feet away'; yes.textContent = 'I’m Done'; no.hidden = false; show(); };
    const end = text => { going = false; hint.textContent = text; yes.textContent = 'Again'; no.hidden = true; };
    yes.onclick = () => going ? end('Nice. Your eyes say thanks.') : start(); no.onclick = () => end('Another time, then.');
    show(); watch($('#screen'), v => on = v, '-15% 0px'); live($('#lake'), 'lake', { top: 113 });
    setInterval(() => { const now = performance.now(), d = Math.min(now - last, 400) / 1000; last = now; if (!on || !going || document.hidden) return; left = Math.max(0, left - d); show(); if (!left) end('Nice. That’s all it takes.'); }, 100);
  }

  // The panel in the menu bar
  {
    const names = { water: 'Water', eyes: 'Eyes', stretch: 'Stretch', meals: 'Meals', calm: 'Calm', sleep: 'Sleep' };
    $('#panel').innerHTML = `<div class="sc"><canvas></canvas></div><div class="pb"><h4>Drink some water</h4><p>in 21 minutes, at 3:00 PM</p><div class="six">${Object.entries(names).map(([k, n]) => `<button type="button" aria-label="${n}: a day off"><span class="p still">${Friends.scene(k)}</span>${n}</button>`).join('')}</div>
<div class="soon"><h5>Coming up</h5>${[['water', 'Water', '3:00 PM'], ['stretch', 'Stretch', '3:00 PM'], ['water', 'Water', '4:00 PM']].map(([k, n, t]) => `<div>${Friends.icon(k)}${n}<span>${t}</span></div>`).join('')}</div>
<div class="rest"><span>Quiet for</span><button type="button" data-until="3:09 PM">30 min</button><button type="button" data-until="3:39 PM">1 hour</button><button type="button" data-until="tomorrow">Tonight</button></div></div><div class="pf">Open Dayglim${Icons.line('plus')}${Icons.line('gear')}</div>`;
    live($('#panel canvas'), 'forest'); $$('#panel .six button').forEach(b => b.onclick = () => b.classList.toggle('off'));
    const title = $('#panel h4'), sub = $('#panel h4 + p'), rest = $$('#panel .rest button');
    rest.forEach(b => b.onclick = () => { const on = !b.classList.contains('on'); rest.forEach(x => x.classList.remove('on')); b.classList.toggle('on', on); title.textContent = on ? `Quiet until ${b.dataset.until}` : 'Drink some water'; sub.textContent = on ? 'Nothing pops up before then.' : 'in 21 minutes, at 3:00 PM'; });
  }

  // Three looks: each card comes, stays its five seconds, and comes back
  $$('[data-look]').forEach((host, i) => { const [look, who] = host.dataset.look.split(':'); let seen = false; watch(host, v => seen = v); host.style.setProperty('--x', 0); const make = () => card(look, who); host.replaceChildren(make()); host.style.minHeight = host.firstChild.offsetHeight + 'px'; host.classList.add('pop', 'up'); if (!calm) once(host, async () => { await wait(i * 500); for (;;) { await pop(host, make(), { secs: 7, alive: () => seen }); await wait(600); while (!seen) await wait(400); } }, .5); });

  // Night, footer
  {
    const stars = [[355, 15, '#546ec8'], [800, 36, '#cfc3c0'], [164, 42, '#f4eae1'], [1100, 48, '#fbefde'], [446, 60, '#f9eddc'], [648, 61, '#30479e'], [39, 96, '#41529e'], [894, 104, '#7f7988'], [288, 128, '#506cc4'], [597, 150, '#fbeddb'], [1033, 151, '#374ea7'], [101, 170, '#f5e9e0'], [733, 185, '#4c62ae'], [1112, 196, '#f6e8d5'], [429, 197, '#374fa9'], [38, 280, '#c2c4c9'], [1372, 286, '#f9ead1'], [1245, 345, '#596fba'], [166, 346, '#e7decf'], [1100, 376, '#a09aad'], [270, 395, '#c9c3c4'], [1406, 417, '#92a2c6'], [1226, 427, '#bebfc3'], [830, 470, '#273f97'], [1003, 470, '#d3cdc9']];
    $('#stars').innerHTML = stars.map(([x, y, c], i) => `<i style="left:${x / 14.4}%;top:${y / 6.4}%;--c:${c};--s:${1.6 + i * .37 % 2.4}s;--d:-${i * .83 % 4}s"></i>`).join('') + '<b></b>';
  }

  reveal('.lead, .what, .appwin', '.head, .grid > .box, .facts li, .breaks h2, .digits, .txt, .screen, .ask dl > div, .night h2, .night p, .night .get');
}
