'use strict';

const byId = id => document.getElementById(id);
const setText = (root, selector, value) => { root.querySelector(selector).textContent = value; };
const dateTime = value => {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? 'Unknown' : date.toLocaleString();
};
const channelToggles = [...document.querySelectorAll('#chat-filters input')];
for (const toggle of channelToggles) {
  try { toggle.checked = localStorage.getItem(`playerstate.chat.${toggle.dataset.channel}`) !== 'false'; } catch {}
  toggle.addEventListener('change', () => {
    try { localStorage.setItem(`playerstate.chat.${toggle.dataset.channel}`, String(toggle.checked)); } catch {}
    render();
  });
}
let latest = null;
let receivedAt = 0;
let connectionError = '';
let fetching = false;
const expandedCorpses = new Set();
const timeOnly = value => {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? 'Unknown' : date.toLocaleTimeString();
};

function render() {
  const elapsed = Math.max(0, (Date.now() - receivedAt) / 1000);
  // Old collectors may retain corpse identities indefinitely as stale rows.
  const characters = (latest?.characters ?? []).filter(char =>
    !/'s corpse$/i.test(char.character ?? ''));
  const collectorStale = !latest || latest.stale || latest.age_seconds + elapsed > 30;
  const stale = char => connectionError || collectorStale || char.stale || char.age_seconds + elapsed > 30;
  const fresh = characters.filter(char => !stale(char));
  const selected = byId('tell-from').value;
  byId('tell-from').replaceChildren(...fresh.map(c => new Option(c.character, JSON.stringify([c.server, c.character]))));
  if ([...byId('tell-from').options].some(o => o.value === selected)) byId('tell-from').value = selected;
  const sameZone = fresh.length > 0 && fresh.every(char =>
    char.server === fresh[0].server && Number.isInteger(char.zone_id) && char.zone_id > 0 &&
    char.zone_id === fresh[0].zone_id && Number.isInteger(char.players_in_zone) &&
    char.players_in_zone >= fresh.length);
  byId('players-in-zone').textContent = sameZone
    ? Math.max(...fresh.map(char => char.players_in_zone)) : '--';
  byId('total').textContent = latest ? characters.length : '--';
  byId('fresh').textContent = latest ? fresh.length : '--';
  byId('combat').textContent = latest ? fresh.filter(char => char.in_combat).length : '--';
  byId('corpses').textContent = latest ? characters.reduce((sum, char) => sum + (char.corpses_in_zone ?? 0), 0) : '--';
  const badge = byId('connection');
  badge.textContent = connectionError ? 'Unavailable' : collectorStale ? 'Collector stale' : 'Connected';
  badge.className = `badge ${connectionError ? 'error' : collectorStale ? 'stale' : 'live'}`;
  byId('snapshot').textContent = latest ? `Snapshot ${timeOnly(latest.updated_at)}` : 'Waiting for data.';
  byId('snapshot').title = latest ? dateTime(latest.updated_at) : '';
  const notice = byId('notice');
  notice.hidden = !connectionError && !collectorStale && characters.length > 0;
  notice.textContent = connectionError || (collectorStale ? 'The collector has stopped updating. Values below are the last known state.' : 'Collector is running. Waiting for character updates.');
  const focusedKey = document.activeElement?.tagName === 'SUMMARY' ? document.activeElement.closest('.character')?.dataset.key : null;
  const cards = document.createDocumentFragment();
  for (const char of characters) {
    const card = byId('character-template').content.cloneNode(true);
    const isStale = Boolean(stale(char));
    const key = JSON.stringify([char.server, char.character]);
    const row = card.querySelector('.character');
    row.dataset.key = key;
    row.classList.toggle('is-stale', isStale);
    setText(card, '.name', char.character);
    setText(card, '.identity', `${char.level ?? '?'} ${char.class ?? ''} · ${char.server}`);
    const xp = Number.isFinite(char.xp_pct) ? Math.min(100, Math.max(0, char.xp_pct)) : null;
    const xpText = xp === null ? '--' : `${xp.toFixed(1)}%`;
    setText(card, '.xp-value', xpText);
    const xpMeter = card.querySelector('.xp-meter');
    xpMeter.value = xp ?? 0;
    xpMeter.setAttribute('aria-label', `Level experience: ${xpText}`);
    setText(card, '.zone', char.zone ?? 'Unknown');
    setText(card, '.freshness', isStale ? 'Stale' : 'Live');
    card.querySelector('.freshness').classList.add(isStale ? 'stale' : 'live');
    for (const [key, label, css] of [['hp_pct', 'Health', 'hp'], ['mana_pct', 'Mana', 'mana'], ['endurance_pct', 'Endurance', 'endurance']]) {
      const value = char[key];
      const resource = document.createElement('div');
      resource.className = `resource ${css}`;
      const name = document.createElement('span');
      name.className = 'resource-label';
      name.textContent = {hp: 'HP', mana: 'MP', endurance: 'END'}[css];
      const number = document.createElement('strong');
      number.className = 'resource-value';
      number.textContent = Number.isFinite(value) ? `${value}%` : '--';
      const meter = document.createElement('progress');
      meter.className = 'meter';
      meter.max = 100;
      meter.value = Number.isFinite(value) ? Math.min(100, Math.max(0, value)) : 0;
      meter.setAttribute('aria-label', `${label}: ${number.textContent}`);
      resource.append(name, meter, number);
      card.querySelector('.resources').append(resource);
    }
    setText(card, '.combat-status', char.combat_status ?? 'Unknown');
    card.querySelector('.combat-status').classList.toggle('combat-active', Boolean(char.in_combat));
    const target = char.target;
    setText(card, '.target', target ? `${target.name ?? 'Unknown'}${target.level ? ` (Lv ${target.level})` : ''}${Number.isFinite(target.hp_pct) ? ` / ${target.hp_pct}%` : ''}` : 'None');
    setText(card, '.group', (char.group ?? []).join(', '));
    const count = char.corpses_in_zone ?? 0;
    const details = card.querySelector('.corpse-details');
    details.hidden = count === 0;
    card.querySelector('.corpse-zero').hidden = count > 0;
    setText(card, '.corpse-count', String(count));
    card.querySelector('.corpse-count').setAttribute('aria-label', `Your corpses in zone: ${count}; show locations`);
    details.open = expandedCorpses.has(key);
    details.addEventListener('toggle', () => {
      if (details.open) expandedCorpses.add(key);
      else expandedCorpses.delete(key);
    });
    for (const corpse of char.corpses ?? []) {
      const item = document.createElement('li');
      const distance = Number.isFinite(corpse.distance) ? Math.round(corpse.distance) : '?';
      item.textContent = `ID ${corpse.id} / ${distance} away / X ${corpse.x ?? '?'}, Y ${corpse.y ?? '?'}, Z ${corpse.z ?? '?'}`;
      card.querySelector('.corpse-list').append(item);
    }
    setText(card, '.timestamp', timeOnly(char.updated_at));
    const timestamp = card.querySelector('.timestamp');
    timestamp.dateTime = char.updated_at;
    timestamp.title = dateTime(char.updated_at);
    setText(card, '.age', `${Math.floor(char.age_seconds + elapsed)}s ago`);
    cards.append(card);
  }
  byId('characters').replaceChildren(cards);
  const feed = byId('chat');
  const atBottom = feed.scrollHeight - feed.scrollTop - feed.clientHeight < 40;
  feed.replaceChildren(...(latest?.chat ?? []).filter(message =>
    channelToggles.every(toggle => toggle.dataset.channel !== message.channel || toggle.checked)).map(message => {
    const row = document.createElement('p');
    const time = new Date(message.at * 1000).toLocaleTimeString();
    row.textContent = `${time} [${message.channel}${message.channel === 'Tell' ? ' to ' + message.recipient : ''}] ${message.text}`;
    if (message.channel === 'Tell') {
      const sender = message.text.match(/^(.+?) tells you,/);
      if (sender) {
        const reply = document.createElement('button');
        reply.textContent = 'Reply';
        reply.onclick = () => {
          byId('tell-from').value = JSON.stringify([message.server, message.recipient]);
          byId('tell-to').value = sender[1];
          byId('tell-message').focus();
        };
        row.append(reply);
      }
    }
    return row;
  }));
  if (atBottom) feed.scrollTop = feed.scrollHeight;
  if (focusedKey) {
    for (const row of byId('characters').children) {
      if (row.dataset.key === focusedKey) row.querySelector('summary')?.focus({preventScroll: true});
    }
  }
}

async function refresh() {
  if (fetching) return;
  fetching = true;
  byId('refresh').disabled = true;
  try {
    const response = await fetch('/api/state', {cache: 'no-store', signal: AbortSignal.timeout(5000)});
    const data = await response.json();
    if (!response.ok) throw new Error(data.error || 'State unavailable.');
    latest = data;
    receivedAt = Date.now();
    connectionError = '';
  } catch (error) {
    connectionError = error.name === 'TimeoutError' ? 'The dashboard request timed out. Retrying automatically.' : error.message;
  } finally {
    fetching = false;
    byId('refresh').disabled = false;
    render();
  }
}

byId('refresh').addEventListener('click', refresh);
document.addEventListener('visibilitychange', () => { if (!document.hidden) refresh(); });
setInterval(() => { if (!document.hidden) refresh(); }, 10000);
setInterval(() => { if (!document.hidden && latest) render(); }, 5000);
refresh();

byId('tell-form').addEventListener('submit', async event => {
  event.preventDefault();
  try {
    const [server, character] = JSON.parse(byId('tell-from').value);
    const response = await fetch('/api/tell', {method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({server, character, recipient: byId('tell-to').value, message: byId('tell-message').value})});
    const result = await response.json();
    if (!response.ok) throw new Error(result.error);
    byId('tell-status').textContent = 'Queued for delivery';
    byId('tell-message').value = '';
  } catch (error) { byId('tell-status').textContent = error.message; }
});
