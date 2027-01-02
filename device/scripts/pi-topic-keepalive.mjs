#!/usr/bin/env node
// One tick: for every y700-elden topic directory (top-level README with
// "进度与下一步"), if no Pi session is live anywhere inside that topic, ask
// pi-peer-agent to launch one unattended agent there. Locks for device/test
// access stay on demand inside the topic agent; this script only guards its
// own tick and never wakes/reuses an existing session.
import { spawnSync } from 'node:child_process';
import { openSync, readdirSync, readFileSync, realpathSync } from 'node:fs';
import { createRequire } from 'node:module';
import { homedir } from 'node:os';
import { isAbsolute, join, relative, resolve } from 'node:path';

const pi = createRequire(join(homedir(), '.pi/agent/npm/package.json'));
const { HUB_PATHS, hubFetchJson, isLocalEndpoint, resolveHubEndpoint } = pi('pi-hub-client');
const { listLivePresence, peerSessionPresence } = pi('pi-session-registry/lib');
const cwd = realpathSync(join(import.meta.dirname, '..', '..'));
const dryRun = process.argv.includes('--dry-run');
const spawnDelayMs = Number.parseInt(process.env.PI_TOPIC_KEEPALIVE_SPAWN_DELAY_MS ?? '10000', 10);
const poolStatusUrl = process.env.PI_TOPIC_KEEPALIVE_POOL_STATUS_URL ?? 'http://127.0.0.1:4000/pool/status';

function fail(reason) {
    console.error('topic-keepalive:', reason);
    process.exit(1);
}

function canon(path) {
    try { return realpathSync(path); } catch { return resolve(path); }
}

function under(path, root) {
    const rel = relative(root, canon(path));
    return rel === '' || (!rel.startsWith('..') && !isAbsolute(rel));
}

function discoverTopics() {
    const topics = [];
    for (const entry of readdirSync(cwd, { withFileTypes: true })) {
        if (!entry.isDirectory() || entry.name.startsWith('.')) continue;
        const dir = join(cwd, entry.name);
        try {
            if (!readFileSync(join(dir, 'README.md'), 'utf8').includes('进度与下一步')) continue;
        } catch { continue; }
        topics.push({ name: entry.name, dir: canon(dir) });
    }
    topics.sort((a, b) => a.name.localeCompare(b.name));
    return topics;
}

async function hubSessions() {
    // A Hub session token gets HTTP 200 with an intentionally empty list.
    const endpoint = resolveHubEndpoint();
    if (endpoint?.tokenSource !== 'config-file' || !isLocalEndpoint(endpoint.url)) {
        fail('full local Hub view required; run via the user service');
    }
    const { ok, body } = await hubFetchJson(endpoint, {
        apiPath: HUB_PATHS.sessions + '?live=1', timeoutMs: 10000,
    }).catch(() => fail('Hub unreachable'));
    if (!ok || body?.live !== true || body.truncated !== false || !Array.isArray(body.sessions)
        || body.total !== body.sessions.length || body.sessions.some(s =>
            !s?.id || typeof s.cwd !== 'string' || !isAbsolute(s.cwd))) {
        fail('incomplete Hub live snapshot');
    }
    return body.sessions;
}

function localSessions() {
    try {
        return peerSessionPresence(listLivePresence(), { selfPid: process.pid })
            .filter(entry => typeof entry?.cwd === 'string' && isAbsolute(entry.cwd));
    } catch {
        fail('local session registry unavailable');
    }
}

async function poolReady() {
    if (poolStatusUrl === 'off') return { ready: true };
    try {
        const response = await fetch(poolStatusUrl, { signal: AbortSignal.timeout(3000) });
        if (!response.ok) return { ready: false, reason: `pool HTTP ${response.status}` };
        const status = await response.json();
        const group = status?.signal?.upstream?.groups?.default;
        const retryAfterMs = Math.max(1000, Math.min(10000, (Number(status?.retry?.after_s) || 3) * 1000));
        if (group) {
            // Topic agents use the default group (deepseek-flash). Ignore other
            // groups' flaky state; only defer when default has no usable key.
            if (group.healthy === false || group.status === 'unavailable' || !(group.available_keys > 0)) {
                return { ready: false, reason: `default group=${group.status}`, retryAfterMs };
            }
            return { ready: true };
        }
        if (status?.state !== 'healthy') return { ready: false, reason: `pool state=${status?.state}`, retryAfterMs };
        return { ready: true };
    } catch (error) {
        return { ready: false, reason: `pool status unavailable (${error?.name || 'error'})` };
    }
}

function kickoffFor(topic) {
    return [
        `你负责 y700-elden 的「${topic.name}」子主题项目（工作目录 ${topic.dir}）。`,
        `先读仓根 AGENTS.md、本主题 README.md 的“进度与下一步”以及相关报告和任务板，`,
        `挑一件当前可推进的具体事项，推进到可验证的结果。`,
        `本定时任务不额外限制该主题内的做法与现行授权：按仓根/主题文档、最新用户授权和无人值守边界自行判断。`,
        `需要真机、外设或独占测试时按需取锁（dev-lease / 仓内桥锁 / taskboard claim 或 run），`,
        `只在测试窗口持有，完成后立即释放并留下证据；对外发信或高风险操作仍按仓库规则处理。`,
        `完成后更新本主题 README“进度与下一步”或报告，把未完成项/阻塞写回任务板或文档后结束；`,
        `没有可推进项就简短说明原因后结束。`,
    ].join('');
}

function spawnTopic(topic, sessions) {
    const peer = spawnSync('pi-peer-agent', [
        '--cwd', topic.dir, '--source', 'auto', '--allow', '--json',
        '--goal', `y700-elden 主题 ${topic.name}：无人值守推进进度`,
        '--kickoff', kickoffFor(topic),
        ...(dryRun ? ['--dry-run'] : []),
    ], {
        cwd,
        encoding: 'utf8',
        timeout: 120000,
        env: { ...process.env, PI_SPAWN_MAX_PEERS_PER_CWD: '1' },
    });
    let result;
    try { result = JSON.parse(peer.stdout); } catch { return { kind: 'fail', reason: 'invalid pi-peer-agent response' }; }
    if (result?.reason === 'too_many_peer') return { kind: 'busy', reason: 'peer appeared before creation' };
    if (result?.reason === 'too_many_live') return { kind: 'full', reason: 'Hub max live sessions reached' };
    if (peer.status !== 0 || !result?.ok) {
        const reason = result?.reason || `pi-peer-agent exit ${peer.status}`;
        const infra = ['hub_unreachable', 'hub_too_old', 'no-transport', 'internal'].includes(reason);
        return { kind: infra ? 'infra' : 'fail', reason };
    }
    if (dryRun && result.dryRun && result.plan === 'spawn') return { kind: 'would' };
    if (dryRun || result.reused || result.kickoff !== 'posted' || !result.sessionId) {
        return { kind: 'fail', reason: 'kickoff unconfirmed' };
    }
    sessions.push({ source: 'spawn', cwd: topic.dir });
    return { kind: 'spawned', sessionId: result.sessionId };
}

async function tick() {
    const extra = process.argv.slice(2).filter(arg => arg !== '--dry-run');
    if (extra.length) fail('usage: pi-topic-keepalive.mjs [--dry-run]');
    const runtimeDir = process.env.XDG_RUNTIME_DIR;
    if (!runtimeDir) fail('XDG_RUNTIME_DIR required');

    // Linux flock survives the helper exiting while we keep the same open fd.
    const fd = openSync(join(runtimeDir, 'elden-topic-keepalive.lock'), 'a', 0o600);
    const lock = spawnSync('flock', ['-n', '-E', '75', '3'], { stdio: ['ignore', 'ignore', 'inherit', fd] });
    if (lock.status === 75) {
        console.log('topic-keepalive: no-op: another tick holds the lock');
        return true;
    }
    if (lock.status !== 0) fail('lock failed');

    const topics = discoverTopics();
    if (!topics.length) fail('no topic directories found');

    const local = localSessions();
    const hub = await hubSessions();
    const sessions = [
        ...local.map(s => ({ source: 'registry', cwd: s.cwd })),
        ...hub.map(s => ({ source: 'Hub', cwd: s.cwd })),
    ];

    // Rotate the starting topic per five-minute bucket so a full Hub queue
    // cannot starve topics that sort late alphabetically.
    const shift = Math.floor(Date.now() / 300000) % topics.length;
    const ordered = [...topics.slice(shift), ...topics.slice(0, shift)];

    let busy = 0, spawned = 0, deferred = 0, failed = 0;
    let stop = null;
    let lastSpawnAt = 0;
    let poolWaitBudget = 60000;
    for (let i = 0; i < ordered.length; i += 1) {
        const topic = ordered[i];
        if (stop) { deferred += 1; continue; }
        const live = sessions.filter(s => under(s.cwd, topic.dir));
        if (live.length) {
            busy += 1;
            console.log(`topic-keepalive: ${topic.name} busy live=${live.length}`);
            continue;
        }
        if (dryRun) {
            console.log(`topic-keepalive: ${topic.name} idle; would create`);
            spawned += 1;
            continue;
        }
        if (lastSpawnAt && spawnDelayMs > 0) {
            const wait = lastSpawnAt + spawnDelayMs - Date.now();
            if (wait > 0) await new Promise(resolve => setTimeout(resolve, wait));
        }
        let pool = await poolReady();
        while (!pool.ready && poolWaitBudget > 0) {
            const wait = Math.min(poolWaitBudget, pool.retryAfterMs ?? 3000);
            await new Promise(resolve => setTimeout(resolve, wait));
            poolWaitBudget -= wait;
            pool = await poolReady();
        }
        if (!pool.ready) {
            deferred += 1;
            stop = pool.reason;
            console.log(`topic-keepalive: ${topic.name} deferred: ${pool.reason}`);
            continue;
        }
        const outcome = spawnTopic(topic, sessions);
        lastSpawnAt = Date.now();
        if (outcome.kind === 'spawned') {
            spawned += 1;
            console.log(`topic-keepalive: ${topic.name} spawned session=${outcome.sessionId}`);
        } else if (outcome.kind === 'busy') {
            busy += 1;
            console.log(`topic-keepalive: ${topic.name} no-op: ${outcome.reason}`);
        } else if (outcome.kind === 'full' || outcome.kind === 'infra') {
            deferred += 1;
            stop = outcome.reason;
            console.log(`topic-keepalive: ${topic.name} deferred: ${outcome.reason}`);
        } else {
            failed += 1;
            console.log(`topic-keepalive: ${topic.name} error: ${outcome.reason}`);
        }
    }
    const mode = dryRun ? 'dry-run: ' : '';
    console.log(`topic-keepalive: ${mode}topics=${topics.length} spawned=${spawned} busy=${busy} deferred=${deferred} failed=${failed}${stop ? ` stop=${stop}` : ''}`);
    return failed === 0;
}

if (!(await tick())) process.exit(1);
