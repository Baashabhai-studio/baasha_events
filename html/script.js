// FILE: html/script.js
// Baasha Studio — baasha_events — plain ES2017, no build step, no frameworks.
// No innerHTML with game or config text: every node is created and textContent is used.

(function () {
    'use strict';

    var DEMO = (typeof window.GetParentResourceName !== 'function');
    var RESOURCE = 'baasha_events';
    var DEMO_SCREEN = '';
    var timers = [];
    var screenStack = [];
    var panelTab = 'next';
    var adminTab = 'events';
    var leaderboardPeriod = 'week';
    var adminCache = null;
    var typeCache = null;
    var noticeDeadline = 0;
    var noticeDuration = 120;
    var noticeRunId = '';
    var noticeTeams = false;
    var pillDeadline = 0;
    var resultsDeadline = 0;
    var minigame = null;
    var minigameFrame = null;
    var ticker = null;
    var toasts = 0;

    // ─────────────────────────────────────────────────────────────────────────
    // SMALL DOM HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    function $(id) {
        return document.getElementById(id);
    }

    function el(tag, className, text) {
        var node = document.createElement(tag);
        if (className) { node.className = className; }
        if (text !== undefined && text !== null) { node.textContent = String(text); }
        return node;
    }

    function clear(node) {
        if (!node) { return; }
        while (node.firstChild) { node.removeChild(node.firstChild); }
    }

    function show(node, visible) {
        if (!node) { return; }
        if (visible) { node.removeAttribute('hidden'); } else { node.setAttribute('hidden', ''); }
    }

    function addTimer(fn, ms) {
        var handle = window.setInterval(fn, ms);
        timers.push(handle);
        return handle;
    }

    function fmtTime(seconds) {
        var total = Math.max(0, Math.floor(Number(seconds) || 0));
        if (total >= 3600) {
            var hours = Math.floor(total / 3600);
            var rest = Math.floor((total % 3600) / 60);
            return hours + 'h ' + rest + 'm';
        }
        var minutes = Math.floor(total / 60);
        var secs = total % 60;
        return minutes + ':' + (secs < 10 ? '0' : '') + secs;
    }

    function normalize(text) {
        var value = String(text || '');
        return value.replace(/[<>]/g, '');
    }

    function diffClass(difficulty) {
        var value = String(difficulty || 'normal').toLowerCase();
        if (value === 'hard') { return 'diff diff-hard'; }
        if (value === 'veryhard') { return 'diff diff-veryhard'; }
        return 'diff';
    }

    function diffLabel(difficulty) {
        var value = String(difficulty || 'normal').toLowerCase();
        if (value === 'hard') { return 'Hard'; }
        if (value === 'veryhard') { return 'Very hard'; }
        return 'Normal';
    }

    function ordinal(place) {
        var number = Math.floor(Number(place) || 0);
        var suffix = 'th';
        if (number % 100 < 11 || number % 100 > 13) {
            if (number % 10 === 1) { suffix = 'st'; }
            else if (number % 10 === 2) { suffix = 'nd'; }
            else if (number % 10 === 3) { suffix = 'rd'; }
        }
        return number + suffix;
    }

    function bar(fraction, extraClass) {
        var wrap = el('div', 'bar');
        var fill = el('span', 'bar-fill' + (extraClass ? ' ' + extraClass : ''));
        var width = Math.max(0, Math.min(1, Number(fraction) || 0));
        fill.style.width = (width * 100).toFixed(1) + '%';
        wrap.appendChild(fill);
        return wrap;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // POST HELPER (always catches)
    // ─────────────────────────────────────────────────────────────────────────

    function post(name, body) {
        if (DEMO) {
            return Promise.resolve({ ok: true });
        }
        var url = 'https://' + window.GetParentResourceName() + '/' + name;
        return fetch(url, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body || {})
        }).then(function (response) {
            return response.json();
        }).catch(function () {
            return { ok: false };
        });
    }

    function api(route, payload, callback) {
        post('be:request', { route: route, payload: payload || {} }).then(function (response) {
            if (!response || typeof response !== 'object') { response = { ok: false }; }
            if (typeof callback === 'function') { callback(response); }
        });
    }

    function closeFocus() {
        post('be:close', {});
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TOASTS
    // ─────────────────────────────────────────────────────────────────────────

    function toast(text, kind) {
        var box = $('toasts');
        if (!box || !text) { return; }
        var node = el('div', 'toast' + (kind === 'success' ? ' is-good' : (kind === 'error' ? ' is-error' : '')));
        node.appendChild(el('i', kind === 'success' ? 'fas fa-check' : (kind === 'error' ? 'fas fa-exclamation' : 'fas fa-info-circle')));
        node.appendChild(el('span', '', text));
        box.appendChild(node);
        toasts += 1;
        while (box.children.length > 4) { box.removeChild(box.firstChild); }
        window.setTimeout(function () {
            node.className += ' is-out';
            window.setTimeout(function () {
                if (node.parentNode) { node.parentNode.removeChild(node); }
            }, 320);
        }, 3600);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // NOTICE, PILL, HUD, RESULTS, COUNTDOWN
    // ─────────────────────────────────────────────────────────────────────────

    function showNotice(data) {
        var node = $('notice');
        $('noticeTitle').textContent = normalize(data.name);
        $('noticeDiff').textContent = diffLabel(data.difficulty);
        $('noticeDiff').className = diffClass(data.difficulty);
        $('noticeLine').textContent = normalize(data.line);
        $('noticeReward').textContent = normalize(data.reward);
        $('noticeCount').textContent = (data.joined || 0) + ' / ' + (data.max || 16);
        $('noticeHint').textContent = '[' + (data.key || 'F7') + '] Join   /events';
        noticeRunId = data.runId || '';
        noticeTeams = data.teams === true;
        var teamBox = $('noticeTeams');
        clear(teamBox);
        if (noticeTeams) {
            [['a', 'Join Team A'], ['b', 'Join Team B']].forEach(function (entry) {
                var button = el('button', 'btn btn-small', entry[1]);
                button.type = 'button';
                button.addEventListener('click', function (event) {
                    event.stopPropagation();
                    post('be:join', { runId: noticeRunId, team: entry[0] });
                    hideNotice();
                });
                teamBox.appendChild(button);
            });
            show(teamBox, true);
        } else {
            show(teamBox, false);
        }
        noticeDuration = Math.max(1, Number(data.seconds) || 120);
        noticeDeadline = Date.now() + noticeDuration * 1000;
        node.className = 'notice';
        show(node, true);
        show($('pill'), false);
        startTicker();
    }

    function shrinkToPill() {
        var node = $('notice');
        if (!node || node.hasAttribute('hidden')) { return; }
        node.className = 'notice is-out';
        window.setTimeout(function () { show(node, false); }, 340);
        showPill({
            name: $('noticeTitle').textContent,
            difficulty: $('noticeDiff').textContent,
            seconds: noticeDuration
        });
    }

    function showPill(data) {
        var node = $('pill');
        $('pillName').textContent = normalize(data.name);
        $('pillDiff').textContent = String(data.difficulty || 'Normal').toUpperCase();
        pillDeadline = Date.now() + (Number(data.seconds) || 120) * 1000;
        show(node, true);
        show($('notice'), false);
        startTicker();
    }

    function hideNotice() {
        show($('notice'), false);
        show($('pill'), false);
        noticeRunId = '';
    }

    function showHud(data) {
        if (!data) { return; }
        $('hudName').textContent = normalize(data.name);
        $('hudDiff').textContent = diffLabel(data.difficulty);
        $('hudDiff').className = diffClass(data.difficulty);
        $('hudTime').textContent = fmtTime(data.timeLeft);
        $('hudGoal').textContent = normalize(data.goal);
        $('hudRank').textContent = normalize(data.rankText);
        $('hudTeam').textContent = data.teamName ? normalize(data.teamName) : '';
        show($('hudTeam'), !!data.teamName);
        var teams = $('hudTeams');
        if (data.teamLine) {
            show(teams, true);
            $('hudScoreA').textContent = String(data.scoreA || 0);
            $('hudScoreB').textContent = String(data.scoreB || 0);
        } else {
            show(teams, false);
        }
        show($('hud'), true);
    }

    function hideHud() {
        show($('hud'), false);
    }

    function showResults(data) {
        if (!data) { return; }
        $('resultsName').textContent = normalize(data.name);
        $('resultsDiff').textContent = diffLabel(data.difficulty);
        $('resultsDiff').className = diffClass(data.difficulty);
        $('resultsPlace').textContent = data.place > 0 ? ordinal(data.place) : '—';
        $('resultsTime').textContent = data.time || '—';
        $('resultsScore').textContent = data.score ? String(data.score) : '—';
        var hasTime = !!data.time;
        show($('resultsTime').parentNode, hasTime);
        show($('resultsScore').parentNode, !hasTime);
        $('resultsXp').textContent = '+' + (data.xp || 0) + ' XP';
        $('resultsReward').textContent = normalize(data.reward);
        resultsDeadline = Date.now() + (Number(data.seconds) || 8) * 1000;

        var list = $('resultsList');
        clear(list);
        var top = data.top || [];
        for (var index = 0; index < top.length; index += 1) {
            var row = top[index];
            var item = el('li', 'results-row' + (row.name === data.name ? ' is-me' : ''));
            item.appendChild(el('span', 'results-row-rank', ordinal(row.place)));
            item.appendChild(el('span', 'results-row-name', normalize(row.name)));
            item.appendChild(el('span', 'results-row-detail', normalize(row.detail)));
            list.appendChild(item);
        }
        if (!top.length) {
            list.appendChild(el('li', 'results-row', 'No finishers this time'));
        }
        show($('results'), true);
        startTicker();
    }

    function hideResults() {
        show($('results'), false);
    }

    function countdown(value) {
        var node = $('countdown');
        if (value === 'go') {
            $('countdownValue').textContent = 'GO';
            show(node, true);
            window.setTimeout(function () { show(node, false); }, 700);
            return;
        }
        $('countdownValue').textContent = String(value);
        node.className = 'countdown';
        show(node, true);
        window.setTimeout(function () {
            if ($('countdownValue').textContent === String(value)) { show(node, false); }
        }, 950);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TICKER (one interval, stopped while the page is hidden)
    // ─────────────────────────────────────────────────────────────────────────

    function tick() {
        if (document.hidden) { return; }

        if (!$('notice').hasAttribute('hidden') && noticeDeadline) {
            var left = Math.max(0, (noticeDeadline - Date.now()) / 1000);
            $('noticeTimer').textContent = fmtTime(left);
            var barNode = $('noticeBar');
            if (barNode) {
                barNode.style.transform = 'scaleX(' + Math.max(0, Math.min(1, left / noticeDuration)) + ')';
            }
            if (left <= 0) { shrinkToPill(); }
        }

        if (!$('pill').hasAttribute('hidden') && pillDeadline) {
            var pillLeft = Math.max(0, (pillDeadline - Date.now()) / 1000);
            $('pillTime').textContent = 'starts in ' + fmtTime(pillLeft);
            if (pillLeft <= 0) { show($('pill'), false); }
        }

        if (!$('results').hasAttribute('hidden') && resultsDeadline) {
            var resultsLeft = Math.max(0, Math.ceil((resultsDeadline - Date.now()) / 1000));
            $('resultsFoot').textContent = 'Returning to the city in ' + resultsLeft + 's';
        }
    }

    function startTicker() {
        if (ticker !== null || document.hidden) { return; }
        ticker = window.setInterval(tick, 200);
        tick();
    }

    function stopTicker() {
        if (ticker !== null) {
            window.clearInterval(ticker);
            ticker = null;
        }
    }

    function stopAllTimers() {
        stopTicker();
        stopMinigame();
    }

    function restartTimers() {
        if (!$('notice').hasAttribute('hidden') || !$('pill').hasAttribute('hidden') ||
            !$('results').hasAttribute('hidden')) {
            startTicker();
        }
        if (minigame) { startMinigameAnimation(); }
    }

    document.addEventListener('visibilitychange', function () {
        if (document.hidden) { stopAllTimers(); } else { restartTimers(); }
    });

    // ─────────────────────────────────────────────────────────────────────────
    // MINIGAME (fishing timing bar)
    // ─────────────────────────────────────────────────────────────────────────

    function startMinigame(data) {
        minigame = {
            startedAt: Date.now(),
            duration: Number(data.duration) || 2600,
            target: Number(data.target) || 0.82
        };
        $('mgTitle').textContent = 'Fishing';
        $('mgHint').textContent = 'Press E when the bar is in the green';
        show($('minigame'), true);
        startMinigameAnimation();
    }

    function startMinigameAnimation() {
        stopMinigame();
        if (!minigame || document.hidden) { return; }
        var step = function () {
            if (!minigame) { return; }
            var elapsed = Date.now() - minigame.startedAt;
            var position = Math.min(1, elapsed / minigame.duration);
            $('mgBar').style.left = (position * 100).toFixed(2) + '%';
            if (position < 1) {
                minigameFrame = window.requestAnimationFrame(step);
            }
        };
        minigameFrame = window.requestAnimationFrame(step);
    }

    function stopMinigame() {
        if (minigameFrame !== null) {
            window.cancelAnimationFrame(minigameFrame);
            minigameFrame = null;
        }
    }

    function hideMinigame() {
        stopMinigame();
        minigame = null;
        show($('minigame'), false);
    }

    function minigameClick(event) {
        if (!minigame) { return; }
        var track = event ? event.currentTarget : null;
        var position = 0.5;
        if (track && track.getBoundingClientRect) {
            var rect = track.getBoundingClientRect();
            if (rect.width > 0) {
                position = Math.max(0, Math.min(1, (event.clientX - rect.left) / rect.width));
            }
        }
        var quality = Math.max(0, 1 - Math.abs(position - minigame.target) / 0.32);
        post('be:minigame', { quality: quality, position: position });
        hideMinigame();
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PATIENT PANEL (/events)
    // ─────────────────────────────────────────────────────────────────────────

    var PANEL_TABS = ['next', 'schedule', 'profile', 'missions', 'leaderboards', 'rewards'];

    function openPanel(tab) {
        panelTab = tab || 'next';
        setTabActive($('panelTabs'), panelTab);
        show($('panel'), true);
        closeOtherOverlays('panel');
        screenStack.push('panel');
        loadPanelTab(panelTab);
    }

    function renderPanelTab(body, tab, data) {
        if (tab === 'next') { renderPanelNext(body, data); }
        else if (tab === 'schedule') { renderPanelSchedule(body, data); }
        else if (tab === 'profile') { renderPanelProfile(body, data); }
        else if (tab === 'missions') { renderPanelMissions(body, data); }
        else if (tab === 'leaderboards') { renderPanelLeaderboards(body, data); }
        else if (tab === 'rewards') { renderPanelRewards(body, data); }
        if (data.seasonNumber || data.season) {
            $('panelSeason').textContent = 'Season ' + (data.seasonNumber || data.season);
        }
    }

    function loadPanelTab(tab) {
        var body = $('panelBody');
        setTabActive($('panelTabs'), tab);
        clear(body);
        if (DEMO) {
            renderPanelTab(body, tab, demoPanel(tab));
            return;
        }
        body.appendChild(el('div', 'empty', 'Loading…'));
        api('panel:' + tab, {}, function (response) {
            clear(body);
            if (!response || response.ok !== true) {
                body.appendChild(el('div', 'empty', normalize(response && response.error ? response.error : 'No data')));
                return;
            }
            renderPanelTab(body, tab, response.data || {});
        });
    }

    function joinButton(runId, teams) {
        var row = el('div', 'item-actions');
        if (teams) {
            ['a', 'b'].forEach(function (team) {
                var button = el('button', 'btn btn-small', 'Join ' + (team === 'a' ? 'Team A' : 'Team B'));
                button.type = 'button';
                button.addEventListener('click', function () {
                    post('be:join', { runId: runId, team: team }).then(function () { closePanel(); });
                });
                row.appendChild(button);
            });
        }
        var join = el('button', 'btn btn-accent btn-small', 'Join');
        join.type = 'button';
        join.addEventListener('click', function () {
            post('be:join', { runId: runId }).then(function () { closePanel(); });
        });
        row.appendChild(join);
        return row;
    }

    function renderPanelNext(body, data) {
        var card = el('div', 'card card-accent');
        var head = el('div', 'card-head');
        head.appendChild(el('span', diffClass(data.notice ? data.notice.difficulty : (data.next ? data.next.difficulty : 'normal')),
            diffLabel(data.notice ? data.notice.difficulty : (data.next ? data.next.difficulty : 'normal'))));
        var meta = el('span', 'card-meta');
        if (data.notice) {
            meta.textContent = data.notice.joined + ' / ' + data.notice.max + ' joined';
        }
        head.appendChild(meta);
        card.appendChild(head);

        if (data.notice) {
            card.appendChild(el('h3', 'card-title', normalize(data.notice.name)));
            card.appendChild(el('p', 'card-sub', 'Starts in ' + fmtTime(data.notice.seconds)));
            if (data.notice.joinable) { card.appendChild(joinButton(data.notice.id, data.notice.teams)); }
        } else if (data.next) {
            card.appendChild(el('h3', 'card-title', normalize(data.next.label)));
            card.appendChild(el('p', 'card-sub', 'Starts in ' + fmtTime(Math.max(0, data.next.startsAt - Math.floor(Date.now() / 1000)))));
        } else {
            card.appendChild(el('h3', 'card-title', 'No event scheduled right now'));
            card.appendChild(el('p', 'card-sub', 'Auto event every ' + (data.interval || 30) + ' minutes'));
        }
        body.appendChild(card);

        body.appendChild(el('p', 'section-title', 'Running now'));
        var list = el('div', 'list');
        var running = data.running || [];
        if (!running.length) {
            list.appendChild(el('div', 'empty', 'Nothing is running.'));
        }
        running.forEach(function (run) {
            var row = el('div', 'row');
            row.appendChild(el('span', 'row-icon')).appendChild(el('i', 'fas fa-play'));
            var info = el('div', 'row-body');
            info.appendChild(el('p', 'row-name', normalize(run.name)));
            info.appendChild(el('p', 'row-sub', (run.players || 0) + ' / ' + (run.max || 16) + ' players   ·   ' + fmtTime(run.timeLeft)));
            row.appendChild(info);
            row.appendChild(el('span', 'chip is-accent', diffLabel(run.difficulty)));
            list.appendChild(row);
        });
        body.appendChild(list);

        if (data.myRun) {
            body.appendChild(el('p', 'section-title', 'Your run'));
            var mine = el('div', 'card');
            mine.appendChild(el('h3', 'card-title', normalize(data.myRun.name)));
            mine.appendChild(el('p', 'card-sub', fmtTime(data.myRun.timeLeft) + ' left'));
            var leave = el('button', 'btn btn-danger btn-small', 'Leave');
            leave.type = 'button';
            leave.addEventListener('click', function () {
                post('be:leave', {}).then(function () { loadPanelTab('next'); });
            });
            var actions = el('div', 'item-actions');
            actions.appendChild(leave);
            mine.appendChild(actions);
            body.appendChild(mine);
        }
    }

    function renderPanelSchedule(body, data) {
        var head = el('div', 'card');
        head.appendChild(el('h3', 'card-title', data.auto ? 'Auto events are on' : 'Auto events are off'));
        head.appendChild(el('p', 'card-sub', 'Every ' + (data.interval || 30) + ' minutes'));
        body.appendChild(head);

        body.appendChild(el('p', 'section-title', 'This week'));
        var week = el('div', 'grid grid-4');
        var days = data.days || {};
        for (var day = 0; day < 7; day += 1) {
            var column = el('div', 'day-column');
            column.appendChild(el('p', 'day-name', normalize(days[day] || ('Day ' + day))));
            var found = false;
            (data.bookings || []).forEach(function (booking) {
                if (Number(booking.day) === day) {
                    found = true;
                    var row = el('div', 'day-booking');
                    row.appendChild(el('span', 'day-booking-time', booking.time + ' '));
                    row.appendChild(el('span', '', normalize(booking.name)));
                    column.appendChild(row);
                }
            });
            if (!found) { column.appendChild(el('p', 'hint', '—')); }
            week.appendChild(column);
        }
        body.appendChild(week);
    }

    function renderPanelProfile(body, data) {
        var stats = el('div', 'stats');
        var entries = [
            ['Level ' + (data.level || 1), 'Level'],
            [String(data.seasonPoints || 0), 'Season points'],
            ['#' + (data.seasonRank || 0), 'Season rank'],
            [String(data.streak || 0) + ' days', 'Login streak'],
            [String(data.joined || 0), 'Events joined'],
            [String(data.wins || 0), 'Wins']
        ];
        entries.forEach(function (entry) {
            var stat = el('div', 'stat');
            stat.appendChild(el('p', 'stat-value', entry[0]));
            stat.appendChild(el('p', 'stat-label', entry[1]));
            stats.appendChild(stat);
        });
        body.appendChild(stats);

        if (data.title) {
            var titleCard = el('div', 'card card-accent');
            titleCard.appendChild(el('p', 'kicker', 'Title'));
            titleCard.appendChild(el('h3', 'card-title', normalize(data.title)));
            body.appendChild(titleCard);
        }

        var xp = el('div', 'card');
        xp.appendChild(el('p', 'kicker', 'XP'));
        var head = el('div', 'card-head');
        head.appendChild(el('h3', 'card-title', 'Level ' + (data.level || 1)));
        head.appendChild(el('span', 'card-meta', (data.levelXp || 0) + ' / ' + (data.levelNext || 0) + ' XP'));
        xp.appendChild(head);
        xp.appendChild(bar((data.levelNext || 0) > 0 ? (data.levelXp || 0) / data.levelNext : 1));
        body.appendChild(xp);

        body.appendChild(el('p', 'section-title', 'Badges'));
        var badges = el('div', 'badges');
        (data.badges || []).forEach(function (badge) {
            var node = el('span', 'badge' + (badge.unlocked ? '' : ' is-locked'));
            node.title = normalize(badge.desc);
            node.appendChild(el('i', badge.icon || 'fas fa-star'));
            node.appendChild(el('span', 'badge-text', normalize(badge.label)));
            badges.appendChild(node);
        });
        if (!(data.badges || []).length) { badges.appendChild(el('p', 'hint', 'No badges yet.')); }
        body.appendChild(badges);

        body.appendChild(el('p', 'section-title', 'Best times'));
        var best = el('div', 'list');
        (data.best || []).forEach(function (entry) {
            var row = el('div', 'row');
            var info = el('div', 'row-body');
            info.appendChild(el('p', 'row-name', normalize(entry.label)));
            info.appendChild(el('p', 'row-sub', (entry.entries || 0) + ' races'));
            row.appendChild(info);
            row.appendChild(el('span', 'row-meta', normalize(entry.best)));
            best.appendChild(row);
        });
        if (!(data.best || []).length) { best.appendChild(el('div', 'empty', 'Race something to set a time.')); }
        body.appendChild(best);
    }

    function renderPanelMissions(body, data) {
        if (data.enabled === false) {
            body.appendChild(el('div', 'empty', 'Missions are turned off.'));
            return;
        }
        var top = el('div', 'card');
        top.appendChild(el('h3', 'card-title', 'Daily missions'));
        top.appendChild(el('p', 'card-sub', 'New missions in ' + fmtTime(data.resetIn)));
        body.appendChild(top);

        var grid = el('div', 'missions');
        (data.missions || []).forEach(function (mission) {
            var card = el('div', 'mission' + (mission.done ? ' is-done' : ''));
            var head = el('div', 'mission-head');
            var icon = el('span', 'mission-icon');
            icon.appendChild(el('i', mission.icon || 'fas fa-tasks'));
            head.appendChild(icon);
            head.appendChild(el('span', 'mission-name', normalize(mission.label)));
            card.appendChild(head);
            card.appendChild(el('p', 'mission-desc', normalize(mission.desc)));
            card.appendChild(bar((mission.goal || 1) > 0 ? (mission.progress || 0) / mission.goal : 0,
                mission.done ? 'is-good' : ''));
            var foot = el('div', 'mission-foot');
            foot.appendChild(el('span', '', (mission.progress || 0) + ' / ' + (mission.goal || 1)));
            foot.appendChild(el('span', 'mission-reward', mission.done ? 'Complete' : normalize(mission.reward)));
            card.appendChild(foot);
            grid.appendChild(card);
        });
        body.appendChild(grid);
    }

    function renderLeaderboardGroup(group, target) {
        var wrap = el('div', 'lb-group');
        var head = el('div', 'lb-head');
        head.appendChild(el('p', 'lb-title', normalize(group.label)));
        if (group.me) {
            head.appendChild(el('span', 'lb-me', 'Your rank #' + group.me.rank + ' · ' + group.me.points + ' pts'));
        }
        wrap.appendChild(head);
        var rows = group.rows || [];
        if (!rows.length) {
            wrap.appendChild(el('p', 'hint', 'No entry yet.'));
            return wrap;
        }
        rows.forEach(function (row) {
            var line = el('div', 'lb-row' + (row.me ? ' is-me' : ''));
            line.appendChild(el('span', 'lb-rank', '#' + row.rank));
            line.appendChild(el('span', 'lb-name', normalize(row.name)));
            line.appendChild(el('span', 'lb-points', String(row.points)));
            wrap.appendChild(line);
        });
        if (group.me && group.me.rank > rows.length) {
            var mine = el('div', 'lb-row is-me');
            mine.appendChild(el('span', 'lb-rank', '#' + group.me.rank));
            mine.appendChild(el('span', 'lb-name', normalize(group.me.name)));
            mine.appendChild(el('span', 'lb-points', String(group.me.points)));
            wrap.appendChild(mine);
        }
        return wrap;
    }

    function renderPanelLeaderboards(body, data) {
        var tabs = el('div', 'tabs tabs-mini');
        var periods = [['week', 'Week'], ['season', 'Season'], ['all', 'All time']];
        periods.forEach(function (entry) {
            var button = el('button', 'tab' + (leaderboardPeriod === entry[0] ? ' is-active' : ''), entry[1]);
            button.type = 'button';
            button.addEventListener('click', function () {
                leaderboardPeriod = entry[0];
                loadPanelTab('leaderboards');
            });
            tabs.appendChild(button);
        });
        body.appendChild(tabs);
        body.appendChild(el('p', 'hint', 'Points: 1st = 10, 2nd = 7, 3rd = 5, 4th-5th = 2, then 1.'));

        var groups = data[leaderboardPeriod] || [];
        if (!groups.length) {
            body.appendChild(el('div', 'empty', 'No entry yet. Play an event!'));
            return;
        }
        groups.forEach(function (group) {
            body.appendChild(renderLeaderboardGroup(group, body));
        });
    }

    function renderPanelRewards(body, data) {
        var caps = el('div', 'grid grid-2');
        var money = el('div', 'card');
        money.appendChild(el('p', 'kicker', 'Event money today'));
        money.appendChild(el('h3', 'card-title', '$' + (data.money || 0) + ' / $' + (data.moneyCap || 0)));
        money.appendChild(bar((data.moneyCap || 0) > 0 ? (data.money || 0) / data.moneyCap : 0));
        caps.appendChild(money);

        var items = el('div', 'card');
        items.appendChild(el('p', 'kicker', 'Reward items today'));
        items.appendChild(el('h3', 'card-title', (data.items || 0) + ' / ' + (data.itemsCap || 0)));
        items.appendChild(bar((data.itemsCap || 0) > 0 ? (data.items || 0) / data.itemsCap : 0));
        caps.appendChild(items);
        body.appendChild(caps);

        var playtime = el('div', 'card');
        playtime.appendChild(el('p', 'kicker', 'Playtime'));
        playtime.appendChild(el('h3', 'card-title', (data.minutes || 0) + ' active minutes today'));
        if ((data.paid || 0) >= (data.maxPerDay || 8)) {
            playtime.appendChild(el('p', 'card-sub', 'All playtime rewards claimed for today'));
        } else {
            playtime.appendChild(el('p', 'card-sub', 'Next reward in ' + fmtTime((data.nextPlaytime || 0) * 60) +
                '  ·  ' + normalize(data.playtimeReward || '')));
        }
        body.appendChild(playtime);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // ADMIN PAGE
    // ─────────────────────────────────────────────────────────────────────────

    var ADMIN_TABS = ['events', 'schedule', 'running', 'results', 'rewards', 'season'];

    function openAdmin(data) {
        setTabActive($('adminTabs'), adminTab);
        show($('admin'), true);
        closeOtherOverlays('admin');
        screenStack.push('admin');
        if (data) {
            adminCache = data;
            renderAdminTab(adminTab);
        } else {
            loadAdmin();
        }
    }

    function loadAdmin() {
        if (DEMO) {
            adminCache = demoAdmin();
            typeCache = DEMO_TYPES;
            renderAdminTab(adminTab);
            return;
        }
        clear($('adminBody'));
        $('adminBody').appendChild(el('div', 'empty', 'Loading…'));
        api('admin:overview', {}, function (response) {
            if (!response || response.ok !== true) {
                clear($('adminBody'));
                $('adminBody').appendChild(el('div', 'empty', normalize(response && response.error ? response.error : 'No data')));
                return;
            }
            adminCache = response.data || {};
            typeCache = adminCache.types || [];
            renderAdminTab(adminTab);
        });
    }

    function renderAdminTab(tab) {
        var body = $('adminBody');
        clear(body);
        if (!adminCache) { return; }
        setTabActive($('adminTabs'), tab);
        if (tab === 'events') { renderAdminEvents(body); }
        else if (tab === 'schedule') { renderAdminSchedule(body); }
        else if (tab === 'running') { renderAdminRunning(body); }
        else if (tab === 'results') { loadAdminResults(body); }
        else if (tab === 'rewards') { renderAdminRewards(body); }
        else if (tab === 'season') { renderAdminSeason(body); }
        $('adminFoot').textContent = 'Season ' + ((adminCache.season && adminCache.season.number) || 1) +
            '  ·  ' + (adminCache.defs || []).length + ' events';
    }

    function renderAdminEvents(body) {
        var row = el('div', 'page-tools');
        var newButton = el('button', 'btn btn-accent', 'New event');
        newButton.type = 'button';
        newButton.addEventListener('click', openTypePicker);
        row.appendChild(newButton);
        body.appendChild(row);

        var grid = el('div', 'grid grid-3');
        var defs = adminCache.defs || [];
        if (!defs.length) {
            body.appendChild(el('div', 'empty', 'No events saved yet. Create one!'));
            return;
        }
        defs.forEach(function (def) {
            var card = el('div', 'def-card');
            var head = el('div', 'def-head');
            var icon = el('span', 'type-icon');
            icon.appendChild(el('i', def.icon || 'fas fa-flag'));
            head.appendChild(icon);
            head.appendChild(el('span', 'def-name', normalize(def.name)));
            card.appendChild(head);
            card.appendChild(el('p', 'def-sub', normalize(def.typeLabel) + '  ·  ' + (def.points || 0) + ' points'));

            var meta = el('div', 'def-head');
            meta.appendChild(el('span', diffClass(def.difficulty), diffLabel(def.difficulty)));
            var switchLabel = el('label', 'switch');
            var input = document.createElement('input');
            input.type = 'checkbox';
            input.checked = def.enabled === true;
            input.addEventListener('change', function () {
                api('admin:enable', { id: def.id, enabled: input.checked }, function () { loadAdmin(); });
            });
            switchLabel.appendChild(input);
            switchLabel.appendChild(el('span', 'switch-dot'));
            switchLabel.appendChild(el('span', '', def.enabled ? 'Enabled' : 'Disabled'));
            meta.appendChild(switchLabel);
            card.appendChild(meta);

            var actions = el('div', 'def-actions');
            actions.appendChild(adminButton('Start now', 'btn btn-small', function () {
                api('admin:start', { id: def.id }, function (response) {
                    if (response.ok) { closeEverything(); toast('Event started', 'success'); }
                    else { toast(response.error || 'Could not start', 'error'); }
                });
            }));
            actions.appendChild(adminButton('Test alone', 'btn btn-small', function () {
                api('admin:test', { id: def.id }, function (response) {
                    if (response.ok) { closeEverything(); toast('Test run started', 'success'); }
                    else { toast(response.error || 'Could not start', 'error'); }
                });
            }));
            actions.appendChild(adminButton('Edit', 'btn btn-small', function () {
                post('admin:edit', { def: def });
                closeEverything();
            }));
            actions.appendChild(adminButton('Duplicate', 'btn btn-small', function () {
                api('admin:duplicate', { id: def.id }, function () { loadAdmin(); });
            }));
            var del = adminButton('Delete', 'btn btn-small btn-danger', function () {
                if (del.getAttribute('data-confirm') === '1') {
                    api('admin:delete', { id: def.id }, function () { loadAdmin(); });
                } else {
                    del.setAttribute('data-confirm', '1');
                    del.textContent = 'Confirm?';
                }
            });
            actions.appendChild(del);
            card.appendChild(actions);
            grid.appendChild(card);
        });
        body.appendChild(grid);
    }

    function adminButton(label, className, onClick) {
        var button = el('button', className, label);
        button.type = 'button';
        button.addEventListener('click', onClick);
        return button;
    }

    function renderAdminSchedule(body) {
        var settings = adminCache.settings || {};
        var grid = el('div', 'settings-grid');

        grid.appendChild(settingToggle('Auto events', 'auto', settings.auto === true));
        grid.appendChild(settingNumber('Every (minutes)', 'interval', settings.interval || 30, 5, 240));
        grid.appendChild(settingNumber('Notice (seconds)', 'notice', settings.notice || 120, 15, 600));
        grid.appendChild(settingNumber('Min players online', 'minOnline', settings.minOnline || 2, 0, 200));
        grid.appendChild(settingNumber('No repeat within', 'noRepeat', settings.noRepeat || 3, 0, 20));
        grid.appendChild(settingNumber('Max parallel runs', 'maxParallel', settings.maxParallel || 2, 1, 10));
        grid.appendChild(settingToggle('Quiet hours', 'quietHours', settings.quietHours === true));
        grid.appendChild(settingText('Quiet from', 'quietFrom', settings.quietFrom || '03:00'));
        grid.appendChild(settingText('Quiet to', 'quietTo', settings.quietTo || '09:00'));
        grid.appendChild(settingToggle('Difficulty by online count', 'autoDifficulty', settings.autoDifficulty !== false));
        body.appendChild(grid);

        var mix = adminCache.difficultyMix;
        if (mix && mix.length) {
            body.appendChild(el('p', 'section-title', 'Difficulty by players online'));
            var mixList = el('div', 'list');
            mix.forEach(function (row) {
                var line = el('div', 'row');
                var info = el('div', 'row-body');
                info.appendChild(el('p', 'row-name', row.minOnline + ' - ' + row.maxOnline + ' online'));
                var names = [];
                ['normal', 'hard', 'veryhard'].forEach(function (key) {
                    if (row.allowed && row.allowed[key]) { names.push(diffLabel(key)); }
                });
                info.appendChild(el('p', 'row-sub', names.join(', ')));
                line.appendChild(info);
                mixList.appendChild(line);
            });
            body.appendChild(mixList);
        }

        var save = el('div', 'item-actions');
        save.appendChild(adminButton('Save settings', 'btn btn-accent', function () {
            saveSettings(body);
        }));
        body.appendChild(save);

        body.appendChild(el('p', 'section-title', 'Weekly calendar'));
        var add = el('div', 'card');
        add.appendChild(el('p', 'kicker', 'Book an event'));
        var form = el('div', 'field-row');
        var daySelect = document.createElement('select');
        daySelect.className = 'input';
        daySelect.id = 'bookingDay';
        var days = (adminCache.schedule && adminCache.schedule.days) || {};
        for (var day = 0; day < 7; day += 1) {
            var option = document.createElement('option');
            option.value = String(day);
            option.textContent = String(days[day] || ('Day ' + day));
            daySelect.appendChild(option);
        }
        form.appendChild(daySelect);

        var timeInput = document.createElement('input');
        timeInput.className = 'input';
        timeInput.id = 'bookingTime';
        timeInput.type = 'text';
        timeInput.placeholder = '20:00';
        timeInput.maxLength = 5;
        form.appendChild(timeInput);

        var eventSelect = document.createElement('select');
        eventSelect.className = 'input';
        eventSelect.id = 'bookingEvent';
        (adminCache.defs || []).forEach(function (def) {
            var option = document.createElement('option');
            option.value = String(def.id);
            option.textContent = def.name;
            eventSelect.appendChild(option);
        });
        form.appendChild(eventSelect);
        add.appendChild(form);
        var addActions = el('div', 'item-actions');
        addActions.appendChild(adminButton('Book', 'btn btn-small btn-accent', function () {
            api('admin:booking_add', {
                day: Number(daySelect.value),
                time: timeInput.value,
                defId: Number(eventSelect.value)
            }, function (response) {
                if (response.ok) { loadAdmin(); } else { toast(response.error || 'Could not book', 'error'); }
            });
        }));
        add.appendChild(addActions);
        body.appendChild(add);

        var week = el('div', 'grid grid-4');
        var bookings = (adminCache.schedule && adminCache.schedule.bookings) || [];
        for (var index = 0; index < 7; index += 1) {
            var column = el('div', 'day-column');
            column.appendChild(el('p', 'day-name', String(days[index] || ('Day ' + index))));
            var has = false;
            bookings.forEach(function (booking) {
                if (Number(booking.day) === index) {
                    has = true;
                    var row = el('div', 'day-booking');
                    row.appendChild(el('span', 'day-booking-time', booking.time + '  '));
                    row.appendChild(el('span', '', normalize(booking.name)));
                    var remove = el('button', 'btn btn-small btn-danger', '×');
                    remove.type = 'button';
                    remove.addEventListener('click', function () {
                        api('admin:booking_delete', { id: booking.id }, function () { loadAdmin(); });
                    });
                    row.appendChild(remove);
                    column.appendChild(row);
                }
            });
            if (!has) { column.appendChild(el('p', 'hint', '—')); }
            week.appendChild(column);
        }
        body.appendChild(week);
    }

    function settingToggle(label, key, checked) {
        var node = el('div', 'setting');
        node.appendChild(el('span', 'field-label', label));
        var switchLabel = el('label', 'switch');
        var input = document.createElement('input');
        input.type = 'checkbox';
        input.checked = checked === true;
        input.setAttribute('data-setting', key);
        input.setAttribute('data-kind', 'bool');
        switchLabel.appendChild(input);
        switchLabel.appendChild(el('span', 'switch-dot'));
        var valueLabel = el('span', '', checked ? 'On' : 'Off');
        switchLabel.appendChild(valueLabel);
        input.addEventListener('change', function () {
            valueLabel.textContent = input.checked ? 'On' : 'Off';
        });
        node.appendChild(switchLabel);
        return node;
    }

    function settingNumber(label, key, value, min, max) {
        var node = el('div', 'setting');
        node.appendChild(el('span', 'field-label', label));
        var input = document.createElement('input');
        input.className = 'input';
        input.type = 'number';
        input.value = String(value);
        input.min = String(min);
        input.max = String(max);
        input.setAttribute('data-setting', key);
        input.setAttribute('data-kind', 'number');
        node.appendChild(input);
        return node;
    }

    function settingText(label, key, value) {
        var node = el('div', 'setting');
        node.appendChild(el('span', 'field-label', label));
        var input = document.createElement('input');
        input.className = 'input';
        input.type = 'text';
        input.value = String(value);
        input.maxLength = 5;
        input.setAttribute('data-setting', key);
        input.setAttribute('data-kind', 'text');
        node.appendChild(input);
        return node;
    }

    function saveSettings(scope) {
        var payload = {};
        var nodes = scope.querySelectorAll('[data-setting]');
        for (var index = 0; index < nodes.length; index += 1) {
            var node = nodes[index];
            var key = node.getAttribute('data-setting');
            var kind = node.getAttribute('data-kind');
            if (kind === 'bool') { payload[key] = node.checked; }
            else if (kind === 'number') { payload[key] = Number(node.value); }
            else { payload[key] = node.value; }
        }
        api('admin:settings', { settings: payload }, function (response) {
            if (response.ok) { toast('Settings saved', 'success'); loadAdmin(); }
            else { toast(response.error || 'Could not save', 'error'); }
        });
    }

    function renderAdminRunning(body) {
        var running = adminCache.running || [];
        if (!running.length) {
            body.appendChild(el('div', 'empty', 'No run is active.'));
            return;
        }
        var list = el('div', 'list');
        running.forEach(function (run) {
            var card = el('div', 'def-card');
            var head = el('div', 'def-head');
            head.appendChild(el('span', 'def-name', normalize(run.name)));
            head.appendChild(el('span', diffClass(run.difficulty), diffLabel(run.difficulty)));
            head.appendChild(el('span', 'card-meta', (run.playerCount || 0) + ' / ' + (run.max || 16)));
            card.appendChild(head);
            card.appendChild(el('p', 'def-sub', 'State: ' + normalize(run.state) + '  ·  ' + fmtTime(run.timeLeft) +
                ' left  ·  bucket ' + (run.bucket || 0)));

            var table = el('table', 'results-table');
            var thead = el('thead');
            var headRow = el('tr');
            ['#', 'Player', 'Team', 'Score', ''].forEach(function (text) {
                headRow.appendChild(el('th', '', text));
            });
            thead.appendChild(headRow);
            table.appendChild(thead);
            var tbody = el('tbody');
            (run.players || []).forEach(function (player) {
                var row = el('tr');
                row.appendChild(el('td', '', String(player.place || '')));
                row.appendChild(el('td', '', normalize(player.name)));
                row.appendChild(el('td', '', normalize(player.teamName || '-')));
                row.appendChild(el('td', '', String(player.score || 0)));
                var action = el('td');
                action.appendChild(adminButton('Kick', 'btn btn-small btn-danger', function () {
                    api('admin:kick', { runId: run.id, src: player.src }, function () { loadAdmin(); });
                }));
                row.appendChild(action);
                tbody.appendChild(row);
            });
            table.appendChild(tbody);
            card.appendChild(table);

            var actions = el('div', 'item-actions');
            actions.appendChild(adminButton('Stop (no rewards)', 'btn btn-small btn-danger', function () {
                api('admin:stop', { runId: run.id }, function () { loadAdmin(); });
            }));
            actions.appendChild(adminButton('End now and pay', 'btn btn-small btn-accent', function () {
                api('admin:endpay', { runId: run.id }, function () { loadAdmin(); });
            }));
            card.appendChild(actions);
            list.appendChild(card);
        });
        body.appendChild(list);
    }

    function loadAdminResults(body) {
        clear(body);
        if (DEMO) {
            body.appendChild(el('p', 'section-title', 'Last 100 results'));
            body.appendChild(el('div', 'empty', 'Demo data: results appear here after a live run.'));
            return;
        }
        body.appendChild(el('div', 'empty', 'Loading…'));
        api('admin:results', {}, function (response) {
            clear(body);
            if (!response || response.ok !== true) {
                body.appendChild(el('div', 'empty', 'No data'));
                return;
            }
            var data = response.data || {};
            var recent = data.recent || [];
            body.appendChild(el('p', 'section-title', 'Last 100 results'));
            if (!recent.length) {
                body.appendChild(el('div', 'empty', 'No results stored yet.'));
            } else {
                var table = el('table', 'results-table');
                var thead = el('thead');
                var headRow = el('tr');
                ['When', 'Player', 'Type', 'Place', 'Score', 'Time', 'XP'].forEach(function (text) {
                    headRow.appendChild(el('th', '', text));
                });
                thead.appendChild(headRow);
                table.appendChild(thead);
                var tbody = el('tbody');
                recent.forEach(function (row) {
                    var line = el('tr');
                    line.appendChild(el('td', '', row.when));
                    line.appendChild(el('td', '', normalize(row.name)));
                    line.appendChild(el('td', '', normalize(row.type)));
                    line.appendChild(el('td', '', String(row.place)));
                    line.appendChild(el('td', '', String(row.score)));
                    line.appendChild(el('td', '', row.timeMs > 0 ? fmtTime(row.timeMs / 1000) : '-'));
                    line.appendChild(el('td', '', String(row.xp)));
                    tbody.appendChild(line);
                });
                table.appendChild(tbody);
                body.appendChild(table);
            }

            var columns = el('div', 'two-col');
            var weekly = el('div');
            weekly.appendChild(el('p', 'section-title', 'This week top 10'));
            (data.weeklyTop || []).forEach(function (group) { weekly.appendChild(renderLeaderboardGroup(group)); });
            columns.appendChild(weekly);

            var season = el('div');
            season.appendChild(el('p', 'section-title', 'This season top 10'));
            (data.seasonTop || []).forEach(function (group) { season.appendChild(renderLeaderboardGroup(group)); });
            columns.appendChild(season);
            body.appendChild(columns);
        });
    }

    function renderAdminRewards(body) {
        var settings = adminCache.settings || {};
        var grid = el('div', 'settings-grid');
        grid.appendChild(settingNumber('Event money per day', 'moneyCap', settings.moneyCap || 25000, 0, 100000000));
        grid.appendChild(settingNumber('Reward items per day', 'itemsCap', settings.itemsCap || 10, 0, 1000));
        grid.appendChild(settingNumber('Playtime reward (money)', 'playtimeReward', settings.playtimeReward || 1000, 0, 1000000));
        grid.appendChild(settingToggle('Playtime rewards', 'playtimeEnabled', settings.playtimeEnabled !== false));
        grid.appendChild(settingToggle('Streak rewards', 'streakEnabled', settings.streakEnabled !== false));
        grid.appendChild(settingToggle('Level rewards', 'levelRewards', settings.levelRewards !== false));
        grid.appendChild(settingToggle('Daily missions', 'missionsEnabled', settings.missionsEnabled !== false));
        body.appendChild(grid);

        body.appendChild(el('p', 'section-title', 'Mission list'));
        var list = el('div', 'list');
        var missions = adminCache.missions || [];
        if (!missions.length) {
            list.appendChild(el('div', 'empty', 'Missions are defined in config.lua (Config.Missions).'));
        }
        missions.forEach(function (mission) {
            var row = el('div', 'row');
            var icon = el('span', 'row-icon');
            icon.appendChild(el('i', mission.icon || 'fas fa-tasks'));
            row.appendChild(icon);
            var info = el('div', 'row-body');
            info.appendChild(el('p', 'row-name', normalize(mission.label || mission.id)));
            info.appendChild(el('p', 'row-sub', 'Goal ' + (mission.goal || 0) + '  ·  ' + normalize(mission.metric || '')));
            row.appendChild(info);
            list.appendChild(row);
        });
        body.appendChild(list);

        var actions = el('div', 'item-actions');
        actions.appendChild(adminButton('Save rewards', 'btn btn-accent', function () {
            saveSettings(body);
        }));
        body.appendChild(actions);
    }

    function renderAdminSeason(body) {
        var season = adminCache.season || {};
        var kpis = el('div', 'kpis');
        [['Season', season.number || 1], ['Started', season.startText || '-'], ['Ends', season.endText || '-'],
            ['Days left', season.daysLeft || 0]].forEach(function (entry) {
            var kpi = el('div', 'kpi');
            kpi.appendChild(el('p', 'kpi-value', String(entry[1])));
            kpi.appendChild(el('p', 'kpi-label', entry[0]));
            kpis.appendChild(kpi);
        });
        body.appendChild(kpis);

        var card = el('div', 'card');
        card.appendChild(el('h3', 'card-title', 'End the season now'));
        card.appendChild(el('p', 'card-sub', 'The top 3 get their title and reward, the season points reset and the next season starts.'));
        var actions = el('div', 'item-actions');
        var end = adminButton('End season now', 'btn btn-danger', function () {
            if (end.getAttribute('data-confirm') === '1') {
                api('admin:season_end', {}, function (response) {
                    if (response.ok) { toast('Season ended', 'success'); loadAdmin(); }
                    else { toast(response.error || 'Could not end the season', 'error'); }
                });
            } else {
                end.setAttribute('data-confirm', '1');
                end.textContent = 'Confirm end season';
            }
        });
        actions.appendChild(end);
        card.appendChild(actions);
        body.appendChild(card);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TYPE PICKER
    // ─────────────────────────────────────────────────────────────────────────

    function openTypePicker() {
        show($('typePicker'), true);
        screenStack.push('typePicker');
        var body = $('typePickerBody');
        clear(body);
        var types = typeCache || [];
        if (!types.length) {
            body.appendChild(el('div', 'empty', 'The event types are still loading.'));
            return;
        }
        var groups = { normal: [], hard: [], veryhard: [] };
        types.forEach(function (type) {
            var key = type.difficulty || 'normal';
            if (!groups[key]) { groups[key] = []; }
            groups[key].push(type);
        });
        ['normal', 'hard', 'veryhard'].forEach(function (difficulty) {
            var list = groups[difficulty] || [];
            if (!list.length) { return; }
            body.appendChild(el('p', 'section-title', diffLabel(difficulty)));
            var grid = el('div', 'type-grid');
            list.forEach(function (type) {
                var card = el('button', 'type-card');
                card.type = 'button';
                var icon = el('span', 'type-icon');
                icon.appendChild(el('i', type.icon || 'fas fa-flag'));
                card.appendChild(icon);
                card.appendChild(el('span', 'type-name', normalize(type.label)));
                card.appendChild(el('span', 'type-line', normalize(type.line)));
                var kinds = (type.kinds || []).map(function (kind) { return kind.label; }).join(', ');
                card.appendChild(el('span', 'type-kinds', normalize(kinds)));
                card.addEventListener('click', function () {
                    show($('typePicker'), false);
                    post('admin:new', { type: type.id });
                });
                grid.appendChild(card);
            });
            body.appendChild(grid);
        });
    }

    // ─────────────────────────────────────────────────────────────────────────
    // BUILDER CARD AND FORM
    // ─────────────────────────────────────────────────────────────────────────

    function renderBuilderCard(data) {
        if (!data || data.active === false) {
            show($('builderCard'), false);
            return;
        }
        $('builderTitle').textContent = 'Building ' + normalize(data.typeLabel || '');
        var list = $('builderList');
        clear(list);
        (data.kinds || []).forEach(function (kind, index) {
            var row = el('div', 'builder-row' + (index + 1 === Number(data.selected) ? ' is-selected' : '') +
                (kind.count >= kind.min ? ' is-done' : ''));
            var icon = el('span', 'builder-row-icon');
            icon.appendChild(el('i', kind.count >= kind.min ? 'fas fa-check' : (kind.icon || 'fas fa-map-marker')));
            row.appendChild(icon);
            row.appendChild(el('span', 'builder-row-label', normalize(kind.label)));
            row.appendChild(el('span', 'builder-row-count', kind.count + '/' + kind.max));
            list.appendChild(row);
        });
        show($('builderCard'), true);
    }

    function showBuilderForm(data) {
        var def = data.def || {};
        var settings = def.settings || {};
        $('builderFormTitle').textContent = 'Save ' + normalize(data.typeLabel || 'event');
        $('bfName').value = def.name || '';
        $('bfDifficulty').value = def.difficulty || data.typeDifficulty || 'normal';
        $('bfVehicle').value = settings.vehicle || '';
        $('bfMinPlayers').value = String(settings.minPlayers || 2);
        $('bfMaxPlayers').value = String(settings.maxPlayers || 16);
        $('bfTimeLimit').value = String(settings.timeLimit || 600);
        $('bfLaps').value = String(settings.laps || 1);
        $('bfEnabled').checked = def.enabled !== false;
        $('bfMeta').textContent = (data.points || 0) + ' points placed  ·  ' + normalize(data.typeLabel || '');
        show($('builderForm'), true);
        screenStack.push('builderForm');
    }

    function submitBuilderForm() {
        var settings = {
            minPlayers: Number($('bfMinPlayers').value) || 1,
            maxPlayers: Number($('bfMaxPlayers').value) || 16,
            timeLimit: Number($('bfTimeLimit').value) || 600,
            laps: Number($('bfLaps').value) || 1
        };
        var vehicle = $('bfVehicle').value;
        if (vehicle) { settings.vehicle = vehicle; }
        post('builder:submit', {
            name: $('bfName').value,
            difficulty: $('bfDifficulty').value,
            settings: settings
        });
        show($('builderForm'), false);
        screenStack = [];
    }

    // ─────────────────────────────────────────────────────────────────────────
    // SCREEN HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    function setTabActive(nav, tab) {
        if (!nav) { return; }
        var buttons = nav.querySelectorAll('.tab');
        for (var index = 0; index < buttons.length; index += 1) {
            var button = buttons[index];
            if (button.getAttribute('data-tab') === tab) { button.className = 'tab is-active'; }
            else { button.className = 'tab'; }
        }
    }

    function closePanel() {
        show($('panel'), false);
        closeFocus();
    }

    function closeEverything() {
        ['panel', 'admin', 'typePicker', 'builderForm', 'results'].forEach(function (id) {
            show($(id), false);
        });
        closeFocus();
        screenStack = [];
    }

    function closeOtherOverlays(exceptId) {
        ['panel', 'admin', 'typePicker', 'builderForm'].forEach(function (id) {
            if (id !== exceptId) { show($(id), false); }
        });
    }

    function closeTop() {
        var top = screenStack.pop();
        if (top === 'builderForm') {
            post('builder:cancel', {});
            show($('builderForm'), false);
            return;
        }
        if (top === 'typePicker') {
            show($('typePicker'), false);
            return;
        }
        if (top === 'admin') { show($('admin'), false); closeFocus(); return; }
        if (top === 'panel') { show($('panel'), false); closeFocus(); return; }
        closeEverything();
    }

    // ─────────────────────────────────────────────────────────────────────────
    // NUI MESSAGES
    // ─────────────────────────────────────────────────────────────────────────

    window.addEventListener('message', function (event) {
        var message = event.data;
        if (!message || typeof message.action !== 'string') { return; }
        var data = message.data;

        if (message.action === 'notice') { showNotice(data || {}); }
        else if (message.action === 'noticeHide') { hideNotice(); }
        else if (message.action === 'hudShow') { show($('hud'), true); }
        else if (message.action === 'hud') { showHud(data || {}); }
        else if (message.action === 'hudHide') { hideHud(); }
        else if (message.action === 'results') { showResults(data || {}); }
        else if (message.action === 'resultsHide') { hideResults(); }
        else if (message.action === 'countdown') { countdown(data && data.value); }
        else if (message.action === 'open') {
            var screen = data && data.screen;
            if (screen === 'admin') { openAdmin(data.data); }
            else { openPanel('next'); }
        }
        else if (message.action === 'panelTab') { panelTab = (data && data.tab) || 'next'; setTabActive($('panelTabs'), panelTab); loadPanelTab(panelTab); }
        else if (message.action === 'close') { closeEverything(); }
        else if (message.action === 'builder') { renderBuilderCard(data || {}); }
        else if (message.action === 'builderCardHide') { show($('builderCard'), false); }
        else if (message.action === 'builderForm') { showBuilderForm(data || {}); }
        else if (message.action === 'builderFormHide') { show($('builderForm'), false); }
        else if (message.action === 'minigame') { startMinigame(data || {}); }
        else if (message.action === 'minigameHide') { hideMinigame(); }
        else if (message.action === 'adminRefresh') { if (!$('admin').hasAttribute('hidden')) { loadAdmin(); } }
        else if (message.action === 'toast') { toast(normalize(data && data.text), data && data.kind); }
        else if (message.action === 'bbTheme') { /* the theme script paints the page */ }
    });

    // ─────────────────────────────────────────────────────────────────────────
    // CLICKS AND KEYS
    // ─────────────────────────────────────────────────────────────────────────

    document.addEventListener('click', function (event) {
        var target = event.target;
        while (target && target !== document) {
            if (target.hasAttribute && target.hasAttribute('data-close')) {
                var id = target.getAttribute('data-close');
                if (id === 'builderForm') { post('builder:cancel', {}); }
                show($(id), false);
                if (id === 'panel' || id === 'admin') { closeFocus(); }
                return;
            }
            target = target.parentNode;
        }
    });

    document.addEventListener('keydown', function (event) {
        if (event.key === 'Escape') {
            closeTop();
            return;
        }
        if (minigame && (event.key === 'e' || event.key === 'E')) {
            post('be:minigame', { quality: null });
            hideMinigame();
        }
    });

    $('noticeMute').addEventListener('click', function (event) {
        event.stopPropagation();
        post('be:mute', { muted: true });
        hideNotice();
    });

    $('pill').addEventListener('click', function () {
        post('be:join', { runId: noticeRunId });
        show($('pill'), false);
    });

    $('panelTabs').addEventListener('click', function (event) {
        var tab = event.target.getAttribute && event.target.getAttribute('data-tab');
        if (tab) { panelTab = tab; loadPanelTab(tab); }
    });

    $('adminTabs').addEventListener('click', function (event) {
        var tab = event.target.getAttribute && event.target.getAttribute('data-tab');
        if (tab) { adminTab = tab; renderAdminTab(tab); }
    });

    $('mgTrack').addEventListener('click', minigameClick);

    $('bfSave').addEventListener('click', submitBuilderForm);
    $('bfCancel').addEventListener('click', function () {
        post('builder:cancel', {});
        show($('builderForm'), false);
        screenStack = [];
    });

    // ─────────────────────────────────────────────────────────────────────────
    // DEMO MODE (?screen=... and ?theme=...)
    // ─────────────────────────────────────────────────────────────────────────

    var DEMO_TYPES = [
        { id: 'delivery', label: 'Parcel Delivery', difficulty: 'normal', icon: 'fas fa-box-open',
          line: 'Grab a van, load the parcels and hit every drop before the clock runs out.',
          combat: false, kinds: [{ kind: 'start', label: 'Start', icon: 'fas fa-play', min: 1, max: 1 },
              { kind: 'depot', label: 'Depot', icon: 'fas fa-warehouse', min: 1, max: 1 },
              { kind: 'drop', label: 'Drop point', icon: 'fas fa-box', min: 5, max: 20 }],
          defaults: { minPlayers: 1, maxPlayers: 20, timeLimit: 600, vehicle: 'speedo' } },
        { id: 'treasure', label: 'Treasure Hunt', difficulty: 'normal', icon: 'fas fa-gem',
          line: 'Hidden treasure inside the search area. Dig up the most.', combat: false,
          kinds: [{ kind: 'start', label: 'Start', icon: 'fas fa-play', min: 1, max: 1 },
              { kind: 'area', label: 'Search area', icon: 'fas fa-circle', min: 1, max: 1, area: true },
              { kind: 'treasure', label: 'Treasure spot', icon: 'fas fa-gem', min: 5, max: 30 }],
          defaults: { minPlayers: 1, maxPlayers: 20, timeLimit: 600 } },
        { id: 'car_race', label: 'Car Race', difficulty: 'hard', icon: 'fas fa-flag-checkered',
          line: 'Full throttle through every checkpoint. Fastest time wins.', combat: false,
          kinds: [{ kind: 'grid', label: 'Grid', icon: 'fas fa-flag', min: 1, max: 1 },
              { kind: 'checkpoint', label: 'Checkpoint', icon: 'fas fa-map-marker-alt', min: 2, max: 30 },
              { kind: 'finish', label: 'Finish', icon: 'fas fa-flag-checkered', min: 1, max: 1 }],
          defaults: { minPlayers: 2, maxPlayers: 16, timeLimit: 600, laps: 1, vehicle: 'sultan' } },
        { id: 'heist', label: 'Heist', difficulty: 'veryhard', icon: 'fas fa-mask',
          line: 'Robbers take the loot and escape, guards try to stop them.', combat: true,
          kinds: [{ kind: 'start_a', label: 'Team A start', icon: 'fas fa-users', min: 1, max: 1 },
              { kind: 'start_b', label: 'Team B start', icon: 'fas fa-users', min: 1, max: 1 },
              { kind: 'vault', label: 'Vault', icon: 'fas fa-vault', min: 1, max: 1 },
              { kind: 'loot', label: 'Loot spot', icon: 'fas fa-sack-dollar', min: 2, max: 4 },
              { kind: 'escape', label: 'Escape point', icon: 'fas fa-car-side', min: 1, max: 1 }],
          defaults: { minPlayers: 4, maxPlayers: 16, timeLimit: 900, teams: true, teamSize: 8 } }
    ];

    var DEMO_DEFS = [
        { id: 1, name: 'Parcel Rush', type: 'delivery', typeLabel: 'Parcel Delivery', difficulty: 'normal',
          icon: 'fas fa-box-open', enabled: true, points: 8, settings: {} },
        { id: 2, name: 'City Sprint', type: 'car_race', typeLabel: 'Car Race', difficulty: 'hard',
          icon: 'fas fa-flag-checkered', enabled: true, points: 7, settings: { laps: 1 } },
        { id: 3, name: 'Pacific Score', type: 'heist', typeLabel: 'Heist', difficulty: 'veryhard',
          icon: 'fas fa-mask', enabled: false, points: 6, settings: {} }
    ];

    function demoTheme() {
        var params = new URLSearchParams(window.location.search);
        var theme = params.get('theme');
        if (!theme) { return; }
        var style = window.getComputedStyle(document.documentElement);
        var hex = style.getPropertyValue('--bb-theme-' + theme).trim();
        if (!hex) { return; }
        if (window.BBTheme && typeof window.BBTheme.preview === 'function') {
            window.BBTheme.preview({ accent: hex });
            return;
        }
        var number = parseInt(hex.slice(1), 16);
        var red = (number >> 16) & 255;
        var green = (number >> 8) & 255;
        var blue = number & 255;
        var root = document.documentElement;
        var shift = function (amount) {
            var r = Math.max(0, Math.min(255, Math.round(red + amount)));
            var g = Math.max(0, Math.min(255, Math.round(green + amount)));
            var b = Math.max(0, Math.min(255, Math.round(blue + amount)));
            return { hex: '#' + ((1 << 24) + (r << 16) + (g << 8) + b).toString(16).slice(1), rgb: r + ', ' + g + ', ' + b };
        };
        var light = shift(28);
        var dark = shift(-24);
        root.style.setProperty('--bb-accent', hex);
        root.style.setProperty('--bb-accent-rgb', red + ', ' + green + ', ' + blue);
        root.style.setProperty('--bb-accent-light', light.hex);
        root.style.setProperty('--bb-accent-light-rgb', light.rgb);
        root.style.setProperty('--bb-accent-dark', dark.hex);
        root.style.setProperty('--bb-accent-dark-rgb', dark.rgb);
        root.style.setProperty('--bb-gradient',
            'linear-gradient(90deg, ' + light.hex + ', ' + hex + ', ' + dark.hex + ')');
    }

    function demoNoticeData() {
        return {
            runId: 'demo-1', name: 'Parcel Rush', difficulty: 'normal', icon: 'fas fa-box-open',
            line: 'Grab a van, load the parcels and hit every drop before the clock runs out.',
            reward: '$5,000 + 120 XP', joined: 6, max: 16, seconds: 112, teams: false, key: 'F7'
        };
    }

    function demoHudData(teams) {
        return {
            name: teams ? 'King of Legion' : 'City Sprint',
            difficulty: teams ? 'veryhard' : 'hard',
            timeLeft: 214, goal: teams ? 'Hold the zone' : 'Checkpoint 4 / 7',
            rankText: teams ? '' : '2nd / 6', teamName: teams ? 'Team A' : '',
            teamLine: teams ? '12 - 9' : null, scoreA: 12, scoreB: 9
        };
    }

    function demoRun(demoScreen) {
        if (demoScreen === 'notice') { showNotice(demoNoticeData()); }
        else if (demoScreen === 'pill') {
            showPill({ name: 'Parcel Rush', difficulty: 'Normal', seconds: 96 });
        }
        else if (demoScreen === 'hud') { showHud(demoHudData(false)); }
        else if (demoScreen === 'teamhud') { showHud(demoHudData(true)); }
        else if (demoScreen === 'results') {
            showResults({
                name: 'City Sprint', difficulty: 'hard', place: 2, total: 6, time: '4:12', score: 0,
                xp: 140, reward: '$4,500 + 130 XP', seconds: 8,
                top: [{ name: 'Speedster', place: 1, detail: '3:58' }, { name: 'You', place: 2, detail: '4:12' },
                    { name: 'NightOwl', place: 3, detail: '4:20' }]
            });
        }
        else if (demoScreen === 'fishing') { startMinigame({ duration: 2600, target: 0.82 }); }
        else if (demoScreen === 'events' || demoScreen === 'missions' || demoScreen === 'profile') {
            openPanel(demoScreen === 'events' ? 'next' : demoScreen);
        }
        else if (demoScreen === 'admin') {
            adminCache = demoAdmin();
            typeCache = DEMO_TYPES;
            openAdmin(adminCache);
        }
        else if (demoScreen === 'types') {
            typeCache = DEMO_TYPES;
            show($('typePicker'), true);
            openTypePicker();
        }
        else { showNotice(demoNoticeData()); }
    }

    function demoAdmin() {
        return {
            defs: DEMO_DEFS, types: DEMO_TYPES,
            running: [{ id: '1-1', name: 'City Sprint', type: 'car_race', difficulty: 'hard', state: 'running',
                playerCount: 2, max: 16, bucket: 7001, timeLeft: 214, teams: false,
                players: [{ src: 3, name: 'You', team: null, teamName: null, place: 1, score: 0 },
                    { src: 7, name: 'NightOwl', team: null, teamName: null, place: 2, score: 0 }] }],
            settings: { auto: true, interval: 30, notice: 120, minOnline: 2, noRepeat: 3, maxParallel: 2,
                quietHours: false, quietFrom: '03:00', quietTo: '09:00', autoDifficulty: true,
                moneyCap: 25000, itemsCap: 10, playtimeReward: 1000, playtimeEnabled: true,
                streakEnabled: true, levelRewards: true, missionsEnabled: true },
            season: { number: 3, startText: '01.10.2026', endText: '31.10.2026', daysLeft: 23 },
            schedule: { auto: true, interval: 30, days: { 0: 'Sunday', 1: 'Monday', 2: 'Tuesday', 3: 'Wednesday',
                4: 'Thursday', 5: 'Friday', 6: 'Saturday' },
                bookings: [{ id: 1, day: 5, time: '20:00', defId: 2, name: 'City Sprint', enabled: true }] },
            limits: { moneyCap: 25000, itemsCap: 10, playtimeReward: 1000, maxParallel: 2 },
            missions: [
                { id: 'join_two', label: 'Join 2 events', goal: 2, metric: 'events_joined', icon: 'fas fa-ticket-alt' },
                { id: 'win_any', label: 'Win an event', goal: 1, metric: 'wins', icon: 'fas fa-trophy' }
            ]
        };
    }

    function demoPanel(tab) {
        if (tab === 'next') {
            return { notice: { id: 'demo-1', name: 'Parcel Rush', difficulty: 'normal', joined: 6, max: 16,
                seconds: 112, teams: false, joinable: true },
                running: [{ id: 'demo-2', name: 'City Sprint', difficulty: 'hard', players: 3, max: 16, timeLeft: 214 }],
                interval: 30, auto: true };
        }
        if (tab === 'schedule') {
            return { auto: true, interval: 30,
                days: { 0: 'Sunday', 1: 'Monday', 2: 'Tuesday', 3: 'Wednesday', 4: 'Thursday', 5: 'Friday', 6: 'Saturday' },
                bookings: [{ id: 1, day: 5, time: '20:00', name: 'City Sprint', difficulty: 'hard' }] };
        }
        if (tab === 'profile') {
            return { name: 'You', level: 12, xp: 4120, levelXp: 380, levelNext: 620, seasonPoints: 1840,
                seasonRank: 4, streak: 6, title: 'Season 2 #2', joined: 37, wins: 5, season: 3,
                badges: [{ id: 'first_win', label: 'First win', desc: 'Win any event.', icon: 'fas fa-medal', unlocked: true },
                    { id: 'ten_wins', label: 'Ten wins', desc: 'Win 10 events.', icon: 'fas fa-crown', unlocked: false },
                    { id: 'streak_7', label: 'Week streak', desc: 'Play 7 days in a row.', icon: 'fas fa-fire', unlocked: false }],
                best: [{ type: 'car_race', label: 'Car Race', best: '4:02', entries: 12 },
                    { type: 'delivery', label: 'Parcel Delivery', best: '—', entries: 4 }] };
        }
        if (tab === 'missions') {
            return { resetIn: 26000, enabled: true, missions: [
                { id: 'join_two', label: 'Join 2 events', desc: 'Any event counts.', icon: 'fas fa-ticket-alt',
                  goal: 2, progress: 1, done: false, reward: '$2,000', xp: 100 },
                { id: 'win_any', label: 'Win an event', desc: 'Finish first in any event.', icon: 'fas fa-trophy',
                  goal: 1, progress: 1, done: true, reward: '$5,000', xp: 150 },
                { id: 'play_hour', label: 'Play 60 active minutes', desc: 'Minutes only count while you are moving.',
                  icon: 'fas fa-clock', goal: 60, progress: 34, done: false, reward: '$4,000', xp: 100 }
            ] };
        }
        if (tab === 'leaderboards') {
            var group = { type: 'car_race', label: 'Car Race', me: { rank: 4, points: 62 },
                rows: [{ rank: 1, name: 'Speedster', points: 120, entries: 14 },
                    { rank: 2, name: 'NightOwl', points: 96, entries: 11 },
                    { rank: 3, name: 'Racer', points: 80, entries: 9 },
                    { rank: 4, name: 'You', points: 62, entries: 8, me: true }] };
            var data = { week: [group], season: [group], all: [group], seasonNumber: 3 };
            return data;
        }
        return { money: 12500, moneyCap: 25000, items: 4, itemsCap: 10, minutes: 96, nextPlaytime: 24,
            paid: 1, maxPerDay: 8, playtimeReward: '$1,000' };
    }

    function demoReply(route) {
        if (route === 'be:close' || route === 'be:join' || route === 'be:leave') { return { ok: true }; }
        return { ok: true };
    }

    function demoStart() {
        document.body.className = 'demo';
        show($('demoBadge'), true);
        var params = new URLSearchParams(window.location.search);
        var demoScreen = params.get('screen') || 'notice';
        demoTheme();

        if (demoScreen === 'events' || demoScreen === 'missions' || demoScreen === 'profile') {
            var tab = demoScreen === 'events' ? 'next' : demoScreen;
            panelTab = tab;
            show($('panel'), true);
            setTabActive($('panelTabs'), tab);
            loadPanelTab(tab);
            return;
        }

        demoRun(demoScreen);
    }

    if (DEMO) {
        if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', demoStart);
        } else {
            demoStart();
        }
    }
})();
