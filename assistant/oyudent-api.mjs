// Server-only client for the same fixed endpoints as Oyudent Warehouse.
// Never forward API responses, credentials or fetch exceptions to the editor.
import {extension} from './photos.mjs';

const base = 'https://api.oyudent.com/admin/api/v1';
const uncertainMessage = 'Хадгалалт баталгаажаагүй. Дахин илгээхээс өмнө Oyudent Warehouse дээр шалгана уу.';
const fault = (message, status = 0, uncertain = false) =>
  Object.assign(new Error(message), {status, uncertain});
const object = value => value && typeof value === 'object' && !Array.isArray(value);
const text = value => typeof value === 'string' || Number.isSafeInteger(value) ? String(value).trim() : '';
function field(row, ...keys) {
  for (const key of keys) {
    const value = text(row?.[key]);
    if (value) return value;
  }
  return '';
}
function rowArray(value) {
  for (let i = 0; i < 8 && object(value); i++) {
    value = value.variants ?? value.items ?? value.rows ?? value.data ?? value.list;
  }
  return Array.isArray(value) ? value : null;
}
const rows = value => (rowArray(value) ?? []).filter(object);
function unique(items, key) {
  const seen = new Set();
  return items.filter(item => {
    if (!item[key] || seen.has(item[key])) return false;
    seen.add(item[key]);
    return true;
  });
}
const nameOf = row => field(row, 'mn_name', 'mnName', 'name', 'title', 'english_name', 'en_name', 'barcode');
function refsOf(body) {
  return unique(rows(body).map(row => {
    const code = field(row, 'code', 'id');
    return {code, name: nameOf(row) || code};
  }), 'code');
}
function variantsOf(list, parent) {
  const entries = [];
  for (const row of list) {
    const owner = field(row, 'product_id', 'productId');
    if (owner && owner !== parent) continue;
    const id = field(row, 'product_variant_id', 'variant_id', 'variantId', 'productVariantId', 'id');
    if (!id) continue;
    const barCode = field(row, 'barCode', 'barcode');
    const weight = field(row, 'weight');
    const unitCode = field(row, 'unitCode', 'unit_code');
    const sizeCode = field(row, 'sizeCode', 'size_code');
    const colorCode = field(row, 'colorCode', 'color_code');
    const labels = [
      field(row, 'variant_name', 'variantName', 'name'),
      field(row, 'size_name', 'sizeName', 'size') || sizeCode,
      field(row, 'color_name', 'colorName', 'color') || colorCode,
      field(row, 'unit_name', 'unitName', 'unit') || unitCode,
      weight, field(row, 'sku'), barCode
    ];
    const label = [...new Set(labels.filter(Boolean))].join(' · ') || 'Хувилбар ' + id;
    entries.push({id, barCode, weight, unitCode, sizeCode, colorCode, label});
  }
  return unique(entries, 'id');
}
// List responses sometimes have user-facing names only, while product details
// provide the reference codes and barcode. Join only by variant ID and parent.
function enrichVariants(list, embedded) {
  const details = new Map(embedded.map(v => [v.id, v]));
  for (const variant of list) {
    const detail = details.get(variant.id);
    if (!detail) continue;
    for (const key of ['barCode', 'weight', 'unitCode', 'sizeCode', 'colorCode']) variant[key] ||= detail[key];
    if (variant.label === 'Хувилбар ' + variant.id) variant.label = detail.label;
    else if (variant.barCode && !variant.label.includes(variant.barCode)) variant.label += ' · ' + variant.barCode;
  }
  return list;
}
function productOf(row) {
  const id = field(row, 'id', 'product_id', 'productId');
  const mnName = field(row, 'mnName', 'mn_name', 'product_mn_name');
  const name = field(row, 'name', 'product_name', 'product_display_name', 'title', 'english_name', 'en_name') || mnName || id;
  return {
    id, name, mnName,
    code: field(row, 'code', 'product_code', 'refNumber', 'ref_number', 'reference', 'sku'),
    supplier: field(row, 'supplier_name', 'supplierName', 'manufacturer_name', 'partner_name'),
    barCode: field(row, 'barCode', 'barcode'),
    categoryCode: field(row, 'categoryCode', 'category_code'),
    supplierCode: field(row, 'supplierCode', 'supplier_code'),
    variants: variantsOf(rows(row.variants), id)
  };
}
function createdId(body) {
  const id = text(body.data) || field(body.data, 'id') || field(body, 'id');
  if (!id) throw fault(uncertainMessage, 0, true);
  return id;
}
function requiredId(id) {
  const value = text(id);
  if (!value || /^(\.|\.\.)$|[\x00-\x1f\x7f\\/?#%]/.test(value)) throw fault('Бүртгэлийн дугаар буруу байна.');
  return value;
}
function checkedToken(token) {
  if (typeof token !== 'string' || !/^[!-~]+$/.test(token))
    throw fault('Oyudent Warehouse-д дахин нэвтэрнэ үү.', 401);
  return token;
}

export function createOyudentApi({fetchImpl = globalThis.fetch} = {}) {
  async function request(path, token, payload, write = false) {
    const login = path === '/admin-user/login';
    const headers = {Accept: 'application/json'};
    if (!login) headers.Authorization = 'Bearer ' + checkedToken(token);
    let body = payload;
    if (payload !== undefined && !(payload instanceof FormData)) {
      headers['Content-Type'] = 'application/json';
      body = JSON.stringify(payload);
    }
    const signal = AbortSignal.timeout(write ? 45000 : 30000);
    let response;
    try {
      response = await fetchImpl(base + path, {
        method: body === undefined ? 'GET' : 'POST', headers, body, signal,
        redirect: 'error', credentials: 'omit', cache: 'no-store'
      });
    } catch {
      throw fault(write ? uncertainMessage : 'Oyudent API-тай холбогдож чадсангүй. Холболтоо шалгана уу.', 0, write);
    }
    const status = response.status;
    if (!response.ok) {
      await response.body?.cancel().catch(() => {});
      if (status === 401 || status === 403) {
        throw fault(login ? 'Нэвтрэх нэр, нууц үгээ шалгана уу.' :
          status === 401 ? 'Oyudent Warehouse-д дахин нэвтэрнэ үү.' : 'Энэ үйлдлийг хийх эрх хүрэхгүй байна.', status);
      }
      if (write && (status >= 500 || status < 400 || status === 408))
        throw fault(uncertainMessage, status, true);
      if (status === 409) throw fault('Бүртгэл давхардсан байна. Бараа, баркодаа шалгана уу.', status);
      throw fault('Oyudent API хүсэлтийг хүлээж авсангүй (HTTP ' + status + ').', status);
    }
    let decoded;
    try { decoded = await response.json(); }
    catch { throw fault(write ? uncertainMessage : 'Oyudent API-ийн хариуг уншиж чадсангүй.', status, write); }
    const result = object(decoded) ? decoded : {data: decoded};
    if (result.status != null && result.status !== 'success') {
      if (write && !['error', 'failed', 'fail'].includes(result.status)) throw fault(uncertainMessage, status, true);
      throw fault(login ? 'Нэвтрэх нэр, нууц үгээ шалгана уу.' : 'Oyudent API хүсэлтийг зөвшөөрсөнгүй. Мэдээллээ шалгана уу.', status);
    }
    if (write && (status === 202 || (!object(decoded) && !text(decoded)) || result.error || result.success === false))
      throw fault(uncertainMessage, status, true);
    return result;
  }
  return {
    async login(username, password) {
      if (!text(username) || typeof password !== 'string' || !password)
        throw fault('Нэвтрэх нэр, нууц үгээ оруулна уу.');
      const {data} = await request('/admin-user/login', null, {username: text(username), password});
      const token = checkedToken(typeof data === 'string' ? data : field(data, 'accessToken', 'access_token', 'token'));
      await request('/admin-user/info', token);
      return token;
    },
    async refs(token) {
      const [categories, suppliers, units, colors, sizes] = await Promise.all([
        '/ref-data/PRODUCT_CATEGORY', '/partner/list?no_paginate=1', '/ref-data/PRODUCT_UNIT',
        '/ref-data/PRODUCT_COLOR', '/ref-data/PRODUCT_SIZE'
      ].map(path => request(path, token).then(refsOf)));
      return {categories, suppliers, units, colors, sizes};
    },
    async products(token) {
      let list = [];
      try { list = rows(await request('/product/list?no_paginate=1', token)); }
      catch (err) { if (![403, 404].includes(err.status)) throw err; }
      if (!list.length) {
        const light = await request('/product/ref', token);
        if (!rowArray(light)) throw fault('Барааны жагсаалтыг уншиж чадсангүй.');
        list = rows(light);
      }
      const products = unique(list.map(productOf), 'id');
      // The full names/SKUs/barcodes are sometimes in a separate catalog.
      let variants;
      try { variants = rows(await request('/product/variant/list?no_paginate=1', token)); }
      catch (err) {
        if (err.status === 401) throw err;
        return products;
      }
      const grouped = new Map();
      for (const variant of variants) {
        const key = field(variant, 'product_id', 'productId');
        if (!key) continue;
        if (!grouped.has(key)) grouped.set(key, []);
        grouped.get(key).push(variant);
      }
      for (const product of products) {
        const matches = grouped.get(product.id);
        if (matches) {
          const detailed = enrichVariants(variantsOf(matches, product.id), product.variants);
          product.variants = unique([...detailed, ...product.variants], 'id');
        }
      }
      return products;
    },
    async product(token, id) {
      id = requiredId(id);
      const escaped = encodeURIComponent(id);
      const {data} = await request('/product/' + escaped, token);
      if (!object(data) || field(data, 'id', 'product_id', 'productId') !== id)
        throw fault('Сонгосон барааны мэдээлэл таарахгүй байна.');
      const product = productOf(data);
      try {
        const catalog = await request('/product/variant/list?no_paginate=1&product_id=' + escaped, token);
        const variants = variantsOf(rows(catalog), id);
        if (variants.length) product.variants = enrichVariants(variants, product.variants);
        else if (!Array.isArray(data.variants) && !rowArray(catalog))
          throw fault('Хувилбарын мэдээллийг уншиж чадсангүй.');
      } catch (err) {
        if (err.status === 401 || !Array.isArray(data.variants)) throw err;
      }
      return product;
    },
    async barcode(token, categoryCode, supplierCode) {
      if (!text(supplierCode) || !text(categoryCode)) throw fault('Үйлдвэрлэгч, ангиллаа сонгоно уу.');
      const {data} = await request('/product/variant/barcode/generate', token, {
        supplierCode: text(supplierCode), categoryCode: text(categoryCode)
      });
      const value = text(data) || field(data, 'barcode', 'barCode');
      if (!value) throw fault('Баркод үүсгэж чадсангүй.');
      return value;
    },
    async createProduct(token, {name, mnName, code, description, categoryCode, supplierCode}) {
      return createdId(await request('/product/', token, {
        id: '', name, mnName, code, description, categoryCode, supplierCode, countryCode: '',
        isShowLanding: false, isPopular: false, onSale: false, orderMinimum: 0, quantityMinimum: 0,
        stockQuantity: 0, endDate: null
      }, true));
    },
    async createVariant(token, {productId, barCode, weight = '', colorCode = '', sizeCode = '', unitCode = ''}) {
      return createdId(await request('/product/variant/', token, {
        productId: requiredId(productId), id: '', barCode, weight, colorCode, sizeCode, unitCode, warehouseStock: []
      }, true));
    },
    async upload(token, productId, variantId, filename, bytes) {
      const variant = variantId != null && variantId !== '';
      const type = {jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', webp: 'image/webp'}[
        String(filename).split('.').pop().toLowerCase()
      ];
      const suffix = extension(type, bytes);
      const form = new FormData();
      form.append('productId', requiredId(productId));
      if (variant) form.append('productVariantId', requiredId(variantId));
      form.append('image', new Blob([bytes], {type}), (variant ? 'variant.' : 'product.') + suffix);
      const result = await request(variant ? '/product/variant/image' : '/product/image', token, form, true);
      if (result.status !== 'success' && result.success !== true && !result.data)
        throw fault(uncertainMessage, 0, true);
    }
  };
}
