'use strict';

const $ = id => document.getElementById(id);
const screens = ['choose', 'create', 'remove', 'status'];
const money = new Intl.NumberFormat('tr-TR', {maximumFractionDigits: 2});
const fullName = person => [person.firstname, person.lastname].join(' ');
const origin = value => Object.hasOwn(countryNames, value) ? countryNames[value] : value;
const labels = {
    busy: 'İşlem devam ediyor. Biraz bekle.',
    slow: 'Çok hızlı işlem yaptın. Birkaç saniye sonra tekrar dene.',
    license: 'Lisans bilgisi alınamadı. Sunucuya yeniden bağlan.',
    active: 'Aktif bir oturum var. Sunucuya yeniden bağlan.',
    login: 'Karakter yüklenemedi. Tekrar dene.',
    delete: 'Silme onayı alınamadı. Karakter listesini yenile.',
    missing: 'Karakter bulunamadı. Listeyi yenile.',
    confirm: 'Adı ve soyadı ekrandaki gibi yaz.',
    name: 'Ad ve soyad en az iki harf içermeli. Boşluk, tire ve kesme işareti kullanabilirsin.',
    date: 'Geçerli bir tarih gir. Karakterin en az 18 yaşında olmalı.',
    gender: 'Cinsiyet seç.',
    nationality: 'Geçerli bir uyruk seç.',
    disabled: 'Karakter silme kapalı.',
    full: 'Tüm karakter yuvaların dolu.',
    invalid: 'Bilgileri kontrol edip tekrar dene.',
    dependency: 'Giriş hizmeti hazır değil. Biraz sonra tekrar dene.',
    server: 'Sunucudan yanıt alınamadı. Tekrar dene.',
    map: 'Harita yüklenemedi. Tekrar dene.',
    destination: 'Bu konum artık kullanılamıyor. Haritayı yeniden aç.',
};
let state, selected, screen, pending = false;

async function post(route, data = {}) {
    const response = await fetch('https://' + GetParentResourceName() + '/' + route, {
        method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data)
    });
    return response.json();
}

function show(next) {
    screen = next;
    screens.forEach(id => $(id).hidden = id !== next);
    $('notice').textContent = '';
    $('rotation').hidden = next !== 'choose' && next !== 'create';
    document.querySelector('main').scrollTop = 0;
}

function setBusy(value) {
    pending = value;
    document.querySelector('main').inert = value;
    document.body.classList.toggle('waiting', value);
}

function status(error) {
    show('status');
    $('statusTitle').textContent = error ? 'Karakterler yüklenemedi' : 'Karakterler yükleniyor…';
    $('notice').textContent = error ? labels[error] || labels.server : '';
    $('retry').hidden = !error;
}

function preview(data) {
    post('preview', data).catch(() => $('notice').textContent = labels.server);
}

function select(index) {
    show('choose');
    selected = index;
    const item = state.characters[index];
    const slots = $('slots').children;
    for (let i = 0; i < slots.length; i++) slots[i].setAttribute('aria-pressed', i === index);
    slots[index].scrollIntoView({block: 'nearest'});
    $('birth').textContent = (item.birthdate || '—').replace(/^(\d{4})-(\d\d)-(\d\d)$/, '$3.$2.$1');
    $('origin').textContent = origin(item.nationality) || '—';
    $('cash').textContent = '$' + money.format(item.cash);
    $('bank').textContent = '$' + money.format(item.bank);
    preview({id: item.id});
}

function newCharacter() {
    show('create');
    $('create').reset();
    $('create').querySelector('.back').hidden = !state.characters.length;
    $('birthdate').min = state.min;
    $('birthdate').max = state.max;
    $('age').textContent = 'Karakterin ' + state.max.split('-').reverse().join('.') + ' veya daha önce doğmuş olmalı (18+).';
    const options = Array.isArray(state.countries) ? [...state.countries] : [];
    const field = document.createElement(options.length ? 'select' : 'input');
    field.name = 'nationality';
    field.required = true;
    if (options.length) {
        field.add(new Option('Uyruk seç', ''));
        options.sort((a,b) => origin(a).localeCompare(origin(b), 'tr'));
        for (const value of options) field.add(new Option(origin(value), value));
    } else field.maxLength = 50;
    $('country').replaceChildren('Uyruk', field);
    preview({gender: 0});
    $('create').elements.firstname.focus();
}

function openMenu(data) {
    state = data;
    if (!Array.isArray(state.characters)) state.characters = [];
    const people = state.characters;
    $('brand').textContent = state.brand;
    $('count').textContent = people.length + ' / ' + state.limit;
    $('delete').hidden = !state.canDelete;
    $('new').hidden = people.length >= state.limit;
    $('slots').replaceChildren();
    people.forEach((person, index) => {
        const slot = $('slot').content.firstElementChild.cloneNode(true);
        slot.querySelector('strong').textContent = fullName(person);
        slot.querySelector('small').textContent = [person.job, person.grade].filter(Boolean).join(' · ');
        slot.onclick = () => select(index);
        $('slots').append(slot);
    });
    if (people.length) select(Math.max(0, people.findIndex(item => item.id === state.selectedId)));
    else if (state.limit > 0) newCharacter();
    else status('full');
    if (data.error) $('notice').textContent = labels[data.error] || labels.server;
}

async function submit(action, data = {}) {
    if (pending) return;
    setBusy(true);
    $('notice').textContent = '';
    try {
        const result = await post('action', {action, ...data});
        if (result.ok) return;
        if (['missing','full','delete'].includes(result.error)) status(result.error);
        else $('notice').textContent = labels[result.error] || labels.server;
    } catch {
        $('notice').textContent = labels.server;
    }
    setBusy(false);
}

window.addEventListener('message', ({data}) => {
    if (!['open', 'close', 'loading', 'error'].includes(data?.type)) return;
    document.body.hidden = data.type === 'close';
    setBusy(false);
    if (document.body.hidden) {
        state = null;
        screen = null;
        $('slots').replaceChildren();
        $('create').reset();
        $('remove').reset();
    } else if (data.type === 'open') openMenu(data);
    else status(data.error);
});

$('new').onclick = newCharacter;
$('play').onclick = () => submit('locations', {id: state.characters[selected].id});

$('retry').onclick = () => submit('retry');
$('delete').onclick = () => {
    show('remove');
    $('target').textContent = fullName(state.characters[selected]);
    $('remove').reset();
    $('remove').querySelector('.danger').disabled = true;
    $('remove').elements.confirmation.focus();
};
$('remove').oninput = () => {
    $('remove').querySelector('.danger').disabled = $('remove').elements.confirmation.value !== $('target').textContent;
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
    data.gender = Number(data.gender);
    submit('create', data);
};
document.querySelectorAll('form .back').forEach(button => button.onclick = () => select(selected));
for (const id of ['left','right']) {
    $(id).onclick = () => post('rotate', {left: id === 'left'}).catch(() => {});
}
document.addEventListener('keydown', e => {
    if (!state || pending || screen === 'status') return;
    const n = state.characters.length;
    if (e.key === 'Escape' && screen !== 'choose' && n) select(selected);
    if (screen !== 'choose') return;
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        e.preventDefault();
        select((selected + (e.key === 'ArrowDown' ? 1 : -1) + n) % n);
        $('slots').children[selected].focus({preventScroll: true});
    }
    if (e.key === 'ArrowLeft') $('left').click();
    if (e.key === 'ArrowRight') $('right').click();
});
post('ready').catch(() => setTimeout(() => post('ready'), 500));
