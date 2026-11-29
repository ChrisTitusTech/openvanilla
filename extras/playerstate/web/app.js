'use strict';

const byId = id => document.getElementById(id);
const setText = (root, selector, value) => { root.querySelector(selector).textContent = value; };
const dateTime = value => {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? 'Unknown' : date.toLocaleString();
};
let latest = null;
let receivedAt = 0;
let connectionError = '';
let fetching = false;

function render() {
  const elapsed = Math.max(0, (Date.now() - receivedAt) / 1000);
  const characters = latest?.characters ?? [];
  const collectorStale = !latest || latest.stale || latest.age_seconds + elapsed > 30;
  const stale = char => connectionError || collectorStale || char.stale || char.age_seconds + elapsed > 30;
  const fresh = characters.filter(char => !stale(char));
  byId('total').textContent = latest ? characters.length : '--';
  byId('fresh').textContent = latest ? fresh.length : '--';
  byId('combat').textContent = latest ? fresh.filter(char => char.in_combat).length : '--';
  byId('corpses').textContent = latest ? characters.reduce((sum, char) => sum + (char.corpses_in_zone ?? 0), 0) : '--';
  const badge = byId('connection');
  badge.textContent = connectionError ? 'Unavailable' : collectorStale ? 'Collector stale' : 'Connected';
  badge.className = `badge ${connectionError ? 'error' : collectorStale ? 'stale' : 'live'}`;
  byId('snapshot').textContent = latest ? `Latest snapshot: ${dateTime(latest.updated_at)}` : 'Waiting for the first snapshot.';
  const notice = byId('notice');
  notice.hidden = !connectionError && !collectorStale && characters.length > 0;
  notice.textContent = connectionError || (collectorStale ? 'The collector has stopped updating. Values below are the last known state.' : 'Collector is running. Waiting for character updates.');
  const cards = document.createDocumentFragment();
  for (const char of characters) {
    const card = byId('character-template').content.cloneNode(true);
    const isStale = Boolean(stale(char));
    card.querySelector('article').classList.toggle('is-stale', isStale);
    setText(card, '.server', char.server);
    setText(card, '.name', char.character);
    setText(card, '.identity', `Level ${char.level ?? '?'} ${char.class ?? ''}`);
    setText(card, '.zone', char.zone ?? 'Unknown');
    setText(card, '.freshness', isStale ? 'Stale' : 'Live');
    card.querySelector('.freshness').classList.add(isStale ? 'stale' : 'live');
    for (const [key, label, css] of [['hp_pct', 'Health', 'hp'], ['mana_pct', 'Mana', 'mana'], ['endurance_pct', 'Endurance', 'endurance']]) {
      const value = char[key];
      const resource = document.createElement('div');
      resource.className = `resource ${css}`;
      const top = document.createElement('div');
      top.className = 'resource-top';
      const name = document.createElement('span');
      name.textContent = label;
      const number = document.createElement('strong');
      number.textContent = Number.isFinite(value) ? `${value}%` : 'Unknown';
      top.append(name, number);
      const meter = document.createElement('progress');
      meter.className = 'meter';
      meter.max = 100;
      meter.value = Number.isFinite(value) ? Math.min(100, Math.max(0, value)) : 0;
      meter.setAttribute('aria-label', `${label}: ${number.textContent}`);
      resource.append(top, meter);
      card.querySelector('.resources').append(resource);
    }
    setText(card, '.combat-status', char.combat_status ?? 'Unknown');
    card.querySelector('.combat-status').classList.toggle('combat-active', Boolean(char.in_combat));
    const target = char.target;
    setText(card, '.target', target ? `${target.name ?? 'Unknown'}${target.level ? ` (Lv ${target.level})` : ''}${Number.isFinite(target.hp_pct) ? ` / ${target.hp_pct}%` : ''}` : 'None');
    for (const name of char.group ?? []) {
      const chip = document.createElement('span');
      chip.className = 'member';
      chip.textContent = name;
      card.querySelector('.group').append(chip);
    }
    setText(card, '.corpse-count', `Your corpses in zone: ${char.corpses_in_zone ?? 0}`);
    for (const corpse of char.corpses ?? []) {
      const item = document.createElement('li');
      const distance = Number.isFinite(corpse.distance) ? Math.round(corpse.distance) : '?';
      item.textContent = `ID ${corpse.id} / ${distance} away / X ${corpse.x ?? '?'}, Y ${corpse.y ?? '?'}, Z ${corpse.z ?? '?'}`;
      card.querySelector('.corpse-list').append(item);
    }
    setText(card, '.timestamp', `${dateTime(char.updated_at)} / ${Math.floor(char.age_seconds + elapsed)}s ago`);
    cards.append(card);
  }
  byId('characters').replaceChildren(cards);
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
