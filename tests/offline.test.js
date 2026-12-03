'use strict';
var assert = require('assert');
var fs = require('fs');
var path = require('path');
var cp = require('child_process');
var root = path.join(__dirname, '..');
var providers = JSON.parse(cp.execFileSync(process.execPath, [path.join(root, 'tools/bundle-rules.js')], {encoding: 'utf8'}));
var names = providers.map(function (p) {
	assert.ok(/^https:\/\//.test(p.url));
	assert.ok(/\.mrs$/.test(p.path));
	assert.ok(!/(?:^|\/)\.\.(?:\/|$)/.test(p.path));
	assert.ok(!/generate_204/.test(p.url), 'health checks are not rule files');
	return p.path;
});
['ru-bundle/rule.mrs', 'ru-bundle/rknasnblock.mrs', 're-filter/domain-rule.mrs',
	're-filter/ip-rule.mrs', 'geo/geosite/category-ru.mrs', 'geo/geoip/ru.mrs',
	'geo/geosite/openai.mrs', 'geo/geosite/anthropic.mrs',
	'geo/geosite/google-gemini.mrs', 'geo/geosite/xai.mrs', 'geo/geosite/perplexity.mrs',
	'geo/geosite/youtube.mrs', 'geo/geosite/telegram.mrs', 'geo/geoip/telegram.mrs',
	'geo/geosite/discord.mrs', 'geo/geosite/twitter.mrs', 'geo/geosite/instagram.mrs'
].forEach(function (name) { assert.ok(names.indexOf(name) >= 0, name); });
assert.strictEqual(new Set(names).size, names.length);
var installer = fs.readFileSync(path.join(root, 'install.sh'), 'utf8');
assert.ok(!/releases\/download\/v\$VERSION/.test(installer));
assert.ok(installer.indexOf('releases/download/offline-latest') >= 0);
assert.ok(installer.indexOf('ASSET="rosenmeow-$ARCH.tar.gz"') >= 0);
assert.ok(!/ASSET="rosenmeow-\$TARGET/.test(installer));
assert.ok(installer.indexOf('sha256sum -c SHA256SUMS') < installer.indexOf('STARTED=1'));
assert.ok(installer.indexOf('Offline prerequisite missing') < installer.indexOf('STARTED=1'));
assert.ok(installer.indexOf('ROSENMEOW_OFFLINE=1') >= 0);
assert.ok(installer.indexOf('ROSENMEOW_UI_ARCHIVE=') >= 0);
assert.ok(installer.indexOf('cp -R "$BUNDLE/rules/."') >= 0);
console.log('ok - offline bundle includes all public rule providers and guarded local install path');
