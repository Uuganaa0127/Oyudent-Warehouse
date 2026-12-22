import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createOyudentApi} from '../oyudent-api.mjs';

const base = 'https://api.oyudent.com/admin/api/v1';
const token = 'local-test-token';
const success = data => ({status: 'success', data});
const json = (data, status = 200) => new Response(JSON.stringify(data), {status});
function fixture(routes) {
  const requests = [];
  const api = createOyudentApi({fetchImpl: async (url, options) => {
    requests.push({url, ...options});
    const route = url.slice(base.length);
    const value = routes[route];
    if (value instanceof Error) throw value;
    if (value instanceof Response) return value;
    return value === undefined ? json({}, 404) : json(value);
  }});
  return {api, requests};
}

test('Login validates the admin session, protects credentials and accepts Warehouse token formats', async () => {
  for (const auth of [token, {accessToken: token}, {access_token: token}, {token}]) {
    const {api, requests} = fixture({
      '/admin-user/login': success(auth),
      '/admin-user/info': success({id: 9, name: 'test user'})
    });
    assert.equal(await api.login('  user ', ' test password '), token);
    assert.equal(requests.length, 2);
    assert.equal(requests[0].url, base + '/admin-user/login');
    assert.equal(requests[0].method, 'POST');
    assert.equal(requests[0].headers.Authorization, undefined);
    assert.deepEqual(JSON.parse(requests[0].body), {username: 'user', password: ' test password '});
    assert.equal(requests[1].method, 'GET');
    assert.equal(requests[1].url, base + '/admin-user/info');
    assert.equal(requests[1].headers.Authorization, 'Bearer ' + token);
    for (const request of requests) {
      assert.equal(request.redirect, 'error');
      assert.equal(request.credentials, 'omit');
      assert.equal(request.cache, 'no-store');
      assert.ok(request.signal instanceof AbortSignal);
    }
  }
  const {api, requests} = fixture({
    '/admin-user/login': success({accessToken: token}),
    '/admin-user/info': json({error: token}, 401)
  });
  await assert.rejects(api.login('user', 'password'), e => e.status === 401 && !e.message.includes(token));
  await assert.rejects(api.login('   ', 'password'));
  await assert.rejects(api.product('header\nvalue', 'A'));
  for (const bad of ['.', '..', '%2e%2e', '../admin-user/info', 'x?name=y', '', 'https://other.example']) {
    await assert.rejects(api.product(token, bad));
  }
  assert.equal(requests.length, 2);
});

test('Registration uses reference codes and IDs from the product catalog', async () => {
  const {api, requests} = fixture({
    '/ref-data/PRODUCT_CATEGORY': success([{code: '00', id: 2, mn_name: 'Сойз', name: 'Brush'}, {code: '00'}, {}]),
    '/partner/list?no_paginate=1': {items: [{code: 'M1', title: 'Maker', privateField: 'no'}]},
    '/ref-data/PRODUCT_UNIT': {data: {rows: [{id: 9, mnName: 'Хайрцаг'}]}},
    '/ref-data/PRODUCT_COLOR': success({items: [{code: '01', name: 'A1'}]}),
    '/ref-data/PRODUCT_SIZE': [{code: 10, english_name: 'Large'}],
    '/product/variant/barcode/generate': success({barcode: 'A-B-C-00003'})
  });
  assert.deepEqual(await api.refs(token), {
    categories: [{code: '00', name: 'Сойз'}], suppliers: [{code: 'M1', name: 'Maker'}],
    units: [{code: '9', name: 'Хайрцаг'}], colors: [{code: '01', name: 'A1'}], sizes: [{code: '10', name: 'Large'}]
  });
  assert.equal(await api.barcode(token, '00', 'M1'), 'A-B-C-00003');
  assert.equal(requests.at(-1).method, 'POST');
  assert.deepEqual(JSON.parse(requests.at(-1).body), {categoryCode: '00', supplierCode: 'M1'});
  assert.ok(requests.every(r => r.headers.Authorization === 'Bearer ' + token));
});

test('Product search binds standalone variants to their owner and strips operational and private fields', async () => {
  const variant = {product_variant_id: 31, product_id: 8, barcode: '00031', color_code: 'C', color_name: 'A1',
    sizeCode: 'S', unit_code: 'Box', weight: '1 g', sku: 'REF31', warehouseStock: [{quantity: 5}]};
  const data = {id: 8, code: '007', mn_name: 'Сойз', name: 'Brush', category_code: 'C1', supplierCode: 'M1',
    supplier_name: 'Maker', password: 'secret', variants: []};
  const {api} = fixture({
    '/product/list?no_paginate=1': success({rows: [data, data]}),
    '/product/variant/list?no_paginate=1': success([variant, variant, {...variant, id: 999, product_id: 9}, {id: 1}]),
    '/product/8': success(data),
    '/product/variant/list?no_paginate=1&product_id=8': {variants: [variant, {id: 'bad', productId: 9}]},
    '/product/99': success(data)
  });
  const expected = {id: '8', name: 'Brush', mnName: 'Сойз', code: '007', barCode: '',
    categoryCode: 'C1', supplierCode: 'M1', supplier: 'Maker',
    variants: [{id: '31', barCode: '00031', colorCode: 'C', unitCode: 'Box', sizeCode: 'S', weight: '1 g',
      label: 'S · A1 · Box · 1 g · REF31 · 00031'}]};
  assert.deepEqual(await api.products(token), [expected]);
  assert.deepEqual(await api.product(token, '8'), expected);
  await assert.rejects(api.product(token, '99'), /таарахгүй/);
});

test('Incomplete list rows inherit codes from the same variant only, never a different product', async () => {
  const data = {id: 'p', name: 'Tray', variants: [
    {id: 'a', barCode: '001', sizeCode: 'L'}, {id: 'b', barCode: '002', productId: 'other'}
  ]};
  const variants = [{id: 'a', productId: 'p', size_name: 'Large'}, {id: 'b', productId: 'p', size_name: 'Small'}];
  const {api} = fixture({
    '/product/list?no_paginate=1': success([data]),
    '/product/variant/list?no_paginate=1': success(variants),
    '/product/p': success(data),
    '/product/variant/list?no_paginate=1&product_id=p': success(variants)
  });
  for (const p of [...await api.products(token), await api.product(token, 'p')]) {
    assert.equal(p.variants[0].barCode, '001');
    assert.equal(p.variants[0].sizeCode, 'L');
    assert.equal(p.variants[0].label, 'Large · 001');
    assert.equal(p.variants[1].barCode, '');
  }
});

test('The lightweight catalog and embedded product variants work when full lists are unavailable', async () => {
  const data = {product_id: 'p', product_name: 'Glass', variants: [{id: 2, barCode: '002'}]};
  const {api} = fixture({
    '/product/list?no_paginate=1': json({}, 403),
    '/product/ref': success([data]),
    '/product/p': success(data)
  });
  const list = await api.products(token);
  assert.equal(list[0].variants[0].barCode, '002');
  assert.deepEqual(await api.product(token, 'p'), list[0]);
});

test('Creating a product or variant cannot carry over IDs, inventory, or unrecognized metadata', async () => {
  const {api, requests} = fixture({
    '/product/': success({id: 'P'}),
    '/product/variant/': success(22),
    '/product/image': success(null),
    '/product/variant/image': success(null)
  });
  const product = {name: 'Glass', code: '001', mnName: 'Шил', description: 'Тайлбар', supplierCode: 'M', categoryCode: 'C'};
  const variant = {productId: 'P', barCode: '00123', weight: '4 ml', colorCode: 'A', sizeCode: 'S', unitCode: 'u'};
  assert.equal(await api.createProduct(token, {...product, id: 'old', stockQuantity: 12, localOnly: true}), 'P');
  assert.equal(await api.createVariant(token, {...variant, id: 'old', warehouseStock: [{quantity: 3}]}), '22');
  assert.deepEqual(JSON.parse(requests[0].body), {...product, id: '', countryCode: '', isShowLanding: false, isPopular: false,
    onSale: false, orderMinimum: 0, quantityMinimum: 0, stockQuantity: 0, endDate: null});
  assert.deepEqual(JSON.parse(requests[1].body), {...variant, id: '', warehouseStock: []});
  const bytes = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=', 'base64');
  await api.upload(token, 'P', null, 'sample.png', bytes);
  await api.upload(token, 'P', '22', 'sample.png', bytes);
  await assert.rejects(api.upload(token, 'P', '22', 'invalid.jpg', bytes));
  assert.equal(requests.length, 4);
  for (const [i, path] of ['/product/image', '/product/variant/image'].entries()) {
    const r = requests[i + 2];
    assert.equal(r.url, base + path);
    assert.equal(r.method, 'POST');
    assert.equal(r.headers['Content-Type'], undefined);
    assert.equal(r.body.get('productId'), 'P');
    assert.equal(r.body.get('productVariantId'), i ? '22' : null);
    assert.equal(r.body.get('image').type, 'image/png');
    assert.deepEqual(Buffer.from(await r.body.get('image').arrayBuffer()), bytes);
  }
});

test('Uncertain writes are marked once and upstream secrets are never reflected in failures', async () => {
  for (const [response, uncertain] of [
    [new Error(token), true], [json({error: token}, 500), true], [json({}, 408), true],
    [new Response('invalid JSON'), true], [{data: {}}, true], [json(success('R'), 202), true],
    [json({message: token}, 409), false], [{status: 'error', message: token}, false]
  ]) {
    const {api, requests} = fixture({'/product/': response});
    await assert.rejects(api.createProduct(token, {}), err => err.uncertain === uncertain && !err.message.includes(token));
    assert.equal(requests.length, 1);
  }
  const {api} = fixture({'/product/': success({}), '/product/variant/': success(null)});
  await assert.rejects(api.createProduct(token, {}), err => err.uncertain);
  await assert.rejects(api.createVariant(token, {productId: 'P'}), err => err.uncertain);
});
