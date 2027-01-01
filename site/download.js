{
  const { $, $$, os, live, reveal, sendLink } = Site;

  // The visitor's own computer first, and larger
  const picks = $('#picks'), mine = $(`[data-for=${os}]`, picks);
  if (mine) { mine.classList.add('mine'); picks.prepend(mine); $$('.pick:not(.mine) .px', picks).forEach(b => b.classList.replace('sunbtn', 'cream')); } else picks.classList.add('even');
  if (os === 'phone') { $('#phone').hidden = false; $('#phone button').onclick = sendLink; }
  $$('canvas[data-scene]').forEach(c => live(c, c.dataset.scene, { top: 60 }));
  reveal('.gets .head, .pick, .gets .facts', '#none');

  // The buttons always get the newest files. The words follow from GitHub; without a connection to it, they stay as written.
  const size = b => b < 1e7 ? (b / 1e6).toFixed(1) + ' MB' : Math.round(b / 1e6) + ' MB';
  fetch('https://api.github.com/repos/uxshihab/Dayglim/releases/latest').then(r => r.ok ? r.json() : null).then(r => {
    if (!r) return;
    $('#now').textContent = r.tag_name.replace(/^v/, ''); $('#when').textContent = new Date(r.published_at).toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' });
    for (const [kind, name] of [['mac', 'Dayglim.dmg'], ['windows', 'Dayglim-Setup.exe']]) { const a = r.assets.find(x => x.name === name); if (a) $(`[data-size=${kind}]`).textContent = size(a.size); }
  }).catch(() => {});
}
