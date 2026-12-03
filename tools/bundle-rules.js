'use strict';
// Enumerate every public rule provider available in the wizard, including
// providers used only by the other routing strategies.
var gen = require('../tests/loadjs').gen();
var yaml = gen.generate({
	routing: 'proxy_except_ru', ruleSets: Object.keys(gen.RULESETS),
	aiGroup: true, yandexDns: true, proxies: []
});
var providers = [], url = '';
yaml.split('rule-providers:\n')[1].split('\nrules:')[0].split('\n').forEach(function (line) {
	var u = line.match(/^    url: ['"]?(https:\/\/[^'"\s]+)['"]?$/);
	if (u) url = u[1];
	var p = line.match(/^    path: \.\/(\S+\.mrs)$/);
	if (p && url) {
		providers.push({ url: url, path: p[1] });
		url = '';
	}
});
if (!providers.length) throw new Error('No rule providers found');
process.stdout.write(JSON.stringify(providers));
