// The seven friends: their shapes, the small landscape each acts in, and the card they bring.
const Friends = (() => {
  const E = '#15161C';
  const G = {
    water: ['#2F86FF', '#8CC4FF', '#1660D6', '.....XX.....|.....XX.....|....XXXX....|....LXXX....|...LLXXXX...|...LXXXXX...|..LXXXXXXX..|.LXXXXXXXXX.|.XXEXXXXEXX.|.XXEXXXXEXX.|.XXXXXXXXXX.|.DXXXXXXXXD.|..DDXXXXDD..|....DDDD....'],
    eyes: ['#17B3C1', '#7FE3E6', '#0B8794', '...XXXXXX...|.LLXXXXXXXX.|LXXXWWWWXXXX|XXXWWEEWWXXX|XXXWWEEWWXXX|XXXXWWWWXXXX|DXXXXXXXXXXD|.DDXXXXXXDD.|...DDDDDD...|..DD....DD..'],
    stretch: ['#FF7F1F', '#FFB47A', '#D95B00', 'A..........A|AA........AA|.AA.XXXX.AA.|..AALLXXAA..|...LXXXXX...|...XEXXEX...|...XEXXEX...|...XXXXXX...|...XXXXXX...|...XXXXXX...|...DXXXXD...|...XX..XX...|...DD..DD...'],
    meals: ['#35C15A', '#96E6A9', '#1E9440', '......DD....|.....D......|..XXX.XXXX..|.LLXXXXXXXX.|.LXXXXXXXXX.|XXXXXXXXXXXX|XXXEXXXXEXXX|XXXEXXXXEXXX|XXXXXXXXXXXX|.XXXXXXXXXD.|.DXXXXXXXDD.|..DDXX.DDD..'],
    calm: ['#FF4D7D', '#FFC04D', '#D42A5B', '.....X......|....XX......|....XXX..X..|..X.XXXXXX..|..XXXXXXXXX.|.XXXXLLXXXX.|.XXXLLLLXXX.|.XXELLLLEXX.|.XXELLLLEXX.|.DXXLLLLXXD.|..DXXXXXXD..|...DDDDDD...'],
    sleep: ['#7C70FF', '#C4BEFF', '#5247D6', '....XXXX....|..LLXXX.....|.LLXXX......|.LXXXX......|LXXXXX......|XEEXXXX.....|XXXXXXXX...X|XXXXXXXXXXXX|.XXXXXXXXXX.|.DXXXXXXXXX.|..DDXXXXXD..|....DDDD....'],
    other: ['#FFB31A', '#FFD666', '#F28A00', '.....RR.....|.R...RR...R.|..R......R..|....LLXX....|..LLXXXXXX..|.LXXXXXXXXX.|XXXEXXXXEXXX|XXXEXXXXEXXX|XXXXXXXXXXXX|DDDDDDDDDDDD'] };
  // Land, back to front: the sky, then a colour with blocks of 8 as x,y,w,h.
  const L = {
    water: ['#BFE4FF', ['#fff', '2,3,4,1 1,4,6,1 10,6,4,1'], ['#5DB4F7', '0,16,15,5 1,15,3,1 7,15,3,1 12,15,2,1'], ['#2F86E8', '0,19,15,2 3,18,3,1 9,18,4,1']],
    eyes: ['#D3F4F6', ['#fff', '9,2,4,1 8,3,6,1'], ['#A9DEDD', '2,8,1,1 1,9,3,1 0,10,5,1 0,11,6,9 10,6,1,1 9,7,3,1 8,8,5,1 7,9,7,1 6,10,9,10'], ['#4FBE8A', '0,17,15,4 3,16,4,1 11,16,3,1']],
    stretch: ['#CDE8FF', ['#FFD84D', '11,1,2,1 10,2,4,2 11,4,2,1'], ['#fff', '1,3,5,1 2,2,2,1'], ['#A79BEA', '0,12,4,6 4,13,5,5 9,11,6,7'], ['#6FCB63', '0,17,15,4 2,16,3,1 10,16,4,1']],
    meals: ['#DDF6D0', ['#FFD84D', '11,2,2,2'], ['#A5E388', '0,13,6,8 6,14,4,7 10,12,5,9'], ['#55C35B', '0,17,15,4 2,16,2,1 11,16,2,1']],
    calm: ['#4A2F78', ['#FFD36B', '2,3,1,1 12,2,1,1 9,5,1,1'], ['#6B4497', '0,13,6,8 6,12,9,9'], ['#33205E', '0,17,15,4 3,16,4,1 11,16,3,1']],
    sleep: ['#23246B', ['#FFE9A8', '2,3,1,1 7,1,1,1 12,4,1,1 4,6,1,1 13,9,1,1'], ['#34358A', '0,13,5,8 5,14,4,7 9,12,6,9'], ['#15164A', '0,17,15,4 3,16,3,1 10,16,3,1']],
    other: ['#D6ECFF', ['#fff', '1,3,4,1 9,5,5,1 10,4,3,1'], ['#F7B9C9', '0,13,5,6 5,12,5,7 10,14,5,5'], ['#7CCB74', '0,17,15,4 1,16,3,1 8,16,5,1']] };
  const rect = (x, y, w, h, c) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${c}"/>`;
  const rows = k => G[k][3].split('|').length;
  const cells = (k, s, pick) => { const [X, Li, D, g] = G[k], C = { X, L: Li, D, A: X, R: X, E, W: '#fff' }; let o = ''; g.split('|').forEach((row, y) => { for (let x = 0; x < 12;) { const v = row[x]; let n = x + 1; if (v === '.' || !pick(v)) { x = n; continue; } while (row[n] === v) n++; o += rect(x * s, y * s, (n - x) * s + (n < 12 && row[n] !== '.' ? .4 : 0), s + .4, C[v]); x = n; } }); return o; };
  // Behind the eyes is skin, so a blink doesn't leave holes.
  const lids = (k, s) => { let o = ''; G[k][3].split('|').forEach((row, y) => [...row].forEach((v, x) => { if (v === 'E') o += rect(x * s, y * s, s + .4, s + .4, k === 'eyes' ? '#fff' : G[k][0]); })); return o; };
  const who = (k, s) => `<g class="body">${lids(k, s)}${cells(k, s, v => !'EAR'.includes(v))}<g class="arms">${cells(k, s, v => v === 'A')}</g><g class="rays">${cells(k, s, v => v === 'R')}</g><g class="eyes">${cells(k, s, v => v === 'E')}</g></g>`;
  /** A friend alone. */
  const icon = (k, cls = '') => `<svg class="fr ${cls}" viewBox="0 0 12 ${rows(k)}" style="--r:${rows(k)}" shape-rendering="crispEdges" aria-hidden="true">${who(k, 1)}</svg>`;

  const Z = 'M0 0h12v4h-4v4h-4v4h8v4H0v-4h4V8h4V4H0Z';
  const prop = {
    water: `<g class="glass">${rect(2, 2, 20, 28, '#eaf7ff')}<path d="M0 0h4v28h16V0h4v32H0Z" fill="#14203d"/><g class="fill">${rect(4, 8, 16, 20, '#2f9bff')}</g></g>`,
    meals: `<g class="food">${rect(0, 0, 32, 6, '#E3A85B') + rect(-2, 6, 36, 4, '#6FCB63') + rect(0, 10, 32, 5, '#FF7A6B') + rect(0, 15, 32, 6, '#E3A85B')}</g>`,
    sleep: `<path class="z" d="${Z}" fill="#fff"/><path class="z" d="${Z}" fill="#fff"/>`,
    calm: `${rect(0, 0, 20, 22, '#fff') + rect(20, 0, 20, 22, '#fff') + rect(19, 0, 2, 22, '#c9bfe0') + [5, 10, 15].map(y => rect(4, y, 11, 2, '#b9acd6')).join('')}<g class="page">${rect(20, 0, 20, 22, '#f3ecff')}</g>` };
  const at = { water: [84, 110], meals: [80, 122], sleep: [82, 66], calm: [38, 122] }, wide = { water: 6, meals: 5.6, sleep: 6.4, calm: 6.6, eyes: 7, stretch: 6.8, other: 7 };
  /** A friend in their landscape, acting the reminder out. */
  const scene = k => { const [bg, ...land] = L[k], n = rows(k); return `<svg viewBox="0 0 120 164" preserveAspectRatio="xMidYMax slice" shape-rendering="crispEdges" aria-hidden="true">${rect(-400, -300, 920, 500, bg)}${land.map(([c, b]) => b.split(' ').map(q => { const [x, y, w, h] = q.split(',').map(Number); const ground = y + h > 12; return (ground ? [-120, 0, 120] : [0]).map(o => rect(o + x * 8, y * 8 - 4, w * 8 + .3, h * 8 + .3, c)).join(''); }).join('')).join('')}<g class="pop"><g class="act ${k}"><g transform="translate(${prop[k] && k !== 'calm' ? 7 : 60 - wide[k] * 6} ${144 - n * wide[k]})">${who(k, wide[k])}</g>${prop[k] ? `<g transform="translate(${at[k]})">${prop[k]}</g>` : ''}</g></g></svg>`; };

  const info = {
    water: { name: 'Water', often: 'Every hour', does: 'Takes a sip with you.', card: ['Drink a glass of water', 'Small sips add up.'] },
    eyes: { name: 'Eyes', often: 'Every hour', does: 'Looks far away for 20 seconds.', card: ['Rest your eyes', 'Look at something far away.'] },
    stretch: { name: 'Stretch', often: 'Every 90 minutes', does: 'Arms up. Hold it. And down.', card: ['Stand up and stretch', 'Arms up. Hold it. And down.'] },
    meals: { name: 'Meals', often: 'Three times a day', does: 'Eats lunch away from the desk.', card: ['Lunch break', 'Away from the desk, please.'] },
    calm: { name: 'Calm', often: 'Once or twice a day', does: 'Breathes, or writes three good things.', card: ['Write three good things', 'Big or small, both count.'] },
    sleep: { name: 'Sleep', often: 'Every night', does: 'Nods off first, so you follow.', card: ['Time to wind down', 'The rest can wait for tomorrow.'] },
    other: { name: 'Other', often: 'Whenever you say', does: 'Brings the rest: vitamins, a call, the bins.', card: ['Call Mum back', 'You said after work.'] } };
  const keys = Object.keys(info);

  /** The app's card in `host`: pops up, opens, stays, and leaves by itself. Pointing at it makes it wait. */
  const card = (host, { phase = () => {} } = {}) => {
    host.innerHTML = '<div class="card" role="status"><div class="pic"></div><div class="side"><div class="in"><strong></strong><span></span><div class="foot"><div class="dots" aria-hidden="true"></div><div class="acts"><button type="button">Done</button><button type="button">Later</button></div></div></div></div></div>';
    const el = host.firstChild, $ = q => el.querySelector(q); let run = 0, left = 0, total = 5, tick = 0, last = 0, resolve = null, touched = 0;
    const wait = ms => new Promise(r => setTimeout(r, ms)), dots = () => { const n = Math.max(0, Math.ceil(left / total * 5)); $('.dots').innerHTML = [0, 1, 2, 3, 4].map(i => `<i class="${i < n ? 'on' : ''}"></i>`).join(''); };
    const held = () => el.matches(':hover') || el.contains(document.activeElement) || performance.now() < touched;
    const leave = async me => { clearInterval(tick); phase('leave'); if (el.contains(document.activeElement)) document.activeElement.blur(); touched = 0; el.classList.remove('open', 'held'); await wait(380); if (me !== run) return; el.classList.remove('up'); await wait(340); if (me === run) { resolve?.(); resolve = null; } };
    const show = (k, { secs = 5, ask = false } = {}) => new Promise(async done => {
      const me = ++run; clearInterval(tick); resolve?.(); resolve = done;
      if (el.classList.contains('up')) { el.classList.remove('open', 'up', 'held'); await wait(260); if (me !== run) return; }
      $('.pic').innerHTML = scene(k); [$('strong').textContent, $('.in span').textContent] = info[k].card; el.style.setProperty('--c', G[k][0]); el.classList.toggle('ask', ask); total = left = secs * 1000; dots();
      void el.offsetWidth; el.classList.add('up'); phase('up', k); await wait(560); if (me !== run) return;
      el.classList.add('open'); phase('act', k); last = performance.now();
      tick = setInterval(() => { const n = performance.now(), d = Math.min(n - last, 300), h = held(); last = n; el.classList.toggle('held', h); if (h || document.hidden) return; left -= d; dots(); if (left <= 0) leave(me); }, 100); });
    el.querySelectorAll('button').forEach(b => b.onclick = () => leave(run)); el.addEventListener('pointerup', e => { if (e.pointerType !== 'mouse') touched = performance.now() + 4000; });
    return { show, ask: on => el.classList.toggle('ask', on), get busy() { return el.classList.contains('up'); } }; };
  return { G, keys, info, rows, icon, who, scene, card, rect };
})();
