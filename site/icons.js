// Icons: the app's own pixel ones for its sidebar, and plain line ones (Lucide, ISC licence).
const Icons = (() => {
  const pixel = {
    today: ['#FF9500', '......XX......|......XX......|..X........X..|...X.XXXX.X...|....XXXXXX....|...XXXXXXXX...|XX.XXXXXXXX.XX|XX.XXXXXXXD.XX|...XXXXXXXD...|....XXXXDD....|...X.XDDD.X...|..X........X..|......XX......|......XX......'],
    reminders: ['#007AFF', '......XX......|.....XXXX.....|....XXXXXX....|...XXXXXXXX...|...XXXXXXXX...|...XXXXXXXX...|...XXXXXXXD...|...XXXXXXXD...|..XXXXXXXXXD..|..XXXXXXXXXD..|.XXXXXXXXXXXX.|.DDDDDDDDDDDD.|.....XXXX.....|......DD......'],
    schedule: ['#FF3B30', '...X......X...|...X......X...|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.X..........X.|.X.XX.XX.XX.X.|.X.XX.XX.XX.X.|.X..........X.|.X.XX.XX....X.|.X.XX.XX....X.|.X..........X.|.XXXXXXXXXXXX.|..............'],
    habits: ['#2FBF55', '..............|..XXXXXXXXXX..|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.XXXXXXXX..XX.|.XXXXXXX...XX.|.XX.XXX...XXX.|.XX..X...XXXX.|.XX.....XXXXX.|.XXX...XXXXXX.|.XXXX.XXXXXXX.|.DXXXXXXXXXXD.|..DDDDDDDDDD..|..............'],
    report: ['#AF52DE', '..............|.........XXXX.|.........XXXD.|.........XXXD.|.....XXXXXXXD.|.....XXXDXXXD.|.....XXXDXXXD.|.XXXXXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.DDDDDDDDDDDD.|..............'],
    settings: ['#8E8E93', '......XX......|..X..XXXX..X..|.XXXXXXXXXXXX.|..XXXXXXXXXX..|...XXX..XXX...|..XXX....XXD..|XXXX......XXXX|XXXX......XXDD|..XXX....XXD..|...XXX..XXD...|..XXXXXXXXDD..|.XXXXXXXXXDDD.|..X..XXDD..D..|......DD......']
  };
  const line = {
    keyboard: '<rect x="2" y="4" width="20" height="16" rx="2"/><path d="M6 8h.01M10 8h.01M14 8h.01M18 8h.01M8 12h.01M12 12h.01M16 12h.01M7 16h10"/>',
    video: '<path d="m16 13 5.2 3.5a.5.5 0 0 0 .8-.4V7.9a.5.5 0 0 0-.8-.4L16 10.5"/><rect x="2" y="6" width="14" height="12" rx="2"/>',
    play: '<path d="M6 4.5v15a1 1 0 0 0 1.5.9l12-7.5a1 1 0 0 0 0-1.8l-12-7.5a1 1 0 0 0-1.5.9Z"/>',
    moon: '<path d="M20.9 13.5A9 9 0 1 1 10.5 3.1 7 7 0 0 0 20.9 13.5Z"/>',
    bell: '<path d="M10.3 21a2 2 0 0 0 3.4 0M3.3 15.3A1 1 0 0 0 4 17h16a1 1 0 0 0 .7-1.7C19.4 14 18 12.5 18 8A6 6 0 0 0 6 8c0 4.5-1.4 6-2.7 7.3"/>',
    book: '<path d="M12 7v14M3 18a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h5a4 4 0 0 1 4 4 4 4 0 0 1 4-4h5a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-6a3 3 0 0 0-3 3 3 3 0 0 0-3-3Z"/>',
    person: '<circle cx="12" cy="4.5" r="1.5"/><path d="m9 20 3-6 3 6M6 9l6 2 6-2M12 11v3"/>',
    leaf: '<path d="M11 20A7 7 0 0 1 9.8 6.100C15.5 5 17 4.5 19 2c1 2 2 4.2 2 8 0 5.5-4.8 10-10 10ZM2 21c0-3 1.9-5.4 5.1-6C9.5 14.5 12 13 13 12"/>',
    drop: '<path d="M12 22a7 7 0 0 0 7-7c0-2-1-3.9-3-5.500S12.5 5 12 2.500c-.5 2.5-2 5.4-4 7S5 13 5 15a7 7 0 0 0 7 7Z"/>',
    check: '<path d="M20 6 9 17l-5-5"/>', down: '<path d="m6 9 6 6 6-6"/>', plus: '<path d="M5 12h14M12 5v14"/>', x: '<path d="M18 6 6 18M6 6l12 12"/>',
    gear: '<path d="M12.2 2h-.400a2 2 0 0 0-2 2v.200a2 2 0 0 1-1 1.700l-.4.300a2 2 0 0 1-2 0l-.2-.100a2 2 0 0 0-2.7.700l-.2.400a2 2 0 0 0 .7 2.700l.2.100a2 2 0 0 1 1 1.700v.500a2 2 0 0 1-1 1.800l-.2.100a2 2 0 0 0-.7 2.700l.2.400a2 2 0 0 0 2.7.700l.2-.100a2 2 0 0 1 2 0l.4.300a2 2 0 0 1 1 1.700v.200a2 2 0 0 0 2 2h.400a2 2 0 0 0 2-2v-.200a2 2 0 0 1 1-1.700l.4-.300a2 2 0 0 1 2 0l.2.100a2 2 0 0 0 2.7-.700l.2-.400a2 2 0 0 0-.7-2.700l-.2-.100a2 2 0 0 1-1-1.700v-.500a2 2 0 0 1 1-1.800l.2-.100a2 2 0 0 0 .7-2.700l-.2-.400a2 2 0 0 0-2.7-.700l-.2.100a2 2 0 0 1-2 0l-.4-.300a2 2 0 0 1-1-1.700V4a2 2 0 0 0-2-2Z"/><circle cx="12" cy="12" r="3"/>'
  };
  const fill = {
    mac: '<path d="M17.050 12.700c0-2.4 2-3.6 2.1-3.7-1.1-1.7-2.9-1.9-3.5-1.9-1.5-.2-2.9.9-3.7.9-.8 0-1.9-.9-3.2-.8-1.6 0-3.1.9-4 2.4-1.7 3-.4 7.3 1.2 9.7.8 1.2 1.8 2.5 3 2.4 1.2 0 1.7-.8 3.2-.800s1.9.8 3.2.800c1.3 0 2.2-1.2 3-2.3.9-1.4 1.3-2.7 1.3-2.700s-2.6-1-2.6-4ZM14.6 5.400c.7-.8 1.1-1.9 1-3-1 0-2.1.6-2.8 1.4-.6.7-1.2 1.9-1 3 1 .1 2.1-.6 2.8-1.400Z"/>',
    windows: '<path d="M3 3h8.500v8.500H3zM12.5 3H21v8.500h-8.500zM3 12.500h8.500V21H3zM12.5 12.500H21V21h-8.500z"/>'
  };
  const svg = (inner, attrs, cls) => `<svg class="i ${cls}" viewBox="0 0 24 24" ${attrs} aria-hidden="true">${inner}</svg>`;
  return {
    line: (k, cls = '') => svg(line[k], 'fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"', cls),
    fill: (k, cls = '') => svg(fill[k], 'fill="currentColor"', cls),
    /** A white pixel icon on its coloured tile. */
    tile: k => { const [tint, rows] = pixel[k]; let o = ''; rows.split('|').forEach((r, y) => [...r].forEach((c, x) => { if (c !== '.') o += `<rect x="${x}" y="${y}" width="1.020" height="1.020"${c === 'D' ? ' opacity=".7"' : ''}/>`; })); return `<span class="tile" style="background:${tint}"><svg viewBox="0 0 14 14" fill="#fff" shape-rendering="crispEdges" aria-hidden="true">${o}</svg></span>`; }
  };
})();
