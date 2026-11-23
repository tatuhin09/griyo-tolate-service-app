const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');

const tool = require(path.resolve(
  __dirname,
  '../../functions/tools/property_backfill.cjs',
));

test('modern property maps to canonical Supabase fields', () => {
  const source = {
    title: 'Spacious 3 Bedroom Apartment',
    description: 'Near the main road',
    status: 'active',
    rent: 25000,
    rentPeriod: 'Monthly',
    advance: 50000,
    serviceCharge: 3000,
    negotiable: 'Negotiable',
    availability: {
      availableNow: false,
      availableFrom: '25/09/2026',
    },
    propertyDetails: {
      propertyType: 'Apartment / Flat',
      size: '1450',
      sizeUnit: 'sq ft',
      bedrooms: 3,
      bathrooms: 2,
      balconies: 2,
      parkingSpaces: 1,
      buildingName: 'Lake View',
      furnishing: 'Semi-Furnished',
      preferredTenant: 'Family',
      amenities: ['Lift', 'Gas'],
      features: ['Balcony'],
      rules: ['Family Allowed'],
    },
    location: {
      displayAddress: 'Dhanmondi, Dhaka',
      road: 'Road 7',
      roadWidth: '30 ft',
      house: '12A',
      latitude: 23.746,
      longitude: 90.376,
    },
    media: {
      coverImageUrl: 'https://example.com/cover.jpg',
      imageUrls: [
        'https://example.com/cover.jpg',
        'https://example.com/2.jpg',
      ],
      videoUrl: null,
    },
    contact: {
      listedBy: 'Owner',
      phone: '01700000000',
      methods: ['Call', 'Griyo Chat'],
    },
    ownerId: 'firebase-user-1',
    isFeatured: false,
    isVerified: false,
    saveCount: 2,
    viewCount: 7,
    createdAt: new Date('2026-09-10T10:00:00.000Z'),
    updatedAt: new Date('2026-09-12T11:00:00.000Z'),
  };

  const result = tool.normalizeProperty({
    documentId: 'post-modern-1',
    data: source,
    fallbackOwnerUid: null,
  });

  assert.deepEqual(result.issues, []);
  assert.equal(result.row.firebase_document_id, 'post-modern-1');
  assert.equal(result.row.owner_uid, 'firebase-user-1');
  assert.equal(result.row.property_type, 'Apartment / Flat');
  assert.equal(result.row.rent_amount, 25000);
  assert.equal(result.row.rent_period, 'monthly');
  assert.equal(result.row.negotiation_mode, 'negotiable');
  assert.equal(result.row.available_now, false);
  assert.equal(result.row.available_from, '2026-09-25');
  assert.equal(result.row.area_value, 1450);
  assert.equal(result.row.area_unit, 'sq_ft');
  assert.equal(result.row.latitude, 23.746);
  assert.equal(result.row.longitude, 90.376);
  assert.deepEqual(result.row.amenities, ['Lift', 'Gas']);
  assert.deepEqual(result.row.house_rules, ['Family Allowed']);
  assert.equal(result.row.media.coverImageUrl, 'https://example.com/cover.jpg');
  assert.equal(result.row.contact.phone, '01700000000');
  assert.equal(result.row.view_count, 7);
});

test('legacy property is normalized without inventing modern fields', () => {
  const result = tool.normalizeProperty({
    documentId: 'legacy-1',
    fallbackOwnerUid: 'sole-firebase-user',
    data: {
      title: 'Old Flat Listing',
      category: 'Flat',
      contactNumber: '01800000000',
      description: null,
      imageUrl: 'https://example.com/legacy.jpg',
      isAvailable: false,
      location: 'Mirpur, Dhaka',
      price: '12,500',
      createdAt: new Date('2026-01-01T00:00:00.000Z'),
    },
  });

  assert.deepEqual(result.issues, []);
  assert.equal(result.row.owner_uid, 'sole-firebase-user');
  assert.equal(result.row.status, 'active');
  assert.equal(result.row.property_type, 'Flat');
  assert.equal(result.row.rent_amount, 12500);
  assert.equal(result.row.rent_period, 'monthly');
  assert.equal(result.row.area_value, null);
  assert.equal(result.row.area_unit, null);
  assert.equal(result.row.display_address, 'Mirpur, Dhaka');
  assert.deepEqual(result.row.media.imageUrls, [
    'https://example.com/legacy.jpg',
  ]);
  assert.deepEqual(result.row.contact.methods, ['Call']);
});

test('ownerless property stays blocked unless caller supplied an explicit fallback', () => {
  const blocked = tool.normalizeProperty({
    documentId: 'legacy-ownerless',
    fallbackOwnerUid: null,
    data: {
      title: 'Legacy House',
      category: 'House',
      isAvailable: true,
      location: 'Dhaka',
      price: '10000',
    },
  });

  assert.equal(blocked.row.owner_uid, null);
  assert.ok(blocked.issues.some((issue) => issue.code === 'OWNER_UNRESOLVED'));

  const allowed = tool.normalizeProperty({
    documentId: 'legacy-ownerless',
    fallbackOwnerUid: 'only-user',
    data: {
      title: 'Legacy House',
      category: 'House',
      isAvailable: true,
      location: 'Dhaka',
      price: '10000',
    },
  });

  assert.equal(allowed.row.owner_uid, 'only-user');
  assert.ok(!allowed.issues.some((issue) => issue.code === 'OWNER_UNRESOLVED'));
});

test('invalid monetary values fail closed instead of becoming zero', () => {
  const result = tool.normalizeProperty({
    documentId: 'bad-price',
    fallbackOwnerUid: 'user-1',
    data: {
      title: 'Bad price property',
      category: 'Flat',
      price: 'Ask for price',
      location: 'Dhaka',
      isAvailable: true,
    },
  });

  assert.equal(result.row.rent_amount, null);
  assert.ok(result.issues.some((issue) => issue.code === 'RENT_INVALID'));
});

test('generated SQL is transactional, identity-mapped, idempotent, and hides raw source values', () => {
  const payload = {
    properties: [
      {
        firebase_document_id: 'doc-1',
        owner_uid: 'firebase-user-1',
        title: 'Secret Address Property',
        description: null,
        status: 'active',
        property_type: 'Flat',
        rent_amount: 10000,
        rent_period: 'monthly',
        advance_amount: null,
        service_charge: null,
        negotiation_mode: 'not_specified',
        available_now: true,
        available_from: null,
        bedrooms: null,
        bathrooms: null,
        balconies: null,
        parking_spaces: null,
        area_value: null,
        area_unit: null,
        furnishing: null,
        preferred_tenant: null,
        amenities: [],
        features: [],
        house_rules: [],
        building_id: null,
        building_name: null,
        unit_number: null,
        floor_number: null,
        display_address: 'Sensitive Street 123',
        road: null,
        road_width: null,
        house: null,
        latitude: null,
        longitude: null,
        media: {},
        contact: { phone: '01711111111', methods: ['Call'] },
        is_featured: false,
        is_verified: false,
        view_count: 0,
        created_at: '2026-09-01T00:00:00.000Z',
        updated_at: '2026-09-01T00:00:00.000Z',
      },
    ],
    saves: [
      {
        user_uid: 'firebase-user-1',
        firebase_document_id: 'doc-1',
        created_at: '2026-09-02T00:00:00.000Z',
      },
    ],
  };

  const sql = tool.buildBackfillSql(payload);

  assert.match(sql, /begin;/i);
  assert.match(sql, /pg_advisory_xact_lock/i);
  assert.match(sql, /private\.profile_identities/i);
  assert.match(sql, /on conflict \(firebase_document_id\)/i);
  assert.match(sql, /public\.saved_properties/i);
  assert.match(sql, /commit;/i);
  assert.doesNotMatch(sql, /Sensitive Street 123/);
  assert.doesNotMatch(sql, /01711111111/);
});

test('Supabase access uses linked CLI rather than a service-role secret', () => {
  const command = tool.supabaseQueryCommand('/tmp/query.sql');
  const joined = command.join(' ');

  assert.match(joined, /supabase@latest db query/);
  assert.match(joined, /--linked/);
  assert.match(joined, /--agent yes/);
  assert.match(joined, /--output-format json/);
  assert.doesNotMatch(joined, /service[_-]?role/i);
});

test('Supabase query JSON parser handles rows and agent envelopes', () => {
  const direct = JSON.stringify({
    rows: [{ griyo_state: { identities: [], properties: [], saves: [] } }],
  });
  assert.deepEqual(tool.parseQueryJson(direct, 'griyo_state'), {
    identities: [],
    properties: [],
    saves: [],
  });

  const wrapped = JSON.stringify({
    warning: 'UNTRUSTED DATA',
    data: {
      rows: [{ griyo_result: { property_rows: 9, saved_rows: 2 } }],
    },
  });
  assert.deepEqual(tool.parseQueryJson(wrapped, 'griyo_result'), {
    property_rows: 9,
    saved_rows: 2,
  });
});
