'use strict';
var assert = require('assert');
var fs = require('fs');
var gen = require('./loadjs').gen();
var sample = [{ name: 'Test node', type: 'socks5', server: '127.0.0.1', port: 1080 }];
var count = 0;
var path = require('path');
var uiRoot = path.join(__dirname, '../luci-app-clashwrt');
var menu = JSON.parse(fs.readFileSync(path.join(uiRoot, 'root/usr/share/luci/menu.d/luci-app-clashwrt.json'), 'utf8'));
assert.strictEqual(menu['admin/services/clashwrt'].title, 'RosenMeow');
['view/clashwrt/overview.js', 'view/clashwrt/setup-wizard.js', 'clashwrt/maint.js',
	'clashwrt/power.js', 'view/clashwrt/settings.js'].forEach(function (name) {
	var source = fs.readFileSync(path.join(uiRoot, 'htdocs/luci-static/resources', name), 'utf8');
	assert.ok(source.indexOf('RosenMeow') >= 0, name);
	assert.ok(!/_\('[^'\n]*(?:ClashWrt|RosenWRT)/.test(source), name);
});
[true, false].forEach(function (auto) {
	[true, false].forEach(function (ai) {
		[true, false].forEach(function (split) {
			var yaml = gen.generate({
				proxies: sample, subscriptions: ['https://example.invalid/sub'],
				autoBest: auto, aiGroup: ai, udpSplit: split,
				routing: 'direct_except_list'
			});
			assert.strictEqual((yaml.match(/^listeners:$/gm) || []).length, 1);
			assert.ok(!/^tproxy-port:/m.test(yaml));
			assert.ok(/name: clashwrt-transparent[\s\S]*?firewall: false/.test(yaml));
			var global = yaml.split('  - name: GLOBAL\n')[1].split('\n\n')[0];
			assert.ok(global.indexOf('      - ' + (auto ? 'Auto' : 'Proxy') + '\n') >= 0);
			assert.strictEqual(/      - AI(?:\n|$)/.test(global), ai);
			assert.strictEqual(/      - ProxyUDP(?:\n|$)/.test(global), split);
			assert.ok(yaml.indexOf("exclude-filter: '(?i:LTE|") >= 0);
			count++;
		});
	});
});
var install = fs.readFileSync(require('path').join(__dirname, '../install.sh'), 'utf8');
assert.ok(install.indexOf('Fresh installs only') >= 0);
assert.ok(install.indexOf('sysupgrade -b') < install.indexOf('STARTED=1'));
assert.ok(install.indexOf('sha256sum -c -') < install.indexOf('STARTED=1'));
assert.ok(!/https?:\/\/[^\s'"]*(?:token=|password=)/.test(install));
console.log('ok - ' + count + ' RosenMeow generator variants and installer safeguards');

var profile = gen.generate({
	routing: 'quattro', subscriptions: ['https://primary.example.invalid/sub'],
	quattroSubscriptions: ['https://secondary.example.invalid/sub'],
	/* These switches must not silently change the routing preset. */
	aiGroup: false, autoBest: false, udpSplit: true, ruleSets: [],
	proxies: [
		{ name: '🇳🇱 Netherlands', type: 'socks5', server: '127.0.0.1', port: 1080 },
		{ name: '🇷🇺 Russia', type: 'socks5', server: '127.0.0.1', port: 1080 },
		{ name: 'Белый список', type: 'socks5', server: '127.0.0.1', port: 1080 },
		{ name: '❗ Белые списки ниже', type: 'socks5', server: '127.0.0.1', port: 1080 },
		{ name: 'LTE test', type: 'socks5', server: '127.0.0.1', port: 1080 }
	]
});
var expectedRules = ['IN-NAME,clashwrt-fetch,Proxy'];
['avito.ru', 'avito.st', 'avito.com', 'avito.tech'].forEach(function (d) { expectedRules.push('DOMAIN-SUFFIX,' + d + ',DIRECT'); });
['2gis.ru', '2gis.com', 'yandex.ru', 'yandex.net', 'yandex.cloud', 'ya.ru',
	'vk.com', 'vk.ru', 'mail.ru', 'ok.ru', 'ozon.ru', 'wildberries.ru',
	'sber.ru', 'sberbank.ru', 'gosuslugi.ru', 'nalog.ru', 'mos.ru', 'kinopoisk.ru',
	'rutube.ru', 'dzen.ru'].forEach(function (d) { expectedRules.push('DOMAIN-SUFFIX,' + d + ',DIRECT'); });
['geosite_openai', 'geosite_anthropic', 'geosite_gemini', 'geosite_xai', 'geosite_perplexity'].forEach(function (s) { expectedRules.push('RULE-SET,' + s + ',AI'); });
expectedRules = expectedRules.concat(['RULE-SET,refilter_domains,Proxy', 'RULE-SET,ru_bundle,Proxy',
	'DOMAIN-SUFFIX,ru,DIRECT', 'DOMAIN-SUFFIX,su,DIRECT', 'DOMAIN-SUFFIX,xn--p1ai,DIRECT', 'RULE-SET,ru_domains,DIRECT']);
['0.0.0.0/8', '10.0.0.0/8', '100.64.0.0/10', '127.0.0.0/8', '169.254.0.0/16',
	'172.16.0.0/12', '192.168.0.0/16', '224.0.0.0/4', '255.255.255.255/32'].forEach(function (c) { expectedRules.push('IP-CIDR,' + c + ',DIRECT,no-resolve'); });
expectedRules = expectedRules.concat(['RULE-SET,rknasnblock,Proxy', 'RULE-SET,refilter_ipsum,Proxy', 'RULE-SET,ru_ips,DIRECT', 'MATCH,Proxy']);
var actualRules = profile.split('rules:\n')[1].split('\n').filter(function (l) { return /^  - /.test(l); }).map(function (l) { return l.slice(4); });
assert.deepStrictEqual(actualRules, expectedRules, 'exact routing rules and precedence');
function group(yaml, name) { return yaml.split('  - name: ' + name + '\n')[1].split(/  - name: |rule-providers:/)[0]; }
assert.ok(/use: \[primary1, quattro1\]/.test(group(profile, 'Auto')));
assert.ok(/filter: '🇷🇺'/.test(group(profile, 'RU')));
assert.ok(/use: \[primary1, quattro1\]/.test(group(profile, 'AI')));
assert.ok(/exclude-filter:/.test(group(profile, 'AI')));
assert.ok(!/🇷🇺 Russia/.test(group(profile, 'AI')));
assert.ok(/use: \[primary1\]/.test(group(profile, 'Sub 1')));
assert.ok(/use: \[quattro1\]/.test(group(profile, 'Sub 2')));
assert.ok(!/quattro1/.test(group(profile, 'Sub 1')));
assert.ok(!/primary1/.test(group(profile, 'Sub 2')));
assert.ok(!/Белые списки/.test(profile));
assert.ok(!/name: '(?:Белый список|LTE test)'/.test(profile));
assert.ok(!/ProxyUDP/.test(profile));
assert.deepStrictEqual(gen.groupNames(profile.split('\n')), ['Auto', 'RU', 'Proxy', 'AI', 'Sub 1', 'Sub 2', 'GLOBAL']);
var answers = gen.parseConfig(profile);
assert.strictEqual(answers.routing, 'quattro');
['QuattroWrt', 'RosenWRT'].forEach(function (legacy) {
	assert.strictEqual(gen.parseConfig(profile.replace(/# RosenMeow /g, '# ' + legacy + ' ')).routing, 'quattro');
});
assert.ok(profile.indexOf('# RosenMeow routing:') >= 0);
assert.deepStrictEqual(answers.subs, ['https://primary.example.invalid/sub']);
assert.deepStrictEqual(answers.quattroSubs, ['https://secondary.example.invalid/sub']);
assert.deepStrictEqual(answers.extraDomains, []);
var extra = gen.parseConfig(gen.generate({ routing: 'quattro', extraDomains: ['example.org'], extraGroup: 'DIRECT' }));
assert.deepStrictEqual(extra.extraDomains, ['example.org']);
assert.strictEqual(extra.extraGroup, 'DIRECT');
var fallback = gen.generate({ routing: 'quattro', subscriptions: ['https://primary.example.invalid/sub'] });
assert.ok(/use: \[primary1\]/.test(group(fallback, 'Sub 1')));
assert.ok(!/name: Sub 2/.test(fallback));
var multi = gen.generate({ routing: 'quattro',
	subscriptions: ['https://one.invalid/sub', 'https://two.invalid/sub'],
	quattroSubscriptions: ['https://three.invalid/sub', 'https://four.invalid/sub'] });
['primary1', 'primary2', 'quattro1', 'quattro2'].forEach(function (provider, i) {
	assert.ok(group(multi, 'Sub ' + (i + 1)).indexOf('use: [' + provider + ']') >= 0);
});
assert.ok(/use: \[primary1, primary2, quattro1, quattro2\]/.test(group(multi, 'AI')));
assert.deepStrictEqual(gen.parseConfig(multi).subs, ['https://one.invalid/sub', 'https://two.invalid/sub']);
assert.deepStrictEqual(gen.parseConfig(multi).quattroSubs, ['https://three.invalid/sub', 'https://four.invalid/sub']);
assert.ok(/- REJECT/.test(group(gen.generate({ routing: 'quattro', proxies: sample }), 'RU')));
console.log('ok - Quattro routing policy, provider isolation, exclusions and round-trip');
