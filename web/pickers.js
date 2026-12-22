'use strict';

// The popups are siblings of the scrollable form so their lists never get clipped.
function createPickers(countryName) {
    const el = id => document.getElementById(id);
    const dateButton = el('birthdate'), countryButton = el('country');
    const birth = el('birthValue'), country = el('countryValue');
    const calendar = el('calendar'), dates = el('dates');
    const search = el('countrySearch'), countries = el('countries');
    const notice = el('notice'), main = notice.parentElement;
    const motion = matchMedia('(prefers-reduced-motion: no-preference)');
    let trigger, panel;

    function position() {
        if (!panel) return;
        const bounds = trigger.getBoundingClientRect();
        const gap = Math.max(6, Math.round(bounds.height * .14));
        const below = innerHeight - bounds.bottom - gap * 2;
        const above = bounds.top - gap * 2;
        const up = below < panel.scrollHeight && above > below;
        panel.style.maxHeight = Math.max(below, above) + 'px';
        const left = Math.min(bounds.left, innerWidth - panel.offsetWidth - gap);
        panel.style.left = Math.max(gap, left) + 'px';
        panel.style.top = (up ? bounds.top - gap - panel.offsetHeight : bounds.bottom + gap) + 'px';
        panel.classList.toggle('above', up);
    }

    function close(refocus = false) {
        if (!panel) return;
        if (panel === calendar) dates.getAnimations().forEach(animation => animation.cancel());
        const button = trigger;
        trigger.setAttribute('aria-expanded', 'false');
        panel.hidden = true;
        if (notice.parentElement === panel) main.append(notice);
        panel = trigger = null;
        if (refocus) button.focus({preventScroll: true});
    }

    function open(button, error) {
        if (trigger === button) return close(true);
        close();
        trigger = button;
        panel = el(button.getAttribute('aria-controls'));
        trigger.setAttribute('aria-expanded', 'true');
        panel.hidden = false;
        if (error) {
            panel.prepend(notice);
            notice.textContent = error;
        }
        panel.scrollTop = 0;
        if (panel === calendar) {
            cursor = birth.value || max;
            view = 'days';
            return renderCalendar(true);
        }
        prepareCountries(countryValues);
        search.value = '';
        filterCountries();
        search.focus({preventScroll: true});
        position();
    }

    for (const button of [dateButton, countryButton]) {
        button.onclick = () => open(button);
        button.onkeydown = event => {
            if (event.key !== 'ArrowDown') return;
            event.preventDefault();
            open(button);
        };
    }

    function outside(event) {
        if (panel && !panel.contains(event.target) && !trigger.contains(event.target)) close();
    }
    document.addEventListener('pointerdown', outside);
    document.addEventListener('focusin', outside);
    window.addEventListener('resize', position);
    main.addEventListener('scroll', position);
    el('create').addEventListener('animationend', position);

    // Compare ISO dates in UTC, including the first and last partial months.
    let monthNames;
    const iso = (y, m, d) => new Date(Date.UTC(y, m, d)).toISOString().slice(0, 10);
    const monthDays = (y, m) => new Date(Date.UTC(y, m + 1, 0)).getUTCDate();
    const toDate = value => {
        const [y, m, d] = value.split('-').map(Number);
        return [y, m - 1, d];
    };
    let min, max, cursor, view;
    const clamp = date => date < min ? min : date > max ? max : date;
    const yearPage = 16;

    function setDate(value) {
        birth.value = value;
        el('dateText').textContent = value ? value.split('-').reverse().join(' / ') : ui.dateHint;
        dateButton.classList.toggle('empty', !value);
        el('clearDate').disabled = !value;
    }

    function move(y, m, d) {
        cursor = clamp(iso(y, m, Math.min(d, monthDays(y, m))));
    }

    function browse(step, focusGrid = false) {
        const [y, m, d] = toDate(cursor);
        if (view === 'days') move(y, m + step, d);
        else move(y + step * (view === 'years' ? yearPage : 1), m, d);
        renderCalendar(focusGrid);
    }

    function renderCalendar(focusGrid = false) {
        const [y, m, d] = toDate(cursor);
        const first = toDate(min)[0], last = toDate(max)[0];
        const end = last - Math.floor((last - y) / yearPage) * yearPage;
        const start = end - yearPage + 1;
        const days = view === 'days', years = view === 'years';
        const unit = days ? ui.month : years ? ui.yearGroup : ui.year;
        const previous = dates.getAttribute('aria-label');
        el('month').querySelector('span').textContent = monthNames[m];
        el('year').querySelector('span').textContent = years ? Math.max(start, first) + ' – ' + end : y;
        el('month').hidden = years;
        el('year').setAttribute('aria-pressed', years);
        el('month').setAttribute('aria-pressed', view === 'months');
        el('prev').setAttribute('aria-label', ui.previous + ' ' + unit);
        el('next').setAttribute('aria-label', ui.next + ' ' + unit);
        el('prev').disabled = days ? iso(y, m, 1) <= min : (years ? start : y) <= first;
        el('next').disabled = days ? iso(y, m + 1, 1) > max : (years ? end : y) >= last;
        el('weekdays').hidden = !days;
        dates.dataset.view = view;
        const caption = days ? monthNames[m] + ' ' + y : years ? ui.chooseYear + ' ' + Math.max(start, first) + ' – ' + end : ui.chooseMonth + ' ' + y;
        dates.setAttribute('aria-label', caption);
        const offset = (new Date(Date.UTC(y, m, 1)).getUTCDay() + 6) % 7;
        const length = days ? monthDays(y, m) : years ? yearPage : 12;
        const grid = document.createDocumentFragment();
        for (let i = 0; i < length; i++) {
            const button = document.createElement('button');
            const year = years ? start + i : y;
            const month = days ? m : years ? 0 : i;
            const from = iso(year, month, days ? i + 1 : 1);
            const until = days ? from : iso(year, years ? 12 : month + 1, 0);
            button.type = 'button';
            button.disabled = from > max || until < min;
            button.tabIndex = cursor >= from && cursor <= until ? 0 : -1;
            button.setAttribute('aria-pressed', birth.value >= from && birth.value <= until);
            if (days) {
                button.textContent = i + 1;
                button.setAttribute('aria-label', (i + 1) + ' ' + monthNames[m] + ' ' + y);
                if (!i) button.style.gridColumnStart = offset + 1;
            } else {
                button.textContent = years ? year : monthNames[i];
            }
            button.onclick = () => {
                if (days) {
                    setDate(from);
                    el('notice').textContent = '';
                    close(true);
                    return;
                }
                move(year, years ? m : i, d);
                view = years ? 'months' : 'days';
                renderCalendar(true);
            };
            grid.append(button);
        }
        dates.replaceChildren(grid);
        if (previous !== caption && motion.matches) {
            dates.getAnimations().forEach(animation => animation.cancel());
            dates.animate([{opacity: .28, transform: 'translateY(.32rem)'}, {opacity: 1, transform: 'translateY(0)'}],
                {duration: 180, easing: 'ease-out'});
        }
        position();
        if (focusGrid || document.activeElement === document.body) {
            dates.querySelector('[tabindex="0"]').focus({preventScroll: true});
        }
    }

    el('prev').onclick = () => browse(-1);
    el('next').onclick = () => browse(1);
    el('month').onclick = () => {
        view = view === 'months' ? 'days' : 'months';
        renderCalendar(true);
    };
    el('year').onclick = () => {
        view = view === 'years' ? 'days' : 'years';
        renderCalendar(true);
    };
    el('clearDate').onclick = () => { setDate(''); close(true); };

    dates.onkeydown = event => {
        const cols = view === 'days' ? 7 : view === 'months' ? 3 : 4;
        const step = {ArrowLeft: -1, ArrowRight: 1, ArrowUp: -cols, ArrowDown: cols}[event.key];
        if (event.key === 'PageUp' || event.key === 'PageDown') {
            event.preventDefault();
            browse(event.key === 'PageUp' ? -1 : 1, true);
        } else if (step) {
            event.preventDefault();
            const [y, m, d] = toDate(cursor);
            if (view === 'days') cursor = clamp(iso(y, m, d + step));
            if (view === 'months') move(y, m + step, d);
            if (view === 'years') move(y + step, m, d);
            renderCalendar(true);
        }
    };

    // Preserve QBox values while matching both Turkish labels and original names.
    const fold = text => text.toLocaleLowerCase(locale).normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '').replace(/ı/g, 'i');
    let options = [], results = [], current = -1;
    let countryValues, selectedOption;

    function prepareCountries(values) {
        if (options.length) return;
        const collator = new Intl.Collator(locale);
        options = values.map(value => {
            const label = countryName(value);
            return {value, label, key: fold(label + ' ' + value)};
        }).sort((a, b) => collator.compare(a.label, b.label));
        for (const [index, item] of options.entries()) {
            const option = document.createElement('div');
            option.id = 'nationality-' + index;
            option.setAttribute('role', 'option');
            option.setAttribute('aria-selected', 'false');
            option.textContent = item.label;
            item.node = option;
        }
    }

    function setCountry(value, node) {
        selectedOption?.setAttribute('aria-selected', 'false');
        selectedOption = node;
        selectedOption?.setAttribute('aria-selected', 'true');
        country.value = value;
        el('countryText').textContent = countryName(value) || ui.chooseCountry;
        countryButton.classList.toggle('empty', !value);
    }

    function highlight(index) {
        countries.children[current]?.classList.remove('active');
        current = index;
        const option = countries.children[current];
        if (!option) return search.removeAttribute('aria-activedescendant');
        option.classList.add('active');
        search.setAttribute('aria-activedescendant', option.id);
        option.scrollIntoView({block: 'nearest'});
    }

    function chooseCountry(index) {
        if (!results[index]) return;
        setCountry(results[index].value, results[index].node);
        el('notice').textContent = '';
        close(true);
    }

    function filterCountries() {
        const query = fold(search.value.trim());
        el('clearSearch').hidden = !search.value;
        highlight(-1);
        const next = query ? options.filter(item => item.key.includes(query)) : options;
        if (results !== next) {
            results = next;
            countries.replaceChildren(...results.map(item => item.node));
        }
        el('noCountry').hidden = results.length !== 0;
        countries.scrollTop = 0;
        if (query && results.length) highlight(0);
    }

    countries.onclick = event => {
        const item = event.target.closest('[role=option]');
        if (item) chooseCountry(results.findIndex(result => result.node === item));
    };
    search.oninput = filterCountries;
    el('clearSearch').onclick = () => {
        search.value = '';
        filterCountries();
        search.focus({preventScroll: true});
    };
    search.onkeydown = event => {
        if (event.key === 'Enter') {
            event.preventDefault();
            chooseCountry(current);
        } else if (results.length && (event.key === 'ArrowUp' || event.key === 'ArrowDown')) {
            event.preventDefault();
            const next = event.key === 'ArrowDown' ? current + 1 : Math.max(0, current) - 1;
            highlight((next + results.length) % results.length);
        }
    };

    document.addEventListener('keydown', event => {
        if (!panel) return;
        if (event.key === 'Escape') {
            event.preventDefault();
            close(true);
        } else if (event.key === 'Tab') {
            const stops = panel.querySelectorAll('button:enabled:not([hidden]):not([tabindex="-1"]), input');
            if (event.target === (event.shiftKey ? stops[0] : stops[stops.length - 1])) close(true);
        }
        event.stopImmediatePropagation();
    });

    function localize(values) {
        monthNames = ui.months;
        el('weekdays').replaceChildren(...ui.weekdays.map(day => {
            const span = document.createElement('span');
            span.textContent = day;
            return span;
        }));
        countryValues = Array.isArray(values) ? values : [];
        options = [];
        results = [];
        countries.replaceChildren();
        const limited = countryValues.length > 0;
        countryButton.hidden = !limited;
        el('freeCountry').hidden = limited;
        el('countryLabel').htmlFor = limited ? 'country' : 'countryValue';
        country.type = limited ? 'hidden' : 'text';
        country.required = !limited;
    }

    function setup(data) {
        min = data.min;
        max = data.max;
        setDate('');
        const [y, m, d] = toDate(max);
        el('dateLimit').textContent = ui.latest + ' ' + d + ' ' + monthNames[m] + ' ' + y;
        setCountry('');
    }

    return {localize, setup, close, open};
}
