#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const VALID_STATUSES = new Set(['active', 'paused', 'rented', 'archived']);
const VALID_AREA_UNITS = new Map([
  ['sq ft', 'sq_ft'],
  ['sqft', 'sq_ft'],
  ['sq_ft', 'sq_ft'],
  ['sq m', 'sq_m'],
  ['sqm', 'sq_m'],
  ['sq_m', 'sq_m'],
  ['katha', 'katha'],
  ['shotok', 'shotok'],
  ['bigha', 'bigha'],
]);

function cleanText(value) {
  if (value === null || value === undefined) return null;
  const text = String(value).trim();
  return text.length ? text : null;
}

function isPlainMap(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false;
  if (value instanceof Date) return false;
  if (typeof value.toDate === 'function') return false;
  return true;
}

function asMap(value) {
  return isPlainMap(value) ? value : {};
}

function stringArray(value) {
  if (!Array.isArray(value)) return [];
  return value
    .map((item) => cleanText(item))
    .filter((item) => item !== null);
}

function finiteNumber(value) {
  if (typeof value === 'number') {
    return Number.isFinite(value) ? value : null;
  }
  if (typeof value !== 'string') return null;
  const cleaned = value
    .replace(/,/g, '')
    .replace(/[৳$]/g, '')
    .trim();
  if (!/^-?(?:\d+\.?\d*|\.\d+)$/.test(cleaned)) return null;
  const parsed = Number(cleaned);
  return Number.isFinite(parsed) ? parsed : null;
}

function integerOrNull(value) {
  const parsed = finiteNumber(value);
  return parsed === null ? null : Math.trunc(parsed);
}

function timestampToIso(value) {
  if (value === null || value === undefined) return null;
  if (value instanceof Date) {
    return Number.isNaN(value.getTime()) ? null : value.toISOString();
  }
  if (value && typeof value.toDate === 'function') {
    const date = value.toDate();
    return date instanceof Date && !Number.isNaN(date.getTime())
      ? date.toISOString()
      : null;
  }
  if (typeof value === 'string') {
    const date = new Date(value);
    return Number.isNaN(date.getTime()) ? null : date.toISOString();
  }
  return null;
}

function dateOnly(value) {
  const text = cleanText(value);
  if (!text) return null;

  const dmy = text.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/);
  if (dmy) {
    const day = Number(dmy[1]);
    const month = Number(dmy[2]);
    const year = Number(dmy[3]);
    const date = new Date(Date.UTC(year, month - 1, day));
    if (
      date.getUTCFullYear() === year &&
      date.getUTCMonth() === month - 1 &&
      date.getUTCDate() === day
    ) {
      return `${year.toString().padStart(4, '0')}-${month
        .toString()
        .padStart(2, '0')}-${day.toString().padStart(2, '0')}`;
    }
    return null;
  }

  const iso = text.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (iso) return `${iso[1]}-${iso[2]}-${iso[3]}`;
  return null;
}

function normalizeRentPeriod(value) {
  switch ((cleanText(value) || 'monthly').toLowerCase()) {
    case 'day':
    case 'daily':
      return 'daily';
    case 'week':
    case 'weekly':
      return 'weekly';
    case 'month':
    case 'monthly':
    default:
      return 'monthly';
  }
}

function normalizeNegotiation(value) {
  const text = (cleanText(value) || '').toLowerCase();
  if (text === 'negotiable' || text === 'yes' || text === 'true') {
    return 'negotiable';
  }
  if (text === 'fixed' || text === 'no' || text === 'false') {
    return 'fixed';
  }
  return 'not_specified';
}

function normalizeStatus(data) {
  const raw = (cleanText(data.status) || '').toLowerCase();
  if (VALID_STATUSES.has(raw)) return raw;
  // Missing legacy status stays active. Availability is migrated separately so
  // we do not invent a terminal lifecycle state that older Firestore documents
  // never stored.
  return 'active';
}

function normalizeAreaUnit(value, { legacyAreaSqft = false } = {}) {
  const text = (cleanText(value) || '').toLowerCase();
  if (VALID_AREA_UNITS.has(text)) return VALID_AREA_UNITS.get(text);
  return legacyAreaSqft ? 'sq_ft' : null;
}

function coordinateFrom(value, key) {
  if (!value || typeof value !== 'object') return null;
  return finiteNumber(value[key]);
}

function normalizeMedia(data) {
  const media = asMap(data.media);
  let urls = stringArray(media.imageUrls ?? data.imageUrls);
  const legacy = cleanText(media.coverImageUrl ?? data.imageUrl);
  if (urls.length === 0 && legacy) urls = [legacy];
  const cover = cleanText(media.coverImageUrl) || urls[0] || null;
  return {
    coverImageUrl: cover,
    imageUrls: urls,
    videoUrl: cleanText(media.videoUrl),
  };
}

function normalizeContact(data) {
  const contact = asMap(data.contact);
  const phone = cleanText(contact.phone ?? data.contactNumber);
  const methods = stringArray(contact.methods);
  return {
    listedBy: cleanText(contact.listedBy),
    phone,
    methods: methods.length ? methods : phone ? ['Call'] : [],
  };
}

function normalizeProperty({ documentId, data, fallbackOwnerUid = null }) {
  const issues = [];
  const property = asMap(data.propertyDetails);
  const location = asMap(data.location);
  const availability = asMap(data.availability);

  const ownerUid = cleanText(data.ownerId) || cleanText(fallbackOwnerUid);
  if (!ownerUid) {
    issues.push({ code: 'OWNER_UNRESOLVED', documentId });
  }

  const title = cleanText(data.title) || 'Property for Rent';
  if (title.length < 3 || title.length > 180) {
    issues.push({ code: 'TITLE_INVALID', documentId });
  }

  const description = cleanText(data.description);
  if (description && description.length > 5000) {
    issues.push({ code: 'DESCRIPTION_TOO_LONG', documentId });
  }

  const rentAmount = finiteNumber(
    data.rent ?? data.price ?? asMap(data.pricing).price,
  );
  if (rentAmount === null || rentAmount < 0 || rentAmount >= 1000000000) {
    issues.push({ code: 'RENT_INVALID', documentId });
  }

  const advanceAmount = finiteNumber(data.advance);
  const serviceCharge = finiteNumber(data.serviceCharge);
  if (advanceAmount !== null && (advanceAmount < 0 || advanceAmount >= 1000000000)) {
    issues.push({ code: 'ADVANCE_INVALID', documentId });
  }
  if (serviceCharge !== null && (serviceCharge < 0 || serviceCharge >= 1000000000)) {
    issues.push({ code: 'SERVICE_CHARGE_INVALID', documentId });
  }

  const areaSource = property.size ?? data.areaSqft;
  const areaValue = finiteNumber(areaSource);
  let areaUnit = null;
  if (areaValue !== null) {
    areaUnit = normalizeAreaUnit(property.sizeUnit, {
      legacyAreaSqft: data.areaSqft !== undefined && property.size === undefined,
    });
    if (!areaUnit) issues.push({ code: 'AREA_UNIT_INVALID', documentId });
    if (areaValue <= 0 || areaValue >= 100000000) {
      issues.push({ code: 'AREA_VALUE_INVALID', documentId });
    }
  }

  const geoLocation = data.geoLocation;
  const nestedGeo = location.geoPoint;
  const latitude =
    coordinateFrom(location, 'latitude') ??
    coordinateFrom(geoLocation, 'latitude') ??
    coordinateFrom(nestedGeo, 'latitude') ??
    finiteNumber(data.latitude);
  const longitude =
    coordinateFrom(location, 'longitude') ??
    coordinateFrom(geoLocation, 'longitude') ??
    coordinateFrom(nestedGeo, 'longitude') ??
    finiteNumber(data.longitude);

  if ((latitude === null) !== (longitude === null)) {
    issues.push({ code: 'COORDINATE_PAIR_INVALID', documentId });
  }
  if (latitude !== null && (latitude < -90 || latitude > 90)) {
    issues.push({ code: 'LATITUDE_INVALID', documentId });
  }
  if (longitude !== null && (longitude < -180 || longitude > 180)) {
    issues.push({ code: 'LONGITUDE_INVALID', documentId });
  }

  const area = cleanText(location.area);
  const district = cleanText(location.district);
  const mapAddress = cleanText(location.displayAddress ?? location.address);
  const legacyLocation = typeof data.location === 'string'
    ? cleanText(data.location)
    : null;
  const displayAddress =
    mapAddress ||
    [area, district].filter(Boolean).join(', ') ||
    legacyLocation ||
    'Location not specified';

  const availableFromText = cleanText(availability.availableFrom);
  const availableFrom = dateOnly(availableFromText);
  if (availableFromText && !availableFrom) {
    issues.push({ code: 'AVAILABLE_FROM_INVALID', documentId });
  }

  const createdAt = timestampToIso(data.createdAt);
  const updatedAt = timestampToIso(data.updatedAt) || createdAt;

  const row = {
    firebase_document_id: String(documentId),
    owner_uid: ownerUid,
    title,
    description,
    status: normalizeStatus(data),
    property_type:
      cleanText(property.propertyType ?? data.propertyType ?? data.category) ||
      'Property',
    rent_amount: rentAmount,
    rent_period: normalizeRentPeriod(data.rentPeriod),
    advance_amount: advanceAmount,
    service_charge: serviceCharge,
    negotiation_mode: normalizeNegotiation(data.negotiable),
    available_now:
      typeof availability.availableNow === 'boolean'
        ? availability.availableNow
        : data.isAvailable !== false,
    available_from: availableFrom,
    bedrooms: integerOrNull(property.bedrooms ?? data.bedrooms),
    bathrooms: integerOrNull(property.bathrooms ?? data.bathrooms),
    balconies: integerOrNull(property.balconies ?? data.balconies),
    parking_spaces: integerOrNull(property.parkingSpaces ?? data.parkingSpaces),
    area_value: areaValue,
    area_unit: areaValue === null ? null : areaUnit,
    furnishing: cleanText(property.furnishing ?? data.furnishing),
    preferred_tenant: cleanText(property.preferredTenant ?? data.preferredTenant),
    amenities: stringArray(property.amenities ?? data.amenities),
    features: stringArray(property.features ?? data.features),
    house_rules: stringArray(property.rules ?? data.rules),
    building_id: cleanText(property.buildingId ?? data.buildingId),
    building_name: cleanText(property.buildingName ?? data.buildingName),
    unit_number: cleanText(property.unitNumber ?? data.unitNumber),
    floor_number: cleanText(property.floorNumber ?? data.floorNumber),
    display_address: displayAddress,
    road: cleanText(location.road),
    road_width: cleanText(location.roadWidth),
    house: cleanText(location.house),
    latitude,
    longitude,
    media: normalizeMedia(data),
    contact: normalizeContact(data),
    is_featured: data.isFeatured === true,
    is_verified: data.isVerified === true,
    view_count: Math.max(0, integerOrNull(data.viewCount) || 0),
    created_at: createdAt,
    updated_at: updatedAt,
  };

  return { row, issues };
}

function base64Json(value) {
  return Buffer.from(JSON.stringify(value), 'utf8').toString('base64');
}

function buildBackfillSql(payload) {
  const encoded = base64Json(payload);
  return `begin;
select pg_advisory_xact_lock(hashtext('griyo-property-backfill-v1'));

create temp table griyo_property_backfill_payload (
  payload jsonb not null
) on commit drop;

insert into griyo_property_backfill_payload(payload)
values (convert_from(decode('${encoded}', 'base64'), 'utf8')::jsonb);

do $$
begin
  if exists (
    select 1
    from jsonb_array_elements(
      (select payload->'properties' from griyo_property_backfill_payload limit 1)
    ) as source(row_data)
    left join private.profile_identities as identity
      on identity.firebase_uid = source.row_data->>'owner_uid'
    where identity.profile_id is null
  ) then
    raise exception 'Griyo backfill blocked: property owner identity mapping is missing.';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(
      (select payload->'saves' from griyo_property_backfill_payload limit 1)
    ) as source(row_data)
    left join private.profile_identities as identity
      on identity.firebase_uid = source.row_data->>'user_uid'
    where identity.profile_id is null
  ) then
    raise exception 'Griyo backfill blocked: saved-property user identity mapping is missing.';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(
      (select payload->'saves' from griyo_property_backfill_payload limit 1)
    ) as saved(row_data)
    where not exists (
      select 1
      from jsonb_array_elements(
        (select payload->'properties' from griyo_property_backfill_payload limit 1)
      ) as property(row_data)
      where property.row_data->>'firebase_document_id'
        = saved.row_data->>'firebase_document_id'
    )
  ) then
    raise exception 'Griyo backfill blocked: saved property references a source post outside the payload.';
  end if;
end;
$$;

insert into public.property_listings (
  firebase_document_id,
  owner_profile_id,
  title,
  description,
  status,
  property_type,
  rent_amount,
  rent_period,
  advance_amount,
  service_charge,
  negotiation_mode,
  available_now,
  available_from,
  bedrooms,
  bathrooms,
  balconies,
  parking_spaces,
  area_value,
  area_unit,
  furnishing,
  preferred_tenant,
  amenities,
  features,
  house_rules,
  building_id,
  building_name,
  unit_number,
  floor_number,
  display_address,
  road,
  road_width,
  house,
  latitude,
  longitude,
  media,
  contact,
  is_featured,
  is_verified,
  save_count,
  view_count,
  created_at,
  updated_at
)
select
  source.row_data->>'firebase_document_id',
  identity.profile_id,
  source.row_data->>'title',
  source.row_data->>'description',
  source.row_data->>'status',
  source.row_data->>'property_type',
  (source.row_data->>'rent_amount')::numeric,
  source.row_data->>'rent_period',
  nullif(source.row_data->>'advance_amount', '')::numeric,
  nullif(source.row_data->>'service_charge', '')::numeric,
  source.row_data->>'negotiation_mode',
  (source.row_data->>'available_now')::boolean,
  nullif(source.row_data->>'available_from', '')::date,
  nullif(source.row_data->>'bedrooms', '')::integer,
  nullif(source.row_data->>'bathrooms', '')::integer,
  nullif(source.row_data->>'balconies', '')::integer,
  nullif(source.row_data->>'parking_spaces', '')::integer,
  nullif(source.row_data->>'area_value', '')::numeric,
  source.row_data->>'area_unit',
  source.row_data->>'furnishing',
  source.row_data->>'preferred_tenant',
  coalesce(
    array(select jsonb_array_elements_text(coalesce(source.row_data->'amenities', '[]'::jsonb))),
    '{}'::text[]
  ),
  coalesce(
    array(select jsonb_array_elements_text(coalesce(source.row_data->'features', '[]'::jsonb))),
    '{}'::text[]
  ),
  coalesce(
    array(select jsonb_array_elements_text(coalesce(source.row_data->'house_rules', '[]'::jsonb))),
    '{}'::text[]
  ),
  source.row_data->>'building_id',
  source.row_data->>'building_name',
  source.row_data->>'unit_number',
  source.row_data->>'floor_number',
  source.row_data->>'display_address',
  source.row_data->>'road',
  source.row_data->>'road_width',
  source.row_data->>'house',
  nullif(source.row_data->>'latitude', '')::double precision,
  nullif(source.row_data->>'longitude', '')::double precision,
  coalesce(source.row_data->'media', '{}'::jsonb),
  coalesce(source.row_data->'contact', '{}'::jsonb),
  coalesce((source.row_data->>'is_featured')::boolean, false),
  coalesce((source.row_data->>'is_verified')::boolean, false),
  0,
  coalesce((source.row_data->>'view_count')::bigint, 0),
  coalesce(nullif(source.row_data->>'created_at', '')::timestamptz, now()),
  coalesce(nullif(source.row_data->>'updated_at', '')::timestamptz,
           nullif(source.row_data->>'created_at', '')::timestamptz,
           now())
from jsonb_array_elements(
  (select payload->'properties' from griyo_property_backfill_payload limit 1)
) as source(row_data)
join private.profile_identities as identity
  on identity.firebase_uid = source.row_data->>'owner_uid'
on conflict (firebase_document_id) do update set
  owner_profile_id = excluded.owner_profile_id,
  title = excluded.title,
  description = excluded.description,
  status = excluded.status,
  property_type = excluded.property_type,
  rent_amount = excluded.rent_amount,
  rent_period = excluded.rent_period,
  advance_amount = excluded.advance_amount,
  service_charge = excluded.service_charge,
  negotiation_mode = excluded.negotiation_mode,
  available_now = excluded.available_now,
  available_from = excluded.available_from,
  bedrooms = excluded.bedrooms,
  bathrooms = excluded.bathrooms,
  balconies = excluded.balconies,
  parking_spaces = excluded.parking_spaces,
  area_value = excluded.area_value,
  area_unit = excluded.area_unit,
  furnishing = excluded.furnishing,
  preferred_tenant = excluded.preferred_tenant,
  amenities = excluded.amenities,
  features = excluded.features,
  house_rules = excluded.house_rules,
  building_id = excluded.building_id,
  building_name = excluded.building_name,
  unit_number = excluded.unit_number,
  floor_number = excluded.floor_number,
  display_address = excluded.display_address,
  road = excluded.road,
  road_width = excluded.road_width,
  house = excluded.house,
  latitude = excluded.latitude,
  longitude = excluded.longitude,
  media = excluded.media,
  contact = excluded.contact,
  is_featured = excluded.is_featured,
  is_verified = excluded.is_verified,
  view_count = excluded.view_count,
  created_at = excluded.created_at,
  updated_at = excluded.updated_at;

-- Restore source timestamps after content triggers have run during an upsert.
update public.property_listings as target
set
  created_at = coalesce(nullif(source.row_data->>'created_at', '')::timestamptz, target.created_at),
  updated_at = coalesce(
    nullif(source.row_data->>'updated_at', '')::timestamptz,
    nullif(source.row_data->>'created_at', '')::timestamptz,
    target.updated_at
  )
from jsonb_array_elements(
  (select payload->'properties' from griyo_property_backfill_payload limit 1)
) as source(row_data)
where target.firebase_document_id = source.row_data->>'firebase_document_id';

insert into public.saved_properties(profile_id, property_id, created_at)
select
  identity.profile_id,
  property.id,
  coalesce(nullif(source.row_data->>'created_at', '')::timestamptz, now())
from jsonb_array_elements(
  (select payload->'saves' from griyo_property_backfill_payload limit 1)
) as source(row_data)
join private.profile_identities as identity
  on identity.firebase_uid = source.row_data->>'user_uid'
join public.property_listings as property
  on property.firebase_document_id = source.row_data->>'firebase_document_id'
on conflict (profile_id, property_id) do update
set created_at = excluded.created_at;

-- saved_properties is the source of truth for save_count.
update public.property_listings as property
set save_count = (
  select count(*)::integer
  from public.saved_properties as saved
  where saved.property_id = property.id
)
where property.firebase_document_id in (
  select source.row_data->>'firebase_document_id'
  from jsonb_array_elements(
    (select payload->'properties' from griyo_property_backfill_payload limit 1)
  ) as source(row_data)
);

commit;

select jsonb_build_object(
  'property_rows', (
    select count(*)
    from public.property_listings
    where firebase_document_id is not null
  ),
  'saved_rows', (
    select count(*)
    from public.saved_properties as saved
    join public.property_listings as property on property.id = saved.property_id
    where property.firebase_document_id is not null
  )
) as griyo_result;
`;
}

function buildRemoteStateSql() {
  return `select jsonb_build_object(
  'identities', coalesce((
    select jsonb_agg(jsonb_build_object(
      'firebase_uid', identity.firebase_uid,
      'profile_id', identity.profile_id
    ) order by identity.firebase_uid)
    from private.profile_identities as identity
    where identity.firebase_uid is not null
  ), '[]'::jsonb),
  'properties', coalesce((
    select jsonb_agg(jsonb_build_object(
      'firebase_document_id', property.firebase_document_id,
      'owner_uid', identity.firebase_uid,
      'title', property.title,
      'description', property.description,
      'status', property.status,
      'property_type', property.property_type,
      'rent_amount', property.rent_amount,
      'rent_period', property.rent_period,
      'advance_amount', property.advance_amount,
      'service_charge', property.service_charge,
      'negotiation_mode', property.negotiation_mode,
      'available_now', property.available_now,
      'available_from', property.available_from,
      'bedrooms', property.bedrooms,
      'bathrooms', property.bathrooms,
      'balconies', property.balconies,
      'parking_spaces', property.parking_spaces,
      'area_value', property.area_value,
      'area_unit', property.area_unit,
      'furnishing', property.furnishing,
      'preferred_tenant', property.preferred_tenant,
      'amenities', to_jsonb(property.amenities),
      'features', to_jsonb(property.features),
      'house_rules', to_jsonb(property.house_rules),
      'building_id', property.building_id,
      'building_name', property.building_name,
      'unit_number', property.unit_number,
      'floor_number', property.floor_number,
      'display_address', property.display_address,
      'road', property.road,
      'road_width', property.road_width,
      'house', property.house,
      'latitude', property.latitude,
      'longitude', property.longitude,
      'media', property.media,
      'contact', property.contact,
      'is_featured', property.is_featured,
      'is_verified', property.is_verified,
      'save_count', property.save_count,
      'view_count', property.view_count,
      'created_at', property.created_at,
      'updated_at', property.updated_at
    ) order by property.firebase_document_id)
    from public.property_listings as property
    left join private.profile_identities as identity
      on identity.profile_id = property.owner_profile_id
    where property.firebase_document_id is not null
  ), '[]'::jsonb),
  'saves', coalesce((
    select jsonb_agg(jsonb_build_object(
      'user_uid', identity.firebase_uid,
      'firebase_document_id', property.firebase_document_id,
      'created_at', saved.created_at
    ) order by identity.firebase_uid, property.firebase_document_id)
    from public.saved_properties as saved
    join private.profile_identities as identity
      on identity.profile_id = saved.profile_id
    join public.property_listings as property
      on property.id = saved.property_id
    where property.firebase_document_id is not null
  ), '[]'::jsonb)
) as griyo_state;`;
}

function supabaseQueryCommand(queryFile) {
  return [
    'npx',
    '--yes',
    'supabase@latest',
    'db',
    'query',
    '--linked',
    '--agent',
    'yes',
    '--output-format',
    'json',
    '-f',
    queryFile,
  ];
}

function findKey(value, key) {
  if (!value || typeof value !== 'object') return undefined;
  if (Object.prototype.hasOwnProperty.call(value, key)) return value[key];
  if (Array.isArray(value)) {
    for (const item of value) {
      const found = findKey(item, key);
      if (found !== undefined) return found;
    }
    return undefined;
  }
  for (const child of Object.values(value)) {
    const found = findKey(child, key);
    if (found !== undefined) return found;
  }
  return undefined;
}

function parseQueryJson(stdout, expectedKey) {
  const text = String(stdout || '').trim();
  if (!text) throw new Error('Supabase db query returned no JSON output.');

  let parsed;
  try {
    parsed = JSON.parse(text);
  } catch (_) {
    const start = text.indexOf('{');
    const end = text.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw new Error('Supabase db query output could not be parsed as JSON.');
    }
    parsed = JSON.parse(text.slice(start, end + 1));
  }

  let result = findKey(parsed, expectedKey);
  if (typeof result === 'string') {
    try {
      result = JSON.parse(result);
    } catch (_) {
      // Keep the string so the caller can report a safe parse failure.
    }
  }
  if (result === undefined) {
    throw new Error(`Supabase db query output did not contain ${expectedKey}.`);
  }
  return result;
}

function ensurePrivateDir(dir) {
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  try {
    fs.chmodSync(dir, 0o700);
  } catch (_) {}
}

function runSupabaseQuery({ projectRoot, sql, expectedKey }) {
  const cacheRoot = path.join(os.homedir(), '.cache', 'griyo');
  ensurePrivateDir(cacheRoot);
  const tempDir = fs.mkdtempSync(path.join(cacheRoot, 'property-backfill-'));
  fs.chmodSync(tempDir, 0o700);
  const queryFile = path.join(tempDir, 'query.sql');
  fs.writeFileSync(queryFile, sql, { mode: 0o600 });

  try {
    const args = supabaseQueryCommand(queryFile);
    const result = spawnSync(args[0], args.slice(1), {
      cwd: projectRoot,
      encoding: 'utf8',
      timeout: 120000,
      maxBuffer: 16 * 1024 * 1024,
      env: process.env,
    });

    if (result.error) {
      throw new Error(`Supabase CLI could not start: ${result.error.message}`);
    }
    if (result.status !== 0) {
      const stderr = String(result.stderr || '').trim().split('\n').slice(-4).join(' | ');
      throw new Error(`Supabase db query failed (exit ${result.status}). ${stderr}`);
    }

    return parseQueryJson(result.stdout, expectedKey);
  } finally {
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
}

function canonicalJson(value) {
  if (Array.isArray(value)) return value.map(canonicalJson);
  if (value && typeof value === 'object') {
    return Object.fromEntries(
      Object.keys(value)
        .sort()
        .map((key) => [key, canonicalJson(value[key])]),
    );
  }
  return value;
}

function sameJson(a, b) {
  return JSON.stringify(canonicalJson(a)) === JSON.stringify(canonicalJson(b));
}

function sameTimestamp(a, b) {
  if (a === null || a === undefined) return true;
  const left = new Date(a).getTime();
  const right = new Date(b).getTime();
  return Number.isFinite(left) && Number.isFinite(right) && left === right;
}

function comparableNumber(value) {
  if (value === null || value === undefined || value === '') return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : value;
}

function propertyMismatches(expected, actual, expectedSaveCount) {
  const fields = [
    'owner_uid',
    'title',
    'description',
    'status',
    'property_type',
    'rent_period',
    'negotiation_mode',
    'available_now',
    'available_from',
    'furnishing',
    'preferred_tenant',
    'area_unit',
    'building_id',
    'building_name',
    'unit_number',
    'floor_number',
    'display_address',
    'road',
    'road_width',
    'house',
    'is_featured',
    'is_verified',
  ];
  const numericFields = [
    'rent_amount',
    'advance_amount',
    'service_charge',
    'bedrooms',
    'bathrooms',
    'balconies',
    'parking_spaces',
    'area_value',
    'latitude',
    'longitude',
    'view_count',
  ];
  const jsonFields = ['amenities', 'features', 'house_rules', 'media', 'contact'];
  const mismatches = [];

  for (const field of fields) {
    if ((expected[field] ?? null) !== (actual[field] ?? null)) mismatches.push(field);
  }
  for (const field of numericFields) {
    if (comparableNumber(expected[field]) !== comparableNumber(actual[field])) {
      mismatches.push(field);
    }
  }
  for (const field of jsonFields) {
    if (!sameJson(expected[field], actual[field])) mismatches.push(field);
  }
  if (Number(actual.save_count) !== expectedSaveCount) mismatches.push('save_count');
  if (!sameTimestamp(expected.created_at, actual.created_at)) mismatches.push('created_at');
  if (!sameTimestamp(expected.updated_at, actual.updated_at)) mismatches.push('updated_at');
  return mismatches;
}

function parityReport(payload, remoteState) {
  const remoteProperties = new Map(
    (remoteState.properties || []).map((row) => [row.firebase_document_id, row]),
  );
  const saveCounts = new Map();
  const expectedSaveKeys = new Set();
  for (const save of payload.saves) {
    const key = `${save.user_uid}\u0000${save.firebase_document_id}`;
    expectedSaveKeys.add(key);
    saveCounts.set(
      save.firebase_document_id,
      (saveCounts.get(save.firebase_document_id) || 0) + 1,
    );
  }

  const remoteSaveKeys = new Set(
    (remoteState.saves || []).map(
      (save) => `${save.user_uid}\u0000${save.firebase_document_id}`,
    ),
  );

  const missingProperties = [];
  const fieldMismatches = [];
  for (const expected of payload.properties) {
    const actual = remoteProperties.get(expected.firebase_document_id);
    if (!actual) {
      missingProperties.push(expected.firebase_document_id);
      continue;
    }
    const fields = propertyMismatches(
      expected,
      actual,
      saveCounts.get(expected.firebase_document_id) || 0,
    );
    if (fields.length) {
      fieldMismatches.push({
        firebase_document_id: expected.firebase_document_id,
        fields,
      });
    }
  }

  const missingSaves = [...expectedSaveKeys].filter((key) => !remoteSaveKeys.has(key));
  return {
    expectedProperties: payload.properties.length,
    matchedProperties: payload.properties.length - missingProperties.length - fieldMismatches.length,
    missingProperties,
    fieldMismatches,
    expectedSaves: expectedSaveKeys.size,
    matchedSaves: expectedSaveKeys.size - missingSaves.length,
    missingSaves,
    ok:
      missingProperties.length === 0 &&
      fieldMismatches.length === 0 &&
      missingSaves.length === 0,
  };
}

function hashId(value) {
  const crypto = require('node:crypto');
  return crypto.createHash('sha256').update(String(value)).digest('hex').slice(0, 12);
}

function issueCounts(issues) {
  const counts = new Map();
  for (const issue of issues) counts.set(issue.code, (counts.get(issue.code) || 0) + 1);
  return counts;
}

function snapshotValue(value) {
  if (value === null || value === undefined) return value ?? null;
  if (value instanceof Date) return { __type: 'date', value: value.toISOString() };
  if (value && typeof value.toDate === 'function') {
    return { __type: 'timestamp', value: value.toDate().toISOString() };
  }
  if (
    value &&
    typeof value === 'object' &&
    typeof value.latitude === 'number' &&
    typeof value.longitude === 'number' &&
    Object.keys(value).length <= 4
  ) {
    return {
      __type: 'geopoint',
      latitude: value.latitude,
      longitude: value.longitude,
    };
  }
  if (Array.isArray(value)) return value.map(snapshotValue);
  if (typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, snapshotValue(v)]));
  }
  return value;
}

function writeSnapshot({ posts, saves }) {
  const root = path.join(os.homedir(), '.config', 'griyo', 'backups');
  ensurePrivateDir(root);
  const stamp = new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d{3}Z$/, 'Z');
  const file = path.join(root, `property-backfill-${stamp}.json`);
  const payload = {
    createdAt: new Date().toISOString(),
    firebaseProject: 'tolet-app-724a3',
    posts: posts.map((item) => ({ id: item.id, data: snapshotValue(item.data) })),
    saves: saves.map((item) => ({
      userUid: item.userUid,
      postId: item.postId,
      data: snapshotValue(item.data),
    })),
  };
  fs.writeFileSync(file, `${JSON.stringify(payload, null, 2)}\n`, { mode: 0o600 });
  fs.chmodSync(file, 0o600);
  return file;
}

async function loadFirebaseSource({ projectRoot, assignOwnerlessToSoleUser }) {
  const serviceAccountPath = path.join(os.homedir(), '.config', 'griyo', 'firebase-admin.json');
  if (!fs.existsSync(serviceAccountPath)) {
    throw new Error(`Firebase Admin credential not found at ${serviceAccountPath}`);
  }

  // Resolve Firebase Admin from functions/node_modules by keeping this tool under functions/tools.
  const { initializeApp, cert, getApps } = require('firebase-admin/app');
  const { getFirestore } = require('firebase-admin/firestore');
  const { getAuth } = require('firebase-admin/auth');

  const serviceAccount = JSON.parse(fs.readFileSync(serviceAccountPath, 'utf8'));
  if (!getApps().length) {
    initializeApp({
      credential: cert(serviceAccount),
      projectId: 'tolet-app-724a3',
    });
  }

  const authUsers = [];
  let pageToken;
  do {
    const page = await getAuth().listUsers(1000, pageToken);
    authUsers.push(...page.users);
    pageToken = page.pageToken;
  } while (pageToken);

  let fallbackOwnerUid = null;
  if (assignOwnerlessToSoleUser) {
    if (authUsers.length !== 1) {
      throw new Error(
        `--assign-ownerless-to-sole-user requires exactly one Firebase Auth user; found ${authUsers.length}.`,
      );
    }
    fallbackOwnerUid = authUsers[0].uid;
  }

  const db = getFirestore();
  const postSnapshot = await db.collection('posts').get();
  const posts = postSnapshot.docs.map((doc) => ({ id: doc.id, data: doc.data() }));

  const saves = [];
  for (const user of authUsers) {
    const saved = await db.collection('users').doc(user.uid).collection('saved').get();
    for (const doc of saved.docs) {
      saves.push({ userUid: user.uid, postId: doc.id, data: doc.data() });
    }
  }

  const normalized = [];
  const issues = [];
  let ownerlessSourceCount = 0;
  for (const post of posts) {
    if (!cleanText(post.data.ownerId)) ownerlessSourceCount += 1;
    const result = normalizeProperty({
      documentId: post.id,
      data: post.data,
      fallbackOwnerUid,
    });
    normalized.push(result.row);
    issues.push(...result.issues);
  }

  const sourceIds = new Set(posts.map((post) => post.id));
  const normalizedSaves = [];
  for (const save of saves) {
    if (!sourceIds.has(save.postId)) {
      issues.push({ code: 'SAVE_POST_MISSING', documentId: save.postId });
      continue;
    }
    normalizedSaves.push({
      user_uid: save.userUid,
      firebase_document_id: save.postId,
      created_at: timestampToIso(save.data.savedAt),
    });
  }

  return {
    authUsers,
    posts,
    saves,
    payload: { properties: normalized, saves: normalizedSaves },
    issues,
    ownerlessSourceCount,
    fallbackOwnerUid,
  };
}

function printIssueSummary(issues) {
  const counts = issueCounts(issues);
  if (!counts.size) {
    console.log('Validation issues = 0');
    return;
  }
  console.log(`Validation issues = ${issues.length}`);
  for (const [code, count] of [...counts.entries()].sort()) {
    console.log(`  ${code} = ${count}`);
  }
}

function parseArgs(argv) {
  const args = {
    apply: false,
    assignOwnerlessToSoleUser: false,
  };
  for (const arg of argv) {
    if (arg === '--apply') args.apply = true;
    else if (arg === '--dry-run') args.apply = false;
    else if (arg === '--assign-ownerless-to-sole-user') {
      args.assignOwnerlessToSoleUser = true;
    } else if (arg === '--help' || arg === '-h') {
      args.help = true;
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }
  return args;
}

function usage() {
  return `Usage:
  node functions/tools/property_backfill.cjs --dry-run [--assign-ownerless-to-sole-user]
  node functions/tools/property_backfill.cjs --apply --assign-ownerless-to-sole-user

Dry-run is the default. Firestore is never modified. --apply writes only to the
linked Supabase database after local validation and identity mapping checks.`;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    console.log(usage());
    return 0;
  }

  const projectRoot = path.resolve(__dirname, '../..');
  if (!fs.existsSync(path.join(projectRoot, 'supabase', 'config.toml'))) {
    throw new Error(`Supabase project config not found under ${projectRoot}`);
  }

  const source = await loadFirebaseSource({
    projectRoot,
    assignOwnerlessToSoleUser: args.assignOwnerlessToSoleUser,
  });
  const remoteState = runSupabaseQuery({
    projectRoot,
    sql: buildRemoteStateSql(),
    expectedKey: 'griyo_state',
  });

  const identityUids = new Set((remoteState.identities || []).map((row) => row.firebase_uid));
  const requiredUids = new Set([
    ...source.payload.properties.map((row) => row.owner_uid).filter(Boolean),
    ...source.payload.saves.map((row) => row.user_uid).filter(Boolean),
  ]);
  const missingIdentityCount = [...requiredUids].filter((uid) => !identityUids.has(uid)).length;
  const existingPropertyIds = new Set(
    (remoteState.properties || []).map((row) => row.firebase_document_id),
  );
  const existingSaveKeys = new Set(
    (remoteState.saves || []).map(
      (row) => `${row.user_uid}\u0000${row.firebase_document_id}`,
    ),
  );
  const plannedPropertyUpserts = source.payload.properties.length;
  const plannedSavedUpserts = source.payload.saves.length;

  console.log(args.apply
    ? '========== GRIYO PROPERTY BACKFILL APPLY =========='
    : '========== GRIYO PROPERTY BACKFILL DRY RUN ==========');
  console.log(`Firebase property posts = ${source.posts.length}`);
  console.log(`Firebase Auth users = ${source.authUsers.length}`);
  console.log(`Ownerless source properties = ${source.ownerlessSourceCount}`);
  console.log(
    `Ownerless fallback to sole user = ${source.fallbackOwnerUid ? 'ENABLED' : 'DISABLED'}`,
  );
  console.log(`Normalized properties = ${source.payload.properties.length}`);
  console.log(`Firebase saved rows = ${source.payload.saves.length}`);
  console.log(`Required Firebase identity mappings = ${requiredUids.size}`);
  console.log(`Missing Supabase identity mappings = ${missingIdentityCount}`);
  console.log(`Existing migrated properties = ${existingPropertyIds.size}`);
  console.log(`Existing migrated saved rows = ${existingSaveKeys.size}`);
  console.log(`Planned property upserts = ${plannedPropertyUpserts}`);
  console.log(`Planned saved upserts = ${plannedSavedUpserts}`);
  printIssueSummary(source.issues);

  const ready = source.issues.length === 0 && missingIdentityCount === 0;
  console.log(`Apply ready = ${ready ? 'YES' : 'NO'}`);

  if (!args.apply) {
    console.log('Remote Supabase data was NOT modified.');
    console.log('Firestore data was NOT modified.');
    console.log(ready ? 'GRIYO_STEP4B3_DRY_RUN_READY' : 'GRIYO_STEP4B3_DRY_RUN_BLOCKED');
    return ready ? 0 : 3;
  }

  if (!args.assignOwnerlessToSoleUser && source.ownerlessSourceCount > 0) {
    throw new Error(
      'Apply blocked: ownerless legacy properties require --assign-ownerless-to-sole-user.',
    );
  }
  if (!ready) {
    throw new Error('Apply blocked by validation or identity-mapping errors.');
  }

  const snapshot = writeSnapshot({ posts: source.posts, saves: source.saves });
  runSupabaseQuery({
    projectRoot,
    sql: buildBackfillSql(source.payload),
    expectedKey: 'griyo_result',
  });

  const after = runSupabaseQuery({
    projectRoot,
    sql: buildRemoteStateSql(),
    expectedKey: 'griyo_state',
  });
  const parity = parityReport(source.payload, after);

  console.log('');
  console.log('========== POST-APPLY PARITY ==========' );
  console.log(`Local source snapshot = ${snapshot}`);
  console.log(`Property parity = ${parity.matchedProperties}/${parity.expectedProperties}`);
  console.log(`Saved parity = ${parity.matchedSaves}/${parity.expectedSaves}`);
  console.log(`Missing properties = ${parity.missingProperties.length}`);
  console.log(`Field mismatch rows = ${parity.fieldMismatches.length}`);
  console.log(`Missing saved rows = ${parity.missingSaves.length}`);
  console.log('Firestore data was NOT modified.');

  if (!parity.ok) {
    for (const mismatch of parity.fieldMismatches.slice(0, 10)) {
      console.log(
        `  mismatch ${hashId(mismatch.firebase_document_id)}: ${mismatch.fields.join(', ')}`,
      );
    }
    console.log('GRIYO_STEP4B3_PARITY_FAILED');
    return 4;
  }

  console.log('GRIYO_STEP4B3_BACKFILL_APPLIED');
  console.log('FIRESTORE_SUPABASE_PROPERTY_PARITY_OK');
  return 0;
}

module.exports = {
  normalizeProperty,
  buildBackfillSql,
  buildRemoteStateSql,
  supabaseQueryCommand,
  parseQueryJson,
  parityReport,
};

if (require.main === module) {
  main()
    .then((code) => {
      process.exitCode = code;
    })
    .catch((error) => {
      console.error(`BACKFILL FAILED: ${error.message}`);
      process.exitCode = 2;
    });
}
