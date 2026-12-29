// nflinsight: reads data/site_data.json (or a look-back week from data/weeks/) and draws every tab.
// Everything runs in the visitor's browser; nothing is sent anywhere.
(async function () {
  const $ = (id) => document.getElementById(id);
  const getJSON = async (path) => {
    const res = await fetch(path, { cache: 'no-cache' });
    if (!res.ok) throw new Error(res.status);
    return res.json();
  };
  let data;
  try {
    data = await getJSON('data/site_data.json');
  } catch (e) {
    $('updated').textContent = 'The data file could not be loaded.';
    return;
  }

  // Week menu: the current week, or a look-back at an earlier week (?week=N). A look-back
  // shows the site as it stood going into that week, with that week's final scores.
  const thisWeek = data.through_week + 1;
  const asked = parseInt(new URLSearchParams(location.search).get('week'), 10);
  let lookback = false, missing = false;
  if (asked >= 1 && asked < thisWeek) {
    try {
      data = await getJSON(`data/weeks/week_${String(asked).padStart(2, '0')}.json`);
      lookback = true;
    } catch (e) { missing = true; }
  }
  const weekSel = $('week-pick');
  for (let w = thisWeek; w >= 1; w--) weekSel.append(new Option(w === thisWeek ? `Week ${w} (this week)` : `Week ${w}`, String(w)));
  weekSel.value = String(lookback ? asked : thisWeek);
  weekSel.addEventListener('change', () => {
    const u = new URL(location.href);
    if (+weekSel.value === thisWeek) u.searchParams.delete('week'); else u.searchParams.set('week', weekSel.value);
    location.href = u.toString();
  });

  const teams = [...data.teams].sort((a, b) => a.name.localeCompare(b.name));
  const byTeam = Object.fromEntries(data.teams.map((t) => [t.team, t]));
  const defs = data.metric_defs;
  const gen = new Date(data.generated_utc);
  const wk = data.through_week + 1;
  let status = lookback
    ? `Look-back: ${data.season} Week ${wk}, as it stood going into that week` +
      (data.through_week > 0 ? ` (team stats through Week ${data.through_week}).` : '.') +
      ' Matchup menus show the final scores.'
    : (missing ? `Week ${asked} isn't available, so this is the current week. ` : '') +
      `${data.season} regular season, team stats through Week ${data.through_week}. ` +
      `Updated ${gen.toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' })}.`;
  // Going into Week 1 there are no games yet, so stats and records are last season's
  if (data.stats_season && data.stats_season !== data.season)
    status += ` Team stats, records and the Elo chart's history are from the full ${data.stats_season} regular season.` +
      ` Starting Elo ratings, playoff odds and matchups are ${data.season}'s. Offseason roster and coaching changes` +
      ` mean last season's numbers are only a starting point.`;
  // A few games is a small sample: one blowout moves a team's numbers a lot
  else if (data.through_week >= 1 && data.through_week <= 4)
    status += ` Early season: each team has played at most ${data.through_week} game${data.through_week > 1 ? 's' : ''},` +
      ` so these numbers swing a lot from week to week.`;
  $('updated').textContent = status;
  // PFR charting can trail play-by-play by a few days; say so on the pressure chart when it does
  if (data.pressure_through_week && data.pressure_through_week < data.through_week)
    $('prs-through').textContent = ` (through Week ${data.pressure_through_week})`;

  // Values come in different units, so each format has its own display
  const fmt = {
    epa: (v) => (Math.abs(v) < 5e-4 ? '0.000' : (v > 0 ? '+' : '−') + Math.abs(v).toFixed(3)),
    pct: (v) => (v * 100).toFixed(1) + '%',
    pts: (v) => v.toFixed(1),
    dec1: (v) => v.toFixed(1),
    dec2: (v) => v.toFixed(2),
    pts_signed: (v) => (v >= 0 ? '+' : '−') + Math.abs(v).toFixed(1),
    rating: (v) => v.toFixed(1),
    cpoe: (v) => (v >= 0 ? '+' : '−') + Math.abs(v).toFixed(1),
    elo: (v) => Math.round(v).toString(),
    pct3: (v) => v.toFixed(3).replace(/^0/, ''),   // win-percentage style: .514
  };
  // Early in a season some measures can't be worked out yet (a team with no wins has no
  // strength of victory), so their values are null: show a dash, never a made-up zero
  for (const k of Object.keys(fmt)) { const f = fmt[k]; fmt[k] = (v) => (v == null ? '—' : f(v)); }
  const rankText = (r) => (r == null ? '—' : '#' + r);
  // Odds: never show a flat 0% or 100% unless it truly happened in every (or no) simulation
  const pctOdds = (p) => (p === 0 ? '—' : p === 1 ? '100%' : p < 0.005 ? '<1%' : p > 0.995 ? '>99%' : Math.round(p * 100) + '%');
  const zText = (z) => (z == null ? '—' : (z >= 0 ? '+' : '−') + Math.abs(z).toFixed(2));
  const zClass = (z) => (z >= 0.5 ? 'good' : z <= -0.5 ? 'bad' : 'muted');
  const el = (tag, props = {}, ...kids) => {
    const n = document.createElement(tag);
    for (const [k, v] of Object.entries(props)) (k === 'class' ? (n.className = v) : (n[k] = v));
    for (const c of kids) n.append(c);
    return n;
  };

  // The week's games for the matchup menus; value = "AWAY-HOME"
  const games = data.matchups || [];
  const fillMatchups = (sel) => {
    sel.append(new Option(games.length ? `Week ${games[0].week} games…` : 'No upcoming games', ''));
    for (const g of games) {
      const day = new Date(g.date + 'T12:00:00').toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' });
      const label = g.away_score != null && g.home_score != null
        ? `${g.away} ${g.away_score} @ ${g.home} ${g.home_score} (${day}, final)` : `${g.away} @ ${g.home} (${day})`;
      sel.append(new Option(label, `${g.away}-${g.home}`));
    }
    sel.disabled = !games.length;
  };

  // ---- Tabs ----
  const tabs = [['tab-compare', 'panel-compare', '#compare'], ['tab-table', 'panel-table', '#table'], ['tab-odds', 'panel-odds', '#odds'], ['tab-chart', 'panel-chart', '#chart']];
  let drawChart = () => {};   // set below; the chart needs its box visible to measure width
  const openTab = (which) => {
    for (const [t, p, h] of tabs) {
      const on = t === which;
      $(t).setAttribute('aria-selected', on);
      $(p).hidden = !on;
      if (on) history.replaceState(null, '', location.search + h);
    }
    if (which === 'tab-chart') drawChart();
  };
  for (const [t] of tabs) $(t).addEventListener('click', () => openTab(t));

  // ---- Compare teams ----
  const selA = $('team-a'), selB = $('team-b'), selView = $('view'), selMatchA = $('match-a');
  fillMatchups(selMatchA);
  selB.append(new Option('— none —', ''));
  for (const t of teams) {
    selA.append(new Option(`${t.name} (${t.record})`, t.team));
    selB.append(new Option(`${t.name} (${t.record})`, t.team));
  }
  // Look-back files built before a group existed (Rushing, added Week 16) have no measures for it
  for (const s of [selView, $('lt-view')])
    for (const o of [...s.options]) if (o.value !== 'Overview' && !defs.some((d) => d.group === o.value)) o.remove();
  const params = new URLSearchParams(location.search);
  selA.value = byTeam[params.get('a')] ? params.get('a') : teams[0].team;
  selB.value = byTeam[params.get('b')] ? params.get('b') : '';
  if ([...selView.options].some((o) => o.value === params.get('view'))) selView.value = params.get('view');

  const card = (t) => {
    const c = t.composite;
    const cell = (lab, x) => el('div', {}, el('div', { class: 'lab', textContent: lab }),
      el('div', { class: 'rk', textContent: '#' + x.rank }),
      el('div', { class: 'sc ' + zClass(x.score), textContent: 'avg z-score ' + zText(x.score) }));
    return el('div', { class: 'card' },
      el('h2', { textContent: t.name }),
      el('div', { class: 'meta', textContent: `${t.record} win-loss · ${t.spread_record} against the spread · ${t.division} · Elo ${Math.round(t.metrics.elo.value)} · Playoffs ${pctOdds(t.playoff_odds.playoffs)}` }),
      el('div', { class: 'comp' }, cell('Offense', c.offense), cell('Defense', c.defense), cell('Overall', c.overall)));
  };

  // Which measures each "Show" choice lists (shared by Compare and League table)
  const OVERVIEW = ['elo', 'margin', 'off_epa', 'def_epa', 'adj_off_epa', 'adj_def_epa', 'off_rating', 'pf', 'pa'];
  const viewDefs = (view) => (view === 'Overview'
    ? OVERVIEW.map((k) => defs.find((d) => d.key === k)).filter(Boolean)
    : defs.filter((d) => d.group === view || (view === 'Record' && d.key === 'margin')));

  const drawCompare = () => {
    const list = [byTeam[selA.value], byTeam[selB.value]].filter(Boolean);
    $('team-cards').replaceChildren(...list.map(card));
    const view = selView.value;
    const shown = viewDefs(view);
    // Passing and Rushing mix both sides of the ball: show offense and defense as two stacked tables
    const split = view === 'Passing' || view === 'Rushing';
    const parts = split
      ? [[view + ' offense', shown.filter((d) => d.key.startsWith('off_'))],
         [view + ' defense', shown.filter((d) => d.key.startsWith('def_'))]]
      : [['', shown]];
    const tables = parts.map(([title, rows]) => {
      const head1 = el('tr', { class: 'grp' }, el('th', { class: 'sect', textContent: title }));
      const head2 = el('tr', {}, el('th', { textContent: 'Measure' }));
      for (const t of list) {
        head1.append(el('th', { colSpan: 3, textContent: t.team }));
        head2.append(el('th', { textContent: 'Value' }), el('th', { textContent: 'Z-score' }), el('th', { textContent: 'Rank' }));
      }
      const body = el('tbody');
      for (const d of rows) {
        const tr = el('tr', {}, el('td', { textContent: d.label }));
        for (const t of list) {
          const m = t.metrics[d.key];
          tr.append(el('td', { textContent: fmt[d.format](m.value) }),
            el('td', { class: d.key === 'sos' ? 'muted' : zClass(m.z), textContent: zText(m.z) }),
            el('td', { textContent: rankText(m.rank) }));
        }
        body.append(tr);
      }
      return el('table', { class: 'data' }, el('thead', {}, head1, head2), body);
    });
    $('metric-tables').replaceChildren(...tables);
    const q = new URLSearchParams({ a: selA.value, view });
    if (selB.value) q.set('b', selB.value);
    if (lookback) q.set('week', asked);   // keep a look-back in the address, so links and refreshes stay on it
    history.replaceState(null, '', '?' + q.toString() + location.hash);
  };
  // Keep the matchup menu in step: it shows a game only while the two teams are that game
  const syncMatchA = () => { const v = `${selA.value}-${selB.value}`; selMatchA.value = games.some((g) => `${g.away}-${g.home}` === v) ? v : ''; };
  selMatchA.addEventListener('change', () => {
    if (!selMatchA.value) return;
    [selA.value, selB.value] = selMatchA.value.split('-');
    drawCompare();
  });
  for (const s of [selA, selB]) s.addEventListener('change', () => { syncMatchA(); drawCompare(); });
  selView.addEventListener('change', drawCompare);
  syncMatchA();
  drawCompare();

  // ---- League table: all teams, sortable by any column ----
  const ltView = $('lt-view'), ltGroup = $('lt-group');
  for (const c of ['AFC', 'NFC']) ltGroup.append(new Option(c, 'conf:' + c));
  for (const dv of [...new Set(data.teams.map((t) => t.division))].sort()) ltGroup.append(new Option(dv, 'div:' + dv));
  let ltSort = null, ltDir = 1;   // ltSort = metric key or composite name; ltDir 1 = best first
  const COMPOSITES = [['c_overall', 'Overall (avg z)', 'overall'], ['c_offense', 'Offense (avg z)', 'offense'], ['c_defense', 'Defense (avg z)', 'defense']];
  const drawLeague = () => {
    const view = ltView.value, g = ltGroup.value;
    // Each column: id, heading, rank getter (1 = best), cell text, z for color
    const cols = (view === 'Overview' ? COMPOSITES.map(([id, lab, k]) => ({
      id, lab, rank: (t) => t.composite[k].rank, text: (t) => zText(t.composite[k].score), z: (t) => t.composite[k].score })) : [])
      .concat(viewDefs(view).map((d) => ({ id: d.key, lab: d.label, rank: (t) => t.metrics[d.key].rank,
        text: (t) => fmt[d.format](t.metrics[d.key].value), z: (t) => (d.key === 'sos' ? 0 : t.metrics[d.key].z) })));
    if (!cols.some((c) => c.id === ltSort)) { ltSort = cols[0].id; ltDir = 1; }
    const sc = cols.find((c) => c.id === ltSort);
    const list = data.teams.filter((t) => !g || (g.startsWith('conf:') ? t.conf === g.slice(5) : t.division === g.slice(4)))
      // Teams with no value yet stay at the bottom in either direction
      .sort((a, b) => (sc.rank(a) == null) - (sc.rank(b) == null) || ltDir * (sc.rank(a) - sc.rank(b)) || a.team.localeCompare(b.team));
    const head = el('tr', {}, el('th', { textContent: '#' }), el('th', { textContent: 'Team', class: 'tmh' }), el('th', { textContent: 'Record' }));
    head.lastChild.style.cursor = 'default';
    for (const c of cols) {
      const th = el('th', { textContent: c.lab + (c.id === ltSort ? (ltDir === 1 ? ' ↓' : ' ↑') : ''), title: 'Sort by ' + c.lab,
        class: c.id === ltSort ? 'sorted' : '' });
      th.setAttribute('aria-sort', c.id === ltSort ? (ltDir === 1 ? 'descending' : 'ascending') : 'none');
      th.addEventListener('click', () => { if (ltSort === c.id) ltDir = -ltDir; else { ltSort = c.id; ltDir = 1; } drawLeague(); });
      head.append(th);
    }
    const body = el('tbody');
    list.forEach((t, i) => {
      const a = el('a', { href: `?a=${t.team}#compare`, textContent: t.name });
      a.addEventListener('click', (ev) => { ev.preventDefault(); selA.value = t.team; syncMatchA(); drawCompare(); openTab('tab-compare'); });
      const tr = el('tr', {}, el('td', { class: 'rk', textContent: i + 1 }), el('td', { class: 'tm' }, a), el('td', { textContent: t.record }));
      for (const c of cols) tr.append(el('td', { class: zClass(c.z(t)), textContent: c.text(t), title: c.rank(t) == null ? 'Not enough games yet' : `#${c.rank(t)} of 32` }));
      body.append(tr);
    });
    $('league-table').replaceChildren(el('thead', {}, head), body);
  };
  ltView.addEventListener('change', drawLeague);
  ltGroup.addEventListener('change', drawLeague);
  drawLeague();

  // ---- Playoff odds: one conference at a time, sortable like the League table ----
  const poConf = $('po-conf');
  const PO_COLS = [['playoffs', 'Make playoffs'], ['division', 'Win division'], ['top_seed', '#1 seed (bye)'],
                   ['conference', 'Win conference'], ['super_bowl', 'Win Super Bowl']];
  let poSort = 'playoffs', poDir = 1;
  $('po-note').textContent = `From ${data.playoff_sims.toLocaleString()} simulations of the rest of the ${data.season} season, starting from each team's current Elo rating. ` +
    'Only the top seed in each conference gets a first-round bye. "—" means it never happened in any simulation; "100%" means it happened in every one (a clinch is likely but not confirmed).';
  const drawOdds = () => {
    const list = data.teams.filter((t) => t.conf === poConf.value)
      .sort((a, b) => poDir * (b.playoff_odds[poSort] - a.playoff_odds[poSort]) || b.metrics.win_pct.value - a.metrics.win_pct.value);
    const head = el('tr', {}, el('th', { textContent: 'Team', class: 'tmh' }), el('th', { textContent: 'Record' }), el('th', { textContent: 'Division' }));
    for (const th of head.children) th.style.cursor = 'default';
    for (const [k, lab] of PO_COLS) {
      const th = el('th', { textContent: lab + (k === poSort ? (poDir === 1 ? ' ↓' : ' ↑') : ''), class: k === poSort ? 'sorted' : '', title: 'Sort by ' + lab });
      th.addEventListener('click', () => { if (poSort === k) poDir = -poDir; else { poSort = k; poDir = 1; } drawOdds(); });
      head.append(th);
    }
    const body = el('tbody');
    for (const t of list) {
      const a = el('a', { href: `?a=${t.team}#compare`, textContent: t.name });
      a.addEventListener('click', (ev) => { ev.preventDefault(); selA.value = t.team; syncMatchA(); drawCompare(); openTab('tab-compare'); });
      const tr = el('tr', {}, el('td', { class: 'tm' }, a), el('td', { textContent: t.record }), el('td', { class: 'muted', textContent: t.division.replace(/^(AFC|NFC) /, '') }));
      for (const [k] of PO_COLS) {
        const p = t.playoff_odds[k];
        tr.append(el('td', { class: p >= 0.75 ? 'good' : p < 0.05 ? 'muted' : '', textContent: pctOdds(p) }));
      }
      body.append(tr);
    }
    $('odds-table').replaceChildren(el('thead', {}, head), body);
  };
  poConf.addEventListener('change', drawOdds);
  drawOdds();

  // ---- Playoff picture: four groups, plus what next week's results would settle ----
  const hasPicture = data.teams.every((t) => t.playoff_status);   // files built before it was added don't have it
  $('picture').hidden = !hasPicture;
  const PIC_GROUPS = [['clinched', 'Clinched', 'In the playoffs, whatever happens.'],
                      ['in', 'In position', 'Would be in if the season ended today.'],
                      ['hunt', 'In the hunt', 'Outside the top 7, but still alive.'],
                      ['eliminated', 'Eliminated', 'Out of the running.']];
  const PIC_GOALS = [['top_seed', 'the #1 seed'], ['division', 'the division'], ['playoffs', 'a playoff spot']];
  // One result, told from the side of the team it matters for: "a win over BAL", "PIT losing to TEN"
  const describe = (g, team, goal) => {
    if (g.winner === team) return `a win over ${g.loser}`;
    if (g.loser === team) return `a loss to ${g.winner}`;
    const rival = (r, test) => byTeam[r].conf === byTeam[team].conf && test(byTeam[r].playoff_status);
    for (const test of [(p) => goal !== 'playoffs' && p[goal] === 'alive', (p) => p.playoffs === 'alive']) {
      const w = rival(g.winner, test), l = rival(g.loser, test);
      if (w && !l) return `${g.winner} beating ${g.loser}`;
      if (l && !w) return `${g.loser} losing to ${g.winner}`;
    }
    return `${g.winner} beating ${g.loser}`;
  };
  const paths = (team, goal, outcome) => (data.playoff_scenarios || [])
    .filter((s) => s.team === team && s.goal === goal && s.outcome === outcome)
    // A team's own result first, then the shortest path
    .sort((a, b) => b.games.some((g) => [g.winner, g.loser].includes(team)) - a.games.some((g) => [g.winner, g.loser].includes(team)) || a.games.length - b.games.length)
    .map((s) => [...s.games].sort((a, b) => [b.winner, b.loser].includes(team) - [a.winner, a.loser].includes(team))
      .map((g) => describe(g, team, goal)).join(' and '));
  const drawPicture = () => {
    if (!hasPicture) return;
    const next = data.through_week + 1;
    $('pic-head').textContent = `${poConf.value} playoff picture going into Week ${next}`;
    $('pic-groups').replaceChildren(...PIC_GROUPS.map(([key, title, sub]) => {
      const list = data.teams.filter((t) => t.conf === poConf.value && t.playoff_status.group === key)
        .sort((a, b) => a.playoff_status.conf_rank - b.playoff_status.conf_rank);
      const ul = el('ul');
      for (const t of list) {
        const p = t.playoff_status;
        const won = p.top_seed === 'clinched' ? 'Won the #1 seed' : p.division === 'clinched' ? 'Won the division' : '';
        const li = el('li', {}, el('span', { class: 'seed', hidden: key === 'eliminated', textContent: key === 'clinched' || key === 'in' ? p.conf_rank : '' }),
          el('b', { textContent: t.name }), el('span', { class: 'muted', textContent: ` ${t.record}` }), won ? el('span', { class: 'tag', textContent: won }) : '');
        const seen = new Set();
        for (const [goal, label] of PIC_GOALS) {
          // Winning the division already means a playoff spot, so don't list the same path twice
          const ways = paths(t.team, goal, 'clinched').filter((w) => !seen.has(w));
          ways.forEach((w) => seen.add(w));
          if (ways.length) li.append(el('div', { class: 'path' }, el('span', { class: 'good', textContent: `Clinches ${label} with ` }), ways.join(', or ') + '.'));
        }
        const outs = paths(t.team, 'playoffs', 'eliminated');
        if (outs.length) li.append(el('div', { class: 'path' }, el('span', { class: 'bad', textContent: 'Out with ' }), outs.join(', or ') + '.'));
        ul.append(li);
      }
      return el('div', { class: key === 'eliminated' ? 'card out' : 'card' }, el('h2', { textContent: title }), el('div', { class: 'meta', textContent: sub }), list.length ? ul : el('p', { class: 'muted', textContent: 'No teams.' }));
    }));
    $('pic-note').textContent = 'Numbers show each team\'s current playoff seed; the top 7 in each conference get in. ' +
      ((data.playoff_scenarios || []).length ? `The scenarios cover Week ${next} wins and losses, with up to three results combined. Ties, and longer combinations, can open other paths. ` : '') +
      'Worked out with the NFL tiebreakers using nflseedR.';
  };
  poConf.addEventListener('change', drawPicture);
  drawPicture();

  // ---- Offense vs defense chart ----
  const NS = 'http://www.w3.org/2000/svg';
  const svgEl = (tag, attrs = {}, text) => {
    const n = document.createElementNS(NS, tag);
    for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, v);
    if (text != null) n.textContent = text;
    return n;
  };
  const selPeriod = $('chart-period'), selHi = $('chart-team'), selMeasure = $('chart-measure'), svg = $('od-chart'), tip = $('chart-tip');
  // Each measure: offense key, defense key, last-4 keys, axis words, value format, tick steps
  const MEASURES = {
    epa: { off: 'off_epa', def: 'def_epa', l4: ['off_l4', 'def_l4'], name: 'EPA per play', fmt: fmt.epa,
           steps: [0.01, 0.02, 0.025, 0.05, 0.1], unit: '' },
    adj: { off: 'adj_off_epa', def: 'adj_def_epa', l4: ['adj_off_l4', 'adj_def_l4'], name: 'EPA per play (opp.-adjusted)', fmt: fmt.epa, tip: fmt.epa,
           steps: [0.01, 0.02, 0.025, 0.05, 0.1] },
    pts: { off: 'pf', def: 'pa', l4: ['pf_l4', 'pa_l4'], name: 'Points per game', fmt: (v) => v.toFixed(0), steps: [1, 2, 5, 10], unit: '' },
    dsr: { off: 'off_dsr', def: 'def_dsr', l4: ['off_dsr_l4', 'def_dsr_l4'], name: 'Drive success rate', fmt: (v) => (v * 100).toFixed(0) + '%',
           steps: [0.01, 0.02, 0.05, 0.1], unit: '' },   // whole-percent steps so labels never round
    rating: { off: 'off_rating', def: 'def_rating', l4: ['off_rating_l4', 'def_rating_l4'], name: 'Passer rating',
              fmt: (v) => v.toFixed(0), tip: fmt.rating, steps: [1, 2, 5, 10, 20] },
    epa_db: { off: 'off_epa_db', def: 'def_epa_db', l4: ['off_epa_db_l4', 'def_epa_db_l4'], name: 'EPA per dropback',
              fmt: fmt.epa, tip: fmt.epa, steps: [0.01, 0.02, 0.05, 0.1, 0.2] },
    cpoe: { off: 'off_cpoe', def: 'def_cpoe', l4: ['off_cpoe_l4', 'def_cpoe_l4'], name: 'Completion % over expected',
            fmt: (v) => (Math.abs(v) < 1e-9 ? '0' : (v > 0 ? '+' : '−') + Math.abs(v).toFixed(0)), tip: fmt.cpoe, steps: [1, 2, 5, 10] },
    rush_epa: { off: 'off_rush_epa', def: 'def_rush_epa', l4: ['off_rush_epa_l4', 'def_rush_epa_l4'], name: 'Rush EPA per play',
                fmt: fmt.epa, tip: fmt.epa, steps: [0.01, 0.02, 0.05, 0.1, 0.2] },
    rush_ypg: { off: 'off_rush_ypg', def: 'def_rush_ypg', l4: ['off_rush_ypg_l4', 'def_rush_ypg_l4'], name: 'Rushing yards per game',
                fmt: (v) => v.toFixed(0), tip: fmt.dec1, steps: [5, 10, 20, 50] },
    // Pressure runs the other way on both sides (less allowed, more generated = better), so both axes flip
    prs: { off: 'off_prs', def: 'def_prs', l4: ['off_prs_l4', 'def_prs_l4'], name: 'Pressure rate', flip: true,
           fmt: (v) => (v * 100).toFixed(0) + '%', tip: fmt.pct, steps: [0.01, 0.02, 0.05, 0.1],
           xTitle: 'Pass protection: pressure rate allowed (better →)', yTitle: 'Pass rush: pressure rate generated (better ↑)',
           offWord: 'QB pressured', defWord: 'pressured opposing QB', note: 'chart-note-prs',
           quads: ['Good protection, good pass rush', 'Poor protection, good pass rush', 'Good protection, poor pass rush', 'Poor protection, poor pass rush'] },
  };
  for (const t of teams) selHi.append(new Option(t.name, t.team));
  const selMatchC = $('match-c');
  fillMatchups(selMatchC);
  // Teams to highlight: both teams of the chosen game, or the one chosen team
  const hiTeams = () => (selMatchC.value ? selMatchC.value.split('-') : selHi.value ? [selHi.value] : []);

  // A greyed-out menu says why: the first option reads "Full season only" with a tooltip
  const setPeriod = (on, why) => {
    selPeriod.disabled = !on;
    if (!on) selPeriod.value = 'season';
    selPeriod.options[0].text = on ? 'Full season' : 'Full season only';
    selPeriod.title = on ? '' : 'Last 4 games isn\u2019t available: ' + why + '.';
  };
  drawChart = () => {
    const box = $('chart-box');
    const W = box.clientWidth;
    if (!W) return;   // hidden: drawn when its tab opens
    const H = Math.max(320, Math.min(640, Math.round(W * 0.72)));
    const m = { top: 20, right: 20, bottom: 52, left: 88 };
    const iw = W - m.left - m.right, ih = H - m.top - m.bottom;
    const isElo = selMeasure.value === 'elo';
    const M = isElo ? null : MEASURES[selMeasure.value];
    const noteId = isElo ? 'chart-note-elo' : (M.note || 'chart-note-od');
    for (const id of ['chart-note-od', 'chart-note-elo', 'chart-note-prs']) $(id).hidden = id !== noteId;
    if (isElo) { setPeriod(false, 'the Elo chart covers the whole season'); return drawElo(W); }
    // Look-back files built before a last-4 measure existed don't have it
    const hasL4 = !!M.l4 && M.l4.every((k) => data.teams[0].metrics[k]);
    setPeriod(hasL4, M.l4 ? 'this look-back week was built before it was added' : 'the opponent adjustment needs the full season of games');
    const [ok, dk] = selPeriod.value === 'l4' && M.l4 ? M.l4 : [M.off, M.def];
    const pts = data.teams.map((t) => ({ t, x: t.metrics[ok]?.value, y: t.metrics[dk]?.value }))
      .filter((p) => p.x != null && p.y != null);
    if (!pts.length) {   // e.g. opponent-adjusted EPA in the first weeks
      svg.setAttribute('viewBox', `0 0 ${W} 120`);
      svg.setAttribute('height', 120);
      svg.setAttribute('aria-label', 'Not enough games yet for this measure.');
      svg.replaceChildren(svgEl('text', { x: W / 2, y: 64, 'text-anchor': 'middle', class: 'axis-title' }, 'Not enough games yet for this measure'));
      return;
    }
    const pad = (lo, hi) => { const p = (hi - lo) * 0.08; return [lo - p, hi + p]; };
    const [x0, x1] = pad(Math.min(...pts.map((p) => p.x)), Math.max(...pts.map((p) => p.x)));
    const [y0, y1] = pad(Math.min(...pts.map((p) => p.y)), Math.max(...pts.map((p) => p.y)));
    // Better is always right and up. Defense axis flipped (less allowed sits higher), unless the measure flips both
    const sx = (v) => m.left + (M.flip ? x1 - v : v - x0) / (x1 - x0) * iw;
    const sy = (v) => m.top + (M.flip ? y1 - v : v - y0) / (y1 - y0) * ih;
    const tipFmt = M.tip || (selMeasure.value === 'dsr' ? fmt.pct : selMeasure.value === 'pts' ? fmt.pts : fmt.epa);
    const mean = (a) => a.reduce((s, v) => s + v, 0) / a.length;
    const mx = mean(pts.map((p) => p.x)), my = mean(pts.map((p) => p.y));

    svg.replaceChildren();
    svg.setAttribute('viewBox', `0 0 ${W} ${H}`);
    svg.setAttribute('height', H);
    const xTitle = M.xTitle || `Offense: ${M.name} →`, yTitle = M.yTitle || `Defense: ${M.name} allowed (better ↑)`;
    svg.setAttribute('aria-label', `Scatter of all 32 teams: ${xTitle} across, ${yTitle} up, ${selPeriod.value === 'l4' ? 'last 4 games' : 'full season'}.`);

    // Ticks: about 5 on each axis, at round steps
    const ticks = (lo, hi) => {
      const step = M.steps.find((s) => (hi - lo) / s <= 7) || M.steps[M.steps.length - 1];
      const out = []; for (let v = Math.ceil(lo / step) * step; v <= hi + 1e-9; v += step) out.push(+v.toFixed(3));
      return out;
    };
    const g = svgEl('g', { class: 'axis' });
    for (const v of ticks(x0, x1)) {
      g.append(svgEl('line', { x1: sx(v), x2: sx(v), y1: m.top + ih, y2: m.top + ih + 4 }));
      g.append(svgEl('text', { x: sx(v), y: m.top + ih + 19, 'text-anchor': 'middle', class: 'tick' }, M.fmt(v)));
    }
    for (const v of ticks(y0, y1)) {
      g.append(svgEl('line', { x1: m.left - 4, x2: m.left, y1: sy(v), y2: sy(v) }));
      g.append(svgEl('text', { x: m.left - 8, y: sy(v) + 5, 'text-anchor': 'end', class: 'tick' }, M.fmt(v)));
    }
    g.append(svgEl('line', { x1: m.left, x2: m.left + iw, y1: m.top + ih, y2: m.top + ih }));
    g.append(svgEl('line', { x1: m.left, x2: m.left, y1: m.top, y2: m.top + ih }));
    svg.append(g);
    svg.append(svgEl('text', { x: m.left + iw / 2, y: H - 6, 'text-anchor': 'middle', class: 'axis-title' }, xTitle));
    svg.append(svgEl('text', { x: 16, y: m.top + ih / 2, 'text-anchor': 'middle', class: 'axis-title',
      transform: `rotate(-90 16 ${m.top + ih / 2})` }, yTitle));
    svg.append(svgEl('line', { class: 'avg', x1: sx(mx), x2: sx(mx), y1: m.top, y2: m.top + ih }));
    svg.append(svgEl('line', { class: 'avg', x1: m.left, x2: m.left + iw, y1: sy(my), y2: sy(my) }));
    const q = (x, y, anchor, s) => svg.append(svgEl('text', { x, y, 'text-anchor': anchor, class: 'quad' }, s));
    const Q = M.quads || ['Good offense, good defense', 'Bad offense, good defense', 'Good offense, bad defense', 'Bad offense, bad defense'];
    q(m.left + iw - 6, m.top + 16, 'end', Q[0]);
    q(m.left + 6, m.top + 16, 'start', Q[1]);
    q(m.left + iw - 6, m.top + ih - 8, 'end', Q[2]);
    q(m.left + 6, m.top + ih - 8, 'start', Q[3]);

    // Labels sit beside their dots; nudge apart vertically where they would overlap
    const hs = hiTeams();
    const labs = pts.map((p) => ({ p, x: sx(p.x) + 8, y: sy(p.y) + 5 }));
    for (let pass = 0; pass < 40; pass++) {
      let moved = false;
      for (let i = 0; i < labs.length; i++) for (let j = i + 1; j < labs.length; j++) {
        const a = labs[i], b = labs[j];
        if (Math.abs(a.x - b.x) < 36 && Math.abs(a.y - b.y) < 15) {
          const d = (15 - Math.abs(a.y - b.y)) / 2 + 0.5, up = a.y <= b.y ? -1 : 1;
          a.y += up * d; b.y -= up * d; moved = true;
        }
      }
      if (!moved) break;
    }
    for (const l of labs) {
      const { t } = l.p, dim = hs.length && !hs.includes(t.team) ? ' dim' : '';
      const dot = svgEl('circle', { cx: sx(l.p.x), cy: sy(l.p.y), r: hs.includes(t.team) ? 7 : 5, fill: t.color,
        stroke: t.color2 || '#888', 'stroke-width': 1.5, class: dim.trim(), tabindex: 0 });
      const lab = svgEl('text', { x: l.x, y: l.y, class: 'lab' + dim }, t.team);
      const show = (ev) => {
        const r = box.getBoundingClientRect();
        tip.replaceChildren(el('b', { textContent: t.name }), el('br'),
          M.offWord ? `Offense: ${M.offWord} ${tipFmt(l.p.x)} (#${t.metrics[ok].rank})` : `Offense ${tipFmt(l.p.x)} (#${t.metrics[ok].rank})`, el('br'),
          M.defWord ? `Defense: ${M.defWord} ${tipFmt(l.p.y)} (#${t.metrics[dk].rank})` : `Defense ${tipFmt(l.p.y)} allowed (#${t.metrics[dk].rank})`);
        tip.hidden = false;
        const px = (ev.clientX ?? r.left + sx(l.p.x)) - r.left, py = (ev.clientY ?? r.top + sy(l.p.y)) - r.top;
        tip.style.left = Math.min(px + 12, W - tip.offsetWidth - 4) + 'px';
        tip.style.top = Math.max(py - tip.offsetHeight - 8, 0) + 'px';
      };
      const hide = () => { tip.hidden = true; };
      for (const n of [dot, lab]) {
        n.addEventListener('mousemove', show); n.addEventListener('mouseleave', hide);
        n.addEventListener('focus', show); n.addEventListener('blur', hide);
      }
      svg.append(dot, lab);
    }
  };
  // Elo over the season: one line per team; the highlighted team is drawn bold and labeled
  const drawElo = (W) => {
    const H = Math.max(320, Math.min(640, Math.round(W * 0.62)));
    const m = { top: 20, right: 56, bottom: 52, left: 88 };
    const iw = W - m.left - m.right, ih = H - m.top - m.bottom;
    const series = data.teams.map((t) => ({ t, pts: t.elo_history.map(([w, e]) => ({ w, e })) }));
    const all = series.flatMap((s) => s.pts);
    const wMin = Math.min(...all.map((p) => p.w)), wMax = Math.max(...all.map((p) => p.w));
    const eLo = Math.floor((Math.min(...all.map((p) => p.e)) - 10) / 50) * 50, eHi = Math.ceil((Math.max(...all.map((p) => p.e)) + 10) / 50) * 50;
    const sx = (w) => m.left + (w - wMin) / (wMax - wMin) * iw;
    const sy = (e) => m.top + (eHi - e) / (eHi - eLo) * ih;
    svg.replaceChildren();
    svg.setAttribute('viewBox', `0 0 ${W} ${H}`);
    svg.setAttribute('height', H);
    svg.setAttribute('aria-label', 'Line chart of every team\'s Elo rating by week this season.');
    const g = svgEl('g', { class: 'axis' });
    for (let w = wMin; w <= wMax; w++) {
      if ((w - wMin) % (iw < 500 ? 2 : 1)) continue;
      g.append(svgEl('line', { x1: sx(w), x2: sx(w), y1: m.top + ih, y2: m.top + ih + 4 }));
      g.append(svgEl('text', { x: sx(w), y: m.top + ih + 19, 'text-anchor': 'middle', class: 'tick' }, w === wMax ? 'Now' : String(w)));
    }
    for (let e = eLo; e <= eHi; e += 50) {
      g.append(svgEl('line', { x1: m.left - 4, x2: m.left, y1: sy(e), y2: sy(e) }));
      g.append(svgEl('text', { x: m.left - 8, y: sy(e) + 5, 'text-anchor': 'end', class: 'tick' }, String(e)));
    }
    g.append(svgEl('line', { x1: m.left, x2: m.left + iw, y1: m.top + ih, y2: m.top + ih }));
    g.append(svgEl('line', { x1: m.left, x2: m.left, y1: m.top, y2: m.top + ih }));
    svg.append(g);
    svg.append(svgEl('text', { x: m.left + iw / 2, y: H - 6, 'text-anchor': 'middle', class: 'axis-title' }, 'Week (rating entering the week)'));
    svg.append(svgEl('text', { x: 16, y: m.top + ih / 2, 'text-anchor': 'middle', class: 'axis-title',
      transform: `rotate(-90 16 ${m.top + ih / 2})` }, 'Elo rating'));
    svg.append(svgEl('line', { class: 'avg', x1: m.left, x2: m.left + iw, y1: sy(1505), y2: sy(1505) }));

    const hs = hiTeams();
    const isHi = (s) => hs.includes(s.t.team);
    const ordered = [...series].sort((a, b) => isHi(a) - isHi(b));   // highlighted on top
    for (const s of ordered) {
      const on = !hs.length || isHi(s);
      const d = s.pts.map((p, i) => `${i ? 'L' : 'M'}${sx(p.w).toFixed(1)},${sy(p.e).toFixed(1)}`).join('');
      const path = svgEl('path', { d, fill: 'none', stroke: s.t.color, 'stroke-width': isHi(s) ? 3.5 : 1.5,
        opacity: on ? (hs.length ? 1 : 0.75) : 0.12 });
      const last = s.pts[s.pts.length - 1];
      const show = (ev) => {
        const r = $('chart-box').getBoundingClientRect();
        tip.replaceChildren(el('b', { textContent: s.t.name }), el('br'), `Elo now ${Math.round(last.e)}`, el('br'),
          `Season high ${Math.round(Math.max(...s.pts.map((p) => p.e)))}, low ${Math.round(Math.min(...s.pts.map((p) => p.e)))}`);
        tip.hidden = false;
        tip.style.left = Math.min(ev.clientX - r.left + 12, W - tip.offsetWidth - 4) + 'px';
        tip.style.top = Math.max(ev.clientY - r.top - tip.offsetHeight - 8, 0) + 'px';
      };
      path.addEventListener('mousemove', show); path.addEventListener('mouseleave', () => { tip.hidden = true; });
      path.style.pointerEvents = 'stroke';
      // Dark team colors vanish on a dark page, so the highlighted line gets a light outline
      if (isHi(s)) svg.append(svgEl('path', { d, fill: 'none', stroke: 'var(--fg)', 'stroke-width': 6.5, opacity: 0.55 }));
      svg.append(path);
    }
    // End labels: the highlighted team only, or all teams (nudged apart) when none is picked
    const ends = series.filter((s) => !hs.length || isHi(s)).map((s) => {
      const p = s.pts[s.pts.length - 1]; return { s, x: sx(p.w) + 6, y: sy(p.e) + 5 };
    });
    for (let pass = 0; pass < 60; pass++) {
      let moved = false;
      ends.sort((a, b) => a.y - b.y);
      for (let i = 1; i < ends.length; i++) if (ends[i].y - ends[i - 1].y < 13) {
        const d = (13 - (ends[i].y - ends[i - 1].y)) / 2; ends[i].y += d; ends[i - 1].y -= d; moved = true;
      }
      if (!moved) break;
    }
    for (const l of ends) svg.append(svgEl('text', { x: l.x, y: l.y, class: 'lab', style: 'font-size:12px' }, l.s.t.team));
  };

  selPeriod.addEventListener('change', drawChart);
  selMeasure.addEventListener('change', drawChart);
  // A game and a single team can't both be highlighted: picking one clears the other
  selHi.addEventListener('change', () => { if (selHi.value) selMatchC.value = ''; drawChart(); });
  selMatchC.addEventListener('change', () => { if (selMatchC.value) selHi.value = ''; drawChart(); });
  new ResizeObserver(() => drawChart()).observe($('chart-box'));

  const start = tabs.find(([, , h]) => h === location.hash);
  if (start) openTab(start[0]);
})();
