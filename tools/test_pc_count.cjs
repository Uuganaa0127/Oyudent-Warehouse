const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {stockHeader, importFile, readCSV, exportCSV, dateInfo, countValue, difference, changed, filter} =
  require('../web/pc_count.js');

// Use the real warehouse header and its quoting rules so export changes fail here.
const dart = fs.readFileSync(path.join(__dirname, '../lib/ui/warehouse_dashboard.dart'), 'utf8');
const fields = dart.split('String _warehouseCsv(')[1].split('add([')[1].split(']);')[0];
const header = [...fields.matchAll(/'([^']+)'/g)].map(m => m[1]);
function csv(rows) {
  const cell = s => '"' + (/^\s*[=+@-]/.test(s) ? "'" : '') + s.replaceAll('"','""') + '"';
  return '\ufeff' + rows.map(row => row.map(cell).join(',')).join('\r\n') + '\r\n';
}
const line = (patch = {}) => Object.assign(['API', 'Centech', 'Толь, "шүдний"\nШинэ', 'A2', '0001',
  '00901', 'Агуулах', 'B2', '000012', 'INV-57', '2028-02', '5'], patch);
const stock = (...lines) => importFile(csv([header, ...lines]));
const stamp = '2027-12-21T07:30:00.000Z';

test('Accept dashboard BOM, comma, escaped quotes, newline and exact codes', () => {
  assert.deepEqual(header, stockHeader);
  const {branch, rows, draft} = stock(line());
  assert.equal(branch, 'Centech');
  assert.equal(draft, false);
  assert.deepEqual(rows[0].stock, line());
  assert.equal(rows[0].count, null);
  assert.equal(filter(rows, 'ТоЛь b2 inv-57 00901 000012', 'all').length, 1);
  assert.equal(filter(rows, 'A3', 'all').length, 0);
});

test('Reject mixed or blank branches before exposing any rows, including in drafts', () => {
  assert.throws(() => stock(line(), line({1: 'Oyudent'})), /салбар/);
  assert.throws(() => stock(line({1: '   '})), /Салбар/);
  const draft = exportCSV(stock(line(), line()).rows, true);
  assert.throws(() => importFile(draft.replace('Centech', 'Oyudent')), /салбар/);
  assert.equal(stock(line({1: 'Oyudent'})).branch, 'Oyudent');
});

test('Reject malformed and incomplete files, unexpected headers, source and invalid quantities', () => {
  for (const raw of ['', csv([header]), csv([header, line().slice(1)]), csv([header, line(), header]),
    csv([[...header].reverse(), line()]), 'не csv', 'a,"x', '"a""', '"word"x', 'a"b', 'a\0b']) {
    assert.throws(() => importFile(raw));
  }
  for (const row of [line({0: 'local'}), line({2: ''}), line({10: '2027-02-29'}), line({11: '1,2'}),
    line({11: 'NaN'}), line({11: ''}), line({11: '1e3'}), line({11: '=1+2'})]) {
    assert.throws(() => stock(row), /2-р мөр/);
  }
});

test('Match dashboard low, zero and 30-day expiry rules, using the last day for a printed month', () => {
  const {rows} = stock(line(), line({10: '2028-01-29', 11: '6'}), line({10: '2028-01-30', 11: '1'}),
    line({10: '2028-03-01', 11: '0.5'}), line({10: '', 11: '0'}), line({10: ''}),
    line({10: '2028-01-29', 11: '-1'}));
  const day = dateInfo('2028-01-30').day;
  const indices = key => filter(rows, '', key, day).map(row => row.index);
  assert.deepEqual(indices('expired'), [1]);
  assert.deepEqual(indices('soon'), [0, 2]);
  assert.deepEqual(indices('missing'), [5]);
  assert.deepEqual(indices('empty'), [4, 6]);
  assert.deepEqual(indices('low'), [0, 2, 3, 5]);
  assert.equal(dateInfo('2028-2').day, dateInfo('2028-02-29').day);
  assert.equal(dateInfo('2028-2').text, '2028-02');
  for (const invalid of ['2027-02-29', '2027-0', '2027-13-01', '2027-07-00', '27-02']) {
    assert.throws(() => dateInfo(invalid));
  }
});

test('Count 0 separately from uncounted, enforce whole nonnegative counts and flag expiry changes', () => {
  const {rows} = stock(line(), line(), line(), line());
  rows[0].count = countValue('0', '2028-02', stamp);
  rows[1].count = countValue('5', '2028-03', stamp);
  rows[2].count = countValue('5', '2028-02', stamp);
  assert.deepEqual(rows.map(difference), ['-5', '0', '0', '']);
  assert.deepEqual(rows.map(changed), [true, true, false, false]);
  assert.deepEqual(filter(rows, '', 'changed'), rows.slice(0, 2));
  assert.deepEqual(filter(rows, '', 'counted'), rows.slice(0, 3));
  assert.deepEqual(filter(rows, '', 'pending'), rows.slice(3));
  for (const input of ['-1', '1e2', '', '2.5', '1.0', '  ', '99999999999999999999']) {
    assert.throws(() => countValue(input, ''));
  }
});

test('System fractional and negative balances use exact decimal differences', () => {
  const {rows} = stock(...['0.2', '-1.30', '1.0030', '1.000', '1.0000000000000001'].map(n => line({11: n})));
  rows.forEach(row => { row.count = countValue('1', ''); });
  assert.deepEqual(rows.map(difference), ['0.8', '2.3', '-0.003', '0', '-0.0000000000000001']);
});

test('Draft restores all lines and counts independently for duplicate SKUs, formula-like values stay inert', () => {
  const {rows} = stock(line({2: ' =SUM(A2)', 8:'@batch'}), line(), line());
  rows[0].count = countValue('0', '', stamp);
  rows[1].count = countValue('9', '2029-04-02', stamp);
  const saved = exportCSV(rows, true);
  assert.match(saved, /^\ufeff/);
  assert.match(saved, /"' =SUM/);
  assert.match(saved, /"'@batch"/);
  const resumed = importFile(saved);
  assert.equal(resumed.draft, true);
  assert.deepEqual(resumed.rows, rows);
  assert.throws(() => importFile(saved.replace(stamp, 'no-date')));
  assert.throws(() => importFile(saved.replace(stamp, '')));
});

test('Report only includes counted rows and preserves lot, shelf, invoice, dates, BOM and negative values', () => {
  const {rows} = stock(line(), line());
  rows[1].count = countValue('3', '2029-05', stamp);
  const report = exportCSV(rows, false);
  assert.equal(Buffer.from(report).subarray(0, 3).toString('hex'), 'efbbbf');
  assert.match(report, /"'-2"\r\n$/);
  const [head, values, other] = readCSV(report);
  assert.equal(other, undefined);
  assert.equal(head.length, values.length);
  const entry = Object.fromEntries(head.map((key, i) => [key, values[i]]));
  assert.equal(entry['Салбар'], 'Centech');
  assert.equal(entry['Лот'], '000012');
  assert.equal(entry['Тавиур'], 'B2');
  assert.equal(entry['Нэхэмжлэхийн дугаар'], 'INV-57');
  assert.equal(entry['Системийн дуусах огноо'], '2028-02');
  assert.equal(entry['Тоолсон дуусах огноо'], '2029-05');
  assert.equal(entry['Зөрүү'], '-2');
  assert.throws(() => importFile(report));
});
