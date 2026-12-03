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
