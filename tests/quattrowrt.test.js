'use strict';
var assert = require('assert');
var fs = require('fs');
var gen = require('./loadjs').gen();
var sample = [{ name: 'Test node', type: 'socks5', server: '127.0.0.1', port: 1080 }];
var count = 0;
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
console.log('ok - ' + count + ' QuattroWrt generator variants and installer safeguards');

var profile = gen.generate({
	routing: 'quattro', subscriptions: ['https://primary.example.invalid/sub'],
	quattroSubscriptions: ['https://secondary.example.invalid/sub'],
	/* These switches must not silently change the routing preset. */
	aiGroup: false, autoBest: false, udpSplit: true, ruleSets: [],
	proxies: [
		{ name: '🇳🇱 Netherlands', type: 'socks5', server: '127.0.0.1', port: 1080 },
		{ name: '🇷🇺 Russia', type: 'socks5', server: '127.0.0.1', port: 1080 },
		{ name: 'Белый список', type: 'socks5', server: '127.0.0.1', port: 1080 },
		{ name: 'LTE test', type: 'socks5', server: '127.0.0.1', port: 1080 }
	]
});
var expectedRules = ['IN-NAME,clashwrt-fetch,Proxy'];
['avito.ru', 'avito.st', 'avito.com', 'avito.tech'].forEach(function (d) { expectedRules.push('DOMAIN-SUFFIX,' + d + ',RU'); });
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
assert.ok(/use: \[primary1\]/.test(group(profile, 'AI')));
assert.ok(/exclude-filter:/.test(group(profile, 'AI')));
assert.ok(!/🇷🇺 Russia/.test(group(profile, 'AI')));
assert.ok(/use: \[quattro1\]/.test(group(profile, 'Quattro')));
assert.ok(!/name: '(?:Белый список|LTE test)'/.test(profile));
assert.ok(!/ProxyUDP/.test(profile));
assert.deepStrictEqual(gen.groupNames(profile.split('\n')), ['Auto', 'RU', 'Proxy', 'AI', 'Quattro', 'GLOBAL']);
var answers = gen.parseConfig(profile);
assert.strictEqual(answers.routing, 'quattro');
assert.deepStrictEqual(answers.subs, ['https://primary.example.invalid/sub']);
assert.deepStrictEqual(answers.quattroSubs, ['https://secondary.example.invalid/sub']);
assert.deepStrictEqual(answers.extraDomains, []);
var extra = gen.parseConfig(gen.generate({ routing: 'quattro', extraDomains: ['example.org'], extraGroup: 'DIRECT' }));
assert.deepStrictEqual(extra.extraDomains, ['example.org']);
assert.strictEqual(extra.extraGroup, 'DIRECT');
var fallback = gen.generate({ routing: 'quattro', subscriptions: ['https://primary.example.invalid/sub'] });
assert.ok(/use: \[primary1\]/.test(group(fallback, 'Quattro')));
assert.ok(/- REJECT/.test(group(gen.generate({ routing: 'quattro', proxies: sample }), 'RU')));
console.log('ok - Quattro routing policy, provider isolation, exclusions and round-trip');
