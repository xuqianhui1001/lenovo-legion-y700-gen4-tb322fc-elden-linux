// Exercise the CLI, including flock and rotation, with isolated stand-ins.
// No Hub or model traffic.
import { strict as assert } from 'node:assert';
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync, mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

const home = mkdtempSync(join(tmpdir(), 'elden-topic-tick-'));
after(() => rmSync(home, { recursive: true, force: true }));
const modules = join(home, '.pi/agent/npm/node_modules');
mkdirSync(join(modules, 'pi-session-registry'), { recursive: true });
writeFileSync(join(modules, 'pi-session-registry/lib.js'), `
    exports.listLivePresence = () => process.env.CASE === 'busy'
        ? [{pid: 1234, cwd: process.cwd() + '/Android'}] : [];
    exports.peerSessionPresence = rows => rows;
    exports.peersInCwd = () => [];
`);
writeFileSync(join(modules, 'pi-hub-client.js'), `
    const fs = require('fs');
    exports.resolveHubEndpoint = () => ({tokenSource:'config-file'});
    exports.isLocalEndpoint = () => true;
    exports.HUB_PATHS = {sessions:'/sessions'};
    exports.hubFetchJson = async () => {
        const sessions = [{id:'other',cwd:'/other'}];
        if (process.env.CASE === 'hubbusy')
            sessions.push({id:'peer',cwd:process.cwd() + '/kernel'});
        return {ok:true,body:{sessions,total:sessions.length,live:true,truncated:process.env.CASE === 'partial'}};
    };
`);
writeFileSync(join(home, 'pi-peer-agent'), `#!/bin/sh
[ "$PI_SPAWN_MAX_PEERS_PER_CWD" = 1 ] || exit 8
[ "$1" = --cwd ] || exit 9
case "$2" in "$PWD"/*) ;; *) exit 9 ;; esac
topic=$(basename "$2")
shift 2
while [ "$#" -gt 0 ] && [ "$1" != --kickoff ]; do shift; done
[ "\${#2}" -ge 40 ] || exit 10
if [ "$3" = --dry-run ]; then
    echo '{"ok":true,"dryRun":true,"plan":"spawn"}'
else
    if [ "$CASE" = full ] && [ ! -e "$HOME/posted" ]; then
        echo '{"ok":false,"reason":"too_many_live"}'
        exit 3
    fi
    echo "$topic" >> "$HOME/posted"
    printf '{"ok":true,"sessionId":"s-%s","kickoff":"posted"}\\n' "$topic"
fi
`, { mode: 0o700 });

const script = join(import.meta.dirname, 'pi-topic-keepalive.mjs');
const root = join(import.meta.dirname, '../..');
const topics = readdirSync(root, { withFileTypes: true })
    .filter(e => e.isDirectory() && !e.name.startsWith('.'))
    .map(e => e.name)
    .filter(name => {
        try { return readFileSync(join(root, name, 'README.md'), 'utf8').includes('进度与下一步'); }
        catch { return false; }
    });
assert.ok(topics.includes('Android') && topics.includes('kernel'));

for (const [name, pattern, status = 0] of [
    ['busy', new RegExp(`Android busy live=1[\\s\\S]*spawned=${topics.length - 1} busy=1`)],
    ['hubbusy', new RegExp(`kernel busy live=1[\\s\\S]*spawned=${topics.length - 1} busy=1`)],
    ['partial', /incomplete Hub/, 1],
    ['locked', /another tick/],
    ['dry', new RegExp(`spawned=${topics.length} busy=0 deferred=0 failed=0`)],
    ['create', new RegExp(`spawned=${topics.length} busy=0 deferred=0 failed=0`)],
    ['full', /deferred: Hub max live sessions reached[\s\S]*spawned=0 .*deferred=\d+/],
]) {
    test(name, () => {
        rmSync(join(home, 'posted'), { force: true });
        const args = [process.execPath, script];
        if (name === 'busy' || name === 'hubbusy' || name === 'dry') args.push('--dry-run');
        if (name === 'locked') args.unshift('flock', join(home, 'elden-topic-keepalive.lock'));
        const result = spawnSync(args.shift(), args, {
            cwd: root, encoding: 'utf8', timeout: 10000,
            env: {
                CASE: name, HOME: home, XDG_RUNTIME_DIR: home, PATH: home + ':/usr/bin:/bin',
                PI_TOPIC_KEEPALIVE_SPAWN_DELAY_MS: '0', PI_TOPIC_KEEPALIVE_POOL_STATUS_URL: 'off',
            },
        });
        assert.equal(result.status, status, result.stderr + result.stdout);
        assert.match(result.stdout + result.stderr, pattern);
        if (name === 'create') {
            const posted = readFileSync(join(home, 'posted'), 'utf8').trim().split('\n').sort();
            assert.deepEqual(posted, [...topics].sort());
        } else {
            assert.equal(existsSync(join(home, 'posted')), false);
        }
    });
}
