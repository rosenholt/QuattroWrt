/* SPDX-License-Identifier: GPL-3.0-or-later */
'use strict';
var assert = require('assert');
var gen = require('./loadjs').gen();
function metadata(title) {
	return '# clashwrt-profile-title: ' + Buffer.from(title).toString('base64');
}
assert.strictEqual(gen.subscriptionTitle('https://example.test/private-token#Quattro'), 'Quattro');
assert.strictEqual(gen.subscriptionTitle('https://example.test/token?name=secret'), '');
assert.strictEqual(gen.subscriptionTitle('', metadata('GruVPN')), 'GruVPN');
assert.strictEqual(gen.subscriptionTitle('', metadata('base64:' + Buffer.from('Моя подписка').toString('base64'))), 'Моя подписка');
assert.strictEqual(gen.subscriptionTitle('https://example.test/#bad%0Aname'), '');
assert.strictEqual(gen.subscriptionTitle('https://example.test/#https%3A%2F%2Fsecret.test'), '');
assert.strictEqual(gen.subscriptionTitle('https://example.test/#abcdefghijklmnopqrstuvwxyz'), '');
var text = gen.generate({
	routing: 'quattro',
	subscriptions: ['https://example.test/a#Quattro', 'https://example.test/b#Quattro'],
	quattroSubscriptions: ['https://example.test/c#AI', 'https://example.test/d'],
	secret: 'synthetic-test-secret'
});
var names = gen.groupNames(text.split('\n'));
['Quattro', 'Quattro (2)', 'AI (2)', 'Sub 4'].forEach(function (name) {
	assert(names.indexOf(name) >= 0, name);
});
assert.strictEqual(new Set(names).size, names.length);
console.log('ok - subscription fragments, profile-title, Unicode, fallback, privacy and collisions');
