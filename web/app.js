'use strict';

const $ = id => document.getElementById(id);
const screens = ['choose', 'create', 'remove', 'status'];
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const fullName = person => [person.firstname, person.lastname].join(' ');
const origin = value => Object.hasOwn(ui.nationalities, value) ? ui.nationalities[value] : value;
const pickers = createPickers(origin);
let state, selected, activeSlot, screen, pending = false, previewId = 0;
let locale, ui, money;

function setLocale(data) {
    locale = data.locale;
    ui = data.ui;
    pickers.localize(data.countries);
    money = new Intl.NumberFormat(locale, {maximumFractionDigits: 2});
    document.documentElement.lang = locale;
    const [brand, ...subtitle] = (data.brand || 'Kartal Studio V').trim().split(/\s+/);
    $('brand').textContent = brand.toLocaleUpperCase(locale);
    const sub = subtitle.join(' ');
    $('brandSub').textContent = sub.replace(/^Studio\b/i, () => ui.studio).toLocaleUpperCase(locale);
    for (const node of document.querySelectorAll('[data-i18n]')) {
        node.textContent = ui[node.dataset.i18n];
    }
    for (const node of document.querySelectorAll('[data-placeholder]')) {
        node.placeholder = ui[node.dataset.placeholder];
    }
    for (const node of document.querySelectorAll('[data-aria]')) {
        const text = ui[node.dataset.aria];
        node.setAttribute('aria-label', text);
        if (node.hasAttribute('title')) node.title = text;
    }
}

function reveal(element) {
    if (reducedMotion.matches) return;
    element.getAnimations().forEach(animation => animation.cancel());
    element.animate([{opacity: 0, transform: 'translateY(.55rem)'}, {opacity: 1, transform: 'translateY(0)'}],
        {duration: 280, easing: 'cubic-bezier(.18,.82,.24,1)'});
}

async function post(route, data = {}) {
    const response = await fetch('https://' + GetParentResourceName() + '/' + route, {
        method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data)
    });
    return response.json();
}

function show(next, title = ui[next]) {
    pickers.close();
    if (screen !== next || $('title').textContent !== title) {
        $('title').textContent = title;
        reveal($('title'));
    }
    screen = next;
    screens.forEach(id => $(id).hidden = id !== next);
    $('notice').textContent = '';
    $('rotation').hidden = next !== 'choose' && next !== 'create';
    $('roster').hidden = $('rotation').hidden;
    $('capacity').hidden = next === 'status';
    $('new').setAttribute('aria-pressed', next === 'create');
    activeSlot?.setAttribute('aria-pressed', 'false');
    activeSlot = next === 'choose' ? $('slots').children[selected] : null;
    activeSlot?.setAttribute('aria-pressed', 'true');
    document.querySelector('main').scrollTop = 0;
}

function setBusy(value) {
    pending = value;
    document.querySelector('main').inert = value;
    $('roster').inert = value;
    $('rotation').inert = value;
    document.body.classList.toggle('waiting', value);
}

function status(error) {
    show('status');
    $('statusTitle').textContent = error ? ui.loadError : ui.loading;
    $('statusTitle').classList.toggle('loading', !error);
    $('notice').textContent = error ? ui.errors[error] || ui.errors.server : '';
    $('retry').hidden = !error;
}

async function preview(data) {
    const id = ++previewId;
    const label = $('rotationLabel');
    $('modelStatus').hidden = true;
    $('retryModel').hidden = true;
    label.textContent = ui.modelLoading;
    const delay = setTimeout(() => {
        if (id === previewId) $('modelStatus').hidden = false;
    }, 400);
    const loaded = await post('preview', data).catch(() => false);
    clearTimeout(delay);
    if (id !== previewId || document.body.hidden) return;
    $('modelStatus').hidden = !!loaded;
    label.textContent = loaded ? '' : ui.modelError;
    $('retryModel').hidden = !!loaded;
}

function select(index) {
    selected = index;
    const item = state.characters[index];
    show('choose', fullName(item));
    $('slots').children[index].scrollIntoView({block: 'nearest', inline: 'nearest'});
    $('birth').textContent = (item.birthdate || '—').replace(/^(\d{4})-(\d\d)-(\d\d)$/,
        (_, year, month, day) => [day, month, year].join(ui.dateSeparator));
    $('origin').textContent = origin(item.nationality) || '—';
    $('cash').textContent = '$' + money.format(item.cash);
    $('bank').textContent = '$' + money.format(item.bank);
    reveal($('details'));
    preview({id: item.id});
}

function newCharacter() {
    show('create');
    $('create').reset();
    $('new').scrollIntoView({block: 'nearest', inline: 'nearest'});
    pickers.setup(state);
    preview({gender: 0});
}

function openMenu(data) {
    state = data;
    if (!Array.isArray(state.characters)) state.characters = [];
    const people = state.characters;
    $('count').textContent = people.length + ' / ' + state.limit;
    const free = Math.max(0, state.limit - people.length);
    $('free').textContent = free + ' ' + (free === 1 ? ui.slot : ui.slots);
    displayAngle(data.angle || 0);
    $('delete').hidden = !state.canDelete;
    $('new').hidden = people.length >= state.limit;
    const slots = document.createDocumentFragment();
    people.forEach((person, index) => {
        const slot = $('slot').content.firstElementChild.cloneNode(true);
        slot.querySelector('.initials').textContent = [person.firstname, person.lastname]
            .map(value => (value || '').slice(0, 1)).join('').toLocaleUpperCase(locale);
        slot.querySelector('strong').textContent = fullName(person);
        slot.querySelector('small').textContent = [person.job, person.grade].filter(Boolean).join(' · ');
        slot.dataset.index = index;
        slot.setAttribute('aria-pressed', 'false');
        slots.append(slot);
    });
    $('slots').replaceChildren(slots);
    if (people.length) select(Math.max(0, people.findIndex(item => item.id === state.selectedId)));
    else if (state.limit > 0) newCharacter();
    else status('full');
    if (data.error) $('notice').textContent = ui.errors[data.error] || ui.errors.server;
}

async function submit(action, data = {}) {
    if (pending) return;
    pickers.close();
    setBusy(true);
    const menu = state;
    $('notice').textContent = '';
    try {
        const result = await post('action', {action, ...data});
        if (menu !== state || result.ok) return;
        if (['missing','full','delete'].includes(result.error)) status(result.error);
        else $('notice').textContent = ui.errors[result.error] || ui.errors.server;
    } catch {
        if (menu !== state) return;
        $('notice').textContent = ui.errors.server;
    }
    setBusy(false);
}

window.addEventListener('message', ({data}) => {
    if (data?.type === 'locale') return setLocale(data);
    if (!ui || !['open', 'close', 'loading', 'error'].includes(data?.type)) return;
    document.body.hidden = data.type === 'close';
    setBusy(false);
    if (document.body.hidden) {
        previewId++;
        pickers.close();
        cancelAnimationFrame(angleFrame);
        cancelAnimationFrame(dialFrame);
        $('rotation').classList.remove('turning');
        angleFrame = null;
        state = null;
        activeSlot = null;
        screen = null;
        $('slots').replaceChildren();
        $('create').reset();
        $('remove').reset();
    } else if (data.type === 'open') openMenu(data);
    else status(data.error);
});

$('slots').onclick = event => {
    const row = event.target.closest('.row');
    if (row && row !== activeSlot) select(Number(row.dataset.index));
};
$('new').onclick = () => {
    if (screen !== 'create') newCharacter();
    $('create').elements.firstname.focus();
};
$('roster').addEventListener('wheel', e => {
    if (e.deltaY) $('roster').scrollLeft += e.deltaY;
});
$('retryModel').onclick = () => preview(screen === 'create'
    ? {gender: Number($('create').elements.gender.value)} : {id: state.characters[selected].id});
$('play').onclick = () => submit('locations', {id: state.characters[selected].id});

$('retry').onclick = () => submit('retry');
$('delete').onclick = () => {
    show('remove');
    $('target').textContent = fullName(state.characters[selected]);
    $('remove').reset();
    $('remove').elements.confirmation.removeAttribute('aria-invalid');
    $('remove').querySelector('.danger').disabled = true;
    $('remove').elements.confirmation.focus();
};
$('remove').oninput = () => {
    const field = $('remove').elements.confirmation;
    const expected = $('target').textContent;
    field.setAttribute('aria-invalid', !expected.startsWith(field.value));
    $('remove').querySelector('.danger').disabled = field.value !== expected;
};
$('remove').onsubmit = e => {
    e.preventDefault();
    const confirmation = $('remove').elements.confirmation.value;
    if (confirmation === $('target').textContent) submit('delete', {id: state.characters[selected].id, confirmation});
};
$('create').onchange = e => {
    if (e.target.name === 'gender') preview({gender: Number(e.target.value)});
};
$('create').onsubmit = e => {
    e.preventDefault();
    const data = Object.fromEntries(new FormData($('create')));
    for (const field of [$('create').elements.firstname, $('create').elements.lastname]) {
        if (!field.validity.valid || field.value.trim().length < 2) {
            $('notice').textContent = ui.errors.name;
            field.focus();
            return;
        }
    }
    const iso = data.birthdate;
    const date = new Date(iso);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(iso) || isNaN(date) || date.toISOString().slice(0,10) !== iso ||
        iso < state.min || iso > state.max) {
        pickers.open($('birthdate'), ui.errors.date);
        return;
    }
    if (!data.nationality.trim()) {
        if ($('country').hidden) {
            $('notice').textContent = ui.countryHint;
            $('countryValue').focus();
        } else {
            pickers.open($('country'), ui.errors.nationality);
        }
        return;
    }
    data.gender = Number(data.gender);
    submit('create', data);
};
$('remove').querySelector('.back').onclick = () => select(selected);
let angleFrame = null, dialFrame, dialValue = 0;

function drawDial(value) {
    dialValue = value;
    const percent = 50 + value / 3.6;
    $('needle').style.transform = 'translateX(' + (percent - 50) + '%)';
    $('litTicks').style.clipPath = 'inset(0 ' + (100 - Math.max(50, percent)) + '% 0 ' + Math.min(50, percent) + '%)';
    const degrees = Math.round(value) + '°';
    if ($('degrees').textContent !== degrees) $('degrees').textContent = degrees;
}

function displayAngle(value) {
    cancelAnimationFrame(dialFrame);
    dialFrame = null;
    $('rotation').classList.remove('turning');
    $('angle').value = value;
    $('angle').setAttribute('aria-valuetext', $('angle').value + '°');
    drawDial($('angle').valueAsNumber);
}

// Follow the same easing as the preview ped without sending extra NUI requests.
function animateDial() {
    let previous = performance.now();
    $('rotation').classList.add('turning');
    function tick(now) {
        const target = $('angle').valueAsNumber;
        const delta = target - dialValue;
        if (Math.abs(delta) < .12 || reducedMotion.matches) {
            drawDial(target);
            $('rotation').classList.remove('turning');
            dialFrame = null;
            return;
        }
        drawDial(dialValue + delta * (1 - Math.exp(-.017 * Math.max(0, now - previous))));
        previous = now;
        dialFrame = requestAnimationFrame(tick);
    }
    dialFrame = requestAnimationFrame(tick);
}

function rotate(value) {
    $('angle').value = value;
    $('angle').setAttribute('aria-valuetext', $('angle').value + '°');
    if (reducedMotion.matches) displayAngle(value);
    else if (dialFrame == null) animateDial();
    if (angleFrame !== null) return;
    angleFrame = requestAnimationFrame(() => {
        angleFrame = null;
        post('rotate', {angle: $('angle').valueAsNumber, instant: reducedMotion.matches})
            .catch(() => $('notice').textContent = ui.errors.server);
    });
}
$('angle').oninput = e => rotate(e.target.value);
$('reset').onclick = () => {
    rotate(0);
    if (!reducedMotion.matches) {
        $('reset').querySelector('svg').animate([{transform: 'rotate(0)'}, {transform: 'rotate(-360deg)'}],
            {duration: 460, easing: 'cubic-bezier(.18,.82,.24,1)'});
    }
};
document.addEventListener('keydown', e => {
    if (!state || pending || screen === 'status') return;
    const n = state.characters.length;
    if (e.key === 'Escape' && screen !== 'choose' && n) return select(selected);
    if (e.target.matches('input')) return;
    if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
        if (screen === 'choose' || screen === 'create') rotate($('angle').valueAsNumber + (e.key === 'ArrowLeft' ? -15 : 15));
        return;
    }
    if (screen !== 'choose' || n < 2) return;
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        e.preventDefault();
        select((selected + (e.key === 'ArrowDown' ? 1 : -1) + n) % n);
        $('slots').children[selected].focus({preventScroll: true});
    }
});
post('ready').catch(() => setTimeout(() => post('ready').catch(() => {
    if (ui && !document.body.hidden) $('notice').textContent = ui.errors.server;
}), 500));
