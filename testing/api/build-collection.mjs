// Builds agrisense.postman_collection.json, the API contract tests run by Newman.
//
//   node testing/api/build-collection.mjs
//
// The collection is generated rather than hand-edited so the rights matrix (every endpoint x every
// role) stays complete and readable. The generated file is committed and can be imported into
// Postman as is. Requirement IDs (EF-.., RG-.., ISO-..) in folder and request names link each check
// to testing/TRACEABILITY.md.
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const OUT = fileURLToPath(new URL('./agrisense.postman_collection.json', import.meta.url));

// ---------------------------------------------------------------------------------------------
// Small helpers to write requests and their test scripts.

const ROLES = ['anon', 'farmer', 'agronomist', 'admin'];

/** Lines of JavaScript run after the response (Postman "Tests"). */
const status = (code) => `pm.test('status is ${code}', () => pm.response.to.have.status(${code}));`;
const statusIn = (codes) =>
  `pm.test('status is one of ${codes.join('/')}', () => pm.expect([${codes.join(',')}]).to.include(pm.response.code));`;
const fast = (ms = 1500) =>
  `pm.test('answers in under ${ms} ms', () => pm.expect(pm.response.responseTime).to.be.below(${ms}));`;
const json = 'const body = pm.response.json();';
const save = (name, expr) => `pm.collectionVariables.set('${name}', ${expr});`;
const detailIs = (text) =>
  `pm.test('error explains: ${text}', () => pm.expect(JSON.stringify(pm.response.json())).to.include(${JSON.stringify(text)}));`;

function request(name, method, path, opts = {}) {
  const header = [];
  if (opts.as && opts.as !== 'anon') {
    header.push({ key: 'Authorization', value: `Bearer {{token_${opts.as}}}` });
  }
  for (const [key, value] of Object.entries(opts.headers ?? {})) {
    header.push({ key, value });
  }
  let body;
  if (opts.json !== undefined) {
    header.push({ key: 'Content-Type', value: 'application/json' });
    body = { mode: 'raw', raw: JSON.stringify(opts.json, null, 2) };
  } else if (opts.form) {
    body = {
      mode: 'formdata',
      formdata: Object.entries(opts.form).map(([key, value]) =>
        typeof value === 'object' ? { key, type: 'file', src: value.file } : { key, type: 'text', value: String(value) },
      ),
    };
  }
  const event = [];
  if (opts.pre) {
    event.push({ listen: 'prerequest', script: { type: 'text/javascript', exec: [].concat(opts.pre) } });
  }
  event.push({ listen: 'test', script: { type: 'text/javascript', exec: [].concat(opts.tests ?? []) } });
  return {
    name,
    event,
    request: {
      method,
      header,
      ...(body ? { body } : {}),
      url: `{{baseUrl}}${path}`,
      description: opts.description ?? '',
    },
  };
}

const folder = (name, description, item) => ({ name, description, item });

// JSON Schemas for the response-structure checks (ISO 6.1 / 6.3: the contract the two clients use).
const SUBMISSION_SCHEMA = {
  type: 'object',
  required: [
    'id', 'farmer', 'farmer_name', 'crop', 'crop_name', 'region', 'region_name', 'image', 'description',
    'latitude', 'longitude', 'status', 'prediction_error', 'diagnosis', 'verified_label', 'submitted_at',
    'updated_at', 'closed_at',
  ],
  properties: {
    id: { type: 'integer' },
    farmer: { type: 'integer' },
    crop: { type: 'integer' },
    region: { type: ['integer', 'null'] },
    image: { type: 'string' },
    status: { enum: ['submitted', 'diagnosed', 'reviewed', 'closed'] },
    diagnosis: { type: ['object', 'null'] },
    verified_label: { type: ['string', 'null'] },
  },
};
const PAGE_SCHEMA = {
  type: 'object',
  required: ['count', 'next', 'previous', 'results'],
  properties: { count: { type: 'integer' }, results: { type: 'array' } },
};
const DIAGNOSIS_SCHEMA = {
  type: 'object',
  required: ['predicted_class', 'confidence', 'scores', 'model_version', 'advice', 'correction'],
  properties: {
    predicted_class: { enum: ['Healthy', 'Powdery', 'Rust'] },
    confidence: { type: 'number', minimum: 0, maximum: 1 },
    scores: { type: 'object' },
  },
};
const matchesSchema = (label, schema, expr = 'pm.response.json()') =>
  `pm.test('${label} matches the contract', () => { const ajv = new (require('ajv'))({ allErrors: true }); const ok = ajv.validate(${JSON.stringify(schema)}, ${expr}); pm.expect(ok, ajv.errorsText()).to.be.true; });`;

// ---------------------------------------------------------------------------------------------
// 0. Setup: sign in every test account with the mobile (Bearer) flow and look up reference ids.

const ACCOUNTS = {
  farmer: ['e2e_farmer', 'E2e-Farmer-Pass-2026'],
  other: ['e2e_other_farmer', 'E2e-Other-Pass-2026'],
  agronomist: ['e2e_agronomist', 'E2e-Agronomist-Pass-2026'],
  admin: ['e2e_admin', 'E2e-Admin-Pass-2026'],
};

const setup = folder('00 Setup', 'Signs in the four test accounts and reads the reference data ids.', [
  ...Object.entries(ACCOUNTS).map(([role, [identifier, password]]) =>
    request(`Sign in ${role} (Bearer)`, 'POST', '/api/auth/token/', {
      json: { identifier, password },
      tests: [
        status(200),
        json,
        `pm.test('returns an access and a refresh token', () => { pm.expect(body.access).to.be.a('string'); pm.expect(body.refresh).to.be.a('string'); });`,
        `pm.test('the user is ${identifier}', () => pm.expect(body.user.username).to.eql('${identifier}'));`,
        save(`token_${role}`, 'body.access'),
        save(`refresh_${role}`, 'body.refresh'),
        save(`user_id_${role}`, 'body.user.id'),
      ],
    }),
  ),
  request('Crops (look up ids)', 'GET', '/api/crops/', {
    as: 'farmer',
    tests: [
      status(200),
      json,
      `const bean = body.find((c) => c.name === 'Bean'); const tomato = body.find((c) => c.name === 'Tomato');`,
      `pm.test('seeded crops are present', () => { pm.expect(bean).to.be.an('object'); pm.expect(tomato).to.be.an('object'); });`,
      save('bean_id', 'bean.id'),
      save('tomato_id', 'tomato.id'),
    ],
  }),
  request('Regions (look up ids)', 'GET', '/api/regions/', {
    as: 'farmer',
    tests: [status(200), json, `const nabeul = body.find((r) => r.name === 'Nabeul');`, save('region_id', 'nabeul.id')],
  }),
  request('Diseases (look up ids)', 'GET', '/api/diseases/', {
    as: 'farmer',
    tests: [
      status(200),
      json,
      `pm.test('EF-02.2 the diseases are exactly the model classes', () => pm.expect(body.map((d) => d.name)).to.eql(['Healthy', 'Powdery', 'Rust']));`,
      save('rust_id', "body.find((d) => d.name === 'Rust').id"),
      save('powdery_id', "body.find((d) => d.name === 'Powdery').id"),
    ],
  }),
]);

// ---------------------------------------------------------------------------------------------
// 1. Authentication (EF-01).

const auth = folder('01 Authentication (EF-01)', 'Sign-in, tokens, refresh rotation, sign-up rules.', [
  request('EF-01.2 wrong password is refused', 'POST', '/api/auth/token/', {
    json: { identifier: 'e2e_farmer', password: 'not-the-password' },
    tests: [status(401), `pm.test('no token is returned', () => pm.expect(pm.response.json().access).to.be.undefined);`],
  }),
  request('EF-01.1 sign in with the email instead of the username', 'POST', '/api/auth/token/', {
    json: { identifier: 'e2e_farmer@example.com', password: 'E2e-Farmer-Pass-2026' },
    tests: [status(200), `pm.test('same user', () => pm.expect(pm.response.json().user.username).to.eql('e2e_farmer'));`],
  }),
  request('EF-01.1 /me returns the signed-in user', 'GET', '/api/auth/me/', {
    as: 'agronomist',
    tests: [
      status(200),
      json,
      `pm.test('role and username', () => { pm.expect(body.username).to.eql('e2e_agronomist'); pm.expect(body.role).to.eql('agronomist'); });`,
      `pm.test('the password hash is never exposed', () => pm.expect(body).to.not.have.property('password'));`,
    ],
  }),
  request('EF-01.5 an invalid Bearer token is refused', 'GET', '/api/auth/me/', {
    headers: { Authorization: 'Bearer not-a-real-token' },
    tests: [status(401)],
  }),
  request('EF-01.6 refresh returns a new token pair', 'POST', '/api/auth/token/refresh/', {
    json: { refresh: '{{refresh_other}}' },
    tests: [
      status(200),
      json,
      `pm.test('a new refresh token, different from the old one', () => pm.expect(body.refresh).to.not.eql(pm.collectionVariables.get('refresh_other')));`,
      save('old_refresh_other', "pm.collectionVariables.get('refresh_other')"),
      save('refresh_other', 'body.refresh'),
      save('token_other', 'body.access'),
    ],
  }),
  request('EF-01.6 the old refresh token no longer works (rotation)', 'POST', '/api/auth/token/refresh/', {
    json: { refresh: '{{old_refresh_other}}' },
    tests: [status(401)],
  }),
  request('EF-01.3 sign-up cannot create an admin', 'POST', '/api/auth/token/register/', {
    json: {
      username: 'api_wannabe_admin_{{$timestamp}}',
      email: 'api_admin_{{$timestamp}}@example.com',
      first_name: 'Mallory',
      password: 'Api-Signup-Pass-2026',
      role: 'admin',
    },
    tests: [status(400), detailIs('farmer accounts only')],
  }),
  request('EF-01.3 sign-up creates a farmer and signs them in', 'POST', '/api/auth/token/register/', {
    json: {
      username: 'api_new_farmer_{{$timestamp}}',
      email: 'api_new_{{$timestamp}}@example.com',
      first_name: 'Nadia',
      password: 'Api-Signup-Pass-2026',
    },
    tests: [
      status(201),
      json,
      `pm.test('the new account is a farmer', () => pm.expect(body.user.role).to.eql('farmer'));`,
      `pm.test('tokens are returned', () => pm.expect(body.access).to.be.a('string'));`,
    ],
  }),
  request('EF-01.3 a short password is refused at sign-up', 'POST', '/api/auth/token/register/', {
    json: { username: 'api_weak_{{$timestamp}}', email: 'weak_{{$timestamp}}@example.com', first_name: 'W', password: 'short' },
    tests: [status(400), `pm.test('the error is on the password field', () => pm.expect(pm.response.json()).to.have.property('password'));`],
  }),
]);

// ---------------------------------------------------------------------------------------------
// 2. Rights matrix (EF-01.12, ISO 6.6): every protected endpoint x every role.

// [label, method, path, body, { anon, farmer, agronomist, admin }]
const MATRIX = [
  ['current user', 'GET', '/api/auth/me/', null, { anon: 401, farmer: 200, agronomist: 200, admin: 200 }],
  ['list crops', 'GET', '/api/crops/', null, { anon: 401, farmer: 200, agronomist: 200, admin: 200 }],
  ['add a crop', 'POST', '/api/crops/', { name: 'API matrix crop {{$timestamp}}' }, { anon: 401, farmer: 403, agronomist: 403, admin: 201 }],
  ['change a crop', 'PATCH', '/api/crops/{{tomato_id}}/', { category: 'Vegetable' }, { anon: 401, farmer: 403, agronomist: 403, admin: 200 }],
  ['add a region', 'POST', '/api/regions/', { name: 'API matrix region {{$timestamp}}', country: 'Tunisia' }, { anon: 401, farmer: 403, agronomist: 403, admin: 201 }],
  ['list submissions', 'GET', '/api/submissions/', null, { anon: 401, farmer: 200, agronomist: 200, admin: 200 }],
  // Permission is checked before validation: the farmer reaches validation (400, no image).
  ['submit a photo', 'POST', '/api/submissions/', { crop: 1 }, { anon: 401, farmer: 400, agronomist: 403, admin: 403 }],
  ['dashboard stats', 'GET', '/api/stats/', null, { anon: 401, farmer: 403, agronomist: 200, admin: 200 }],
  ['map points', 'GET', '/api/map/', null, { anon: 401, farmer: 403, agronomist: 200, admin: 200 }],
  ['model performance', 'GET', '/api/model-performance/', null, { anon: 401, farmer: 403, agronomist: 200, admin: 200 }],
  ['training-set export', 'GET', '/api/training-set/', null, { anon: 401, farmer: 403, agronomist: 200, admin: 200 }],
  ['audit log', 'GET', '/api/audit-log/', null, { anon: 401, farmer: 403, agronomist: 403, admin: 200 }],
  ['user list', 'GET', '/api/users/', null, { anon: 401, farmer: 403, agronomist: 403, admin: 200 }],
  ['change a user', 'PATCH', '/api/users/{{user_id_other}}/', { is_active: true }, { anon: 401, farmer: 403, agronomist: 403, admin: 200 }],
];

const rights = folder(
  '02 Rights per role (EF-01.12, ISO 6.6)',
  'Every protected endpoint called as a signed-out visitor, a farmer, an agronomist and an admin. 401 = not signed in, 403 = signed in without the right.',
  MATRIX.flatMap(([label, method, path, body, expected]) =>
    ROLES.map((role) =>
      request(`${method} ${label} as ${role} → ${expected[role]}`, method, path, {
        as: role,
        ...(body ? { json: body } : {}),
        tests: [status(expected[role])],
      }),
    ),
  ),
);

// ---------------------------------------------------------------------------------------------
// 3. Reference data CRUD (EF-02.1, EF-02.4, RG-07).

const reference = folder('03 Reference data CRUD (EF-02, RG-07)', 'Create, read, update and delete crops, regions and diseases.', [
  request('Create a crop', 'POST', '/api/crops/', {
    as: 'admin',
    json: { name: 'API Olive {{$timestamp}}', category: 'Tree' },
    tests: [status(201), json, `pm.test('id and fields', () => { pm.expect(body.id).to.be.a('number'); pm.expect(body.category).to.eql('Tree'); });`, save('crop_id', 'body.id'), save('crop_name', 'body.name')],
  }),
  request('A crop name must be unique', 'POST', '/api/crops/', {
    as: 'admin',
    json: { name: '{{crop_name}}' },
    tests: [status(400), `pm.test('the error is on name', () => pm.expect(pm.response.json()).to.have.property('name'));`],
  }),
  request('A crop needs a name', 'POST', '/api/crops/', { as: 'admin', json: { category: 'Tree' }, tests: [status(400)] }),
  request('Read the crop', 'GET', '/api/crops/{{crop_id}}/', {
    as: 'farmer',
    tests: [status(200), `pm.test('same crop', () => pm.expect(pm.response.json().name).to.eql(pm.collectionVariables.get('crop_name')));`],
  }),
  request('Replace the crop (PUT)', 'PUT', '/api/crops/{{crop_id}}/', {
    as: 'admin',
    json: { name: '{{crop_name}} tree', category: 'Fruit tree' },
    tests: [status(200), `pm.test('both fields changed', () => { const b = pm.response.json(); pm.expect(b.name).to.match(/ tree$/); pm.expect(b.category).to.eql('Fruit tree'); });`],
  }),
  request('Update one field (PATCH)', 'PATCH', '/api/crops/{{crop_id}}/', {
    as: 'admin',
    json: { category: 'Olive tree' },
    tests: [status(200), `pm.test('category changed, name kept', () => { const b = pm.response.json(); pm.expect(b.category).to.eql('Olive tree'); pm.expect(b.name).to.match(/ tree$/); });`],
  }),
  request('Create a disease linked to two crops (N-N)', 'POST', '/api/diseases/', {
    as: 'admin',
    json: { name: 'API Blight {{$timestamp}}', advice: 'Remove the affected leaves.', crops: ['{{bean_id}}', '{{crop_id}}'] },
    pre: [
      // Ids must be numbers in the JSON body, not strings: patch the raw body before sending.
      `const raw = JSON.parse(pm.request.body.raw); raw.crops = raw.crops.map((v) => Number(pm.variables.replaceIn(v))); pm.request.body.raw = JSON.stringify(raw);`,
    ],
    tests: [status(201), json, `pm.test('linked to both crops', () => pm.expect(body.crops.length).to.eql(2));`, save('disease_id', 'body.id')],
  }),
  request('Unlink one crop from the disease', 'PATCH', '/api/diseases/{{disease_id}}/', {
    as: 'admin',
    json: { crops: [] },
    pre: [`pm.request.body.raw = JSON.stringify({ crops: [Number(pm.collectionVariables.get('bean_id'))] });`],
    tests: [status(200), `pm.test('only Bean is left', () => pm.expect(pm.response.json().crops).to.eql([Number(pm.collectionVariables.get('bean_id'))]));`],
  }),
  request('Delete the disease', 'DELETE', '/api/diseases/{{disease_id}}/', { as: 'admin', tests: [status(204)] }),
  request('Delete the crop', 'DELETE', '/api/crops/{{crop_id}}/', { as: 'admin', tests: [status(204)] }),
  request('The deleted crop is gone', 'GET', '/api/crops/{{crop_id}}/', { as: 'admin', tests: [status(404)] }),
  request('RG-07 a crop used by submissions cannot be deleted', 'DELETE', '/api/crops/{{bean_id}}/', {
    as: 'admin',
    tests: [status(409), `pm.test('error code in_use', () => pm.expect(pm.response.json().detail).to.include('still used'));`],
  }),
  request('RG-07 a region used by submissions cannot be deleted', 'DELETE', '/api/regions/{{region_id}}/', {
    as: 'admin',
    tests: [status(409)],
  }),
  request('RG-07 Bean still exists', 'GET', '/api/crops/{{bean_id}}/', { as: 'farmer', tests: [status(200)] }),
]);

// ---------------------------------------------------------------------------------------------
// 4. Submissions: upload, rule 5, the background diagnosis, rule 1 (EF-02.3, EF-03.4, RG-01, RG-05).

const POLL = [
  // Re-runs this request (max 60 times, 1 s apart) until the worker has diagnosed the photo.
  json,
  `const tries = Number(pm.collectionVariables.get('poll_tries') || 0) + 1;`,
  `pm.collectionVariables.set('poll_tries', tries);`,
  `if (body.status === 'submitted' && !body.prediction_error && tries < 60) {`,
  `  pm.execution.setNextRequest(pm.info.requestName);`,
  `} else {`,
  `  pm.collectionVariables.set('poll_tries', 0);`,
  `  pm.test('EF-03.4 the worker diagnosed the photo with the real model', () => pm.expect(body.status).to.eql('diagnosed'));`,
  `  ${matchesSchema('the diagnosis', DIAGNOSIS_SCHEMA, 'body.diagnosis')}`,
  `  pm.test('the confidence is the top score', () => pm.expect(body.diagnosis.confidence).to.eql(Math.max(...Object.values(body.diagnosis.scores))));`,
  `}`,
];

const submissions = folder('04 Submissions and rule 5 (EF-02.3, EF-03.4, RG-01, RG-05)', 'Upload, validation, background diagnosis, privacy.', [
  request('Upload a leaf photo (multipart)', 'POST', '/api/submissions/', {
    as: 'farmer',
    form: { crop: '{{bean_id}}', region: '{{region_id}}', description: 'API workflow case {{$timestamp}}', latitude: '36.456100', longitude: '10.737600', image: { file: 'leaf.png' } },
    tests: [
      status(201),
      json,
      matchesSchema('the new submission', SUBMISSION_SCHEMA),
      `pm.test('EF-03.4 it returns before the model runs (status submitted)', () => pm.expect(body.status).to.eql('submitted'));`,
      `pm.test('the farmer is the signed-in user', () => pm.expect(body.farmer).to.eql(Number(pm.collectionVariables.get('user_id_farmer'))));`,
      `pm.test('the photo URL is the permission-checked one, never /media/', () => { pm.expect(body.image).to.include('/api/submissions/' + body.id + '/image/'); pm.expect(body.image).to.not.include('/media/'); });`,
      save('submission_id', 'body.id'),
    ],
  }),
  request('Wait for the diagnosis (polls)', 'GET', '/api/submissions/{{submission_id}}/', {
    as: 'farmer',
    pre: [`if (Number(pm.collectionVariables.get('poll_tries') || 0) > 0) { setTimeout(() => {}, 1000); }`],
    tests: POLL,
  }),
  request('The owner can download the photo', 'GET', '/api/submissions/{{submission_id}}/image/', {
    as: 'farmer',
    tests: [status(200), `pm.test('served as an image', () => pm.expect(pm.response.headers.get('Content-Type')).to.match(/^image\\//));`],
  }),
  request('RG-05 a text file named .png is refused', 'POST', '/api/submissions/', {
    as: 'farmer',
    form: { crop: '{{bean_id}}', image: { file: 'not-an-image.png' } },
    tests: [status(400), `pm.test('the error is on image', () => pm.expect(pm.response.json()).to.have.property('image'));`],
  }),
  request('RG-05 a photo over 5 MB is refused', 'POST', '/api/submissions/', {
    as: 'farmer',
    form: { crop: '{{bean_id}}', image: { file: 'generated/too-big.png' } },
    tests: [status(400), detailIs('5 MB')],
  }),
  request('A photo is required', 'POST', '/api/submissions/', {
    as: 'farmer',
    form: { crop: '{{bean_id}}' },
    tests: [status(400), `pm.test('the error is on image', () => pm.expect(pm.response.json()).to.have.property('image'));`],
  }),
  request('Latitude without longitude is refused', 'POST', '/api/submissions/', {
    as: 'farmer',
    form: { crop: '{{bean_id}}', latitude: '36.4', image: { file: 'leaf.png' } },
    tests: [status(400), `pm.test('the error is on latitude', () => pm.expect(pm.response.json()).to.have.property('latitude'));`],
  }),
  request('Latitude out of range is refused', 'POST', '/api/submissions/', {
    as: 'farmer',
    form: { crop: '{{bean_id}}', latitude: '120', longitude: '10', image: { file: 'leaf.png' } },
    tests: [status(400)],
  }),
  request('RG-01 another farmer cannot read the submission (404, not 403)', 'GET', '/api/submissions/{{submission_id}}/', {
    as: 'other',
    tests: [status(404)],
  }),
  request('RG-01 another farmer cannot download its photo', 'GET', '/api/submissions/{{submission_id}}/image/', {
    as: 'other',
    tests: [status(404)],
  }),
  request('RG-01 a farmer only lists their own submissions', 'GET', '/api/submissions/', {
    as: 'farmer',
    tests: [
      status(200),
      json,
      matchesSchema('the page', PAGE_SCHEMA),
      `pm.test('every result belongs to the farmer', () => body.results.forEach((s) => pm.expect(s.farmer).to.eql(Number(pm.collectionVariables.get('user_id_farmer')))));`,
    ],
  }),
  request('Staff see every farmer’s submissions', 'GET', '/api/submissions/?ordering=submitted_at', {
    as: 'agronomist',
    tests: [status(200), `pm.test('several farmers appear', () => pm.expect(new Set(pm.response.json().results.map((s) => s.farmer)).size).to.be.above(1));`],
  }),
]);

// ---------------------------------------------------------------------------------------------
// 5. Edit window (RG-08): the seeded "api" pending submissions stay "submitted" for the run.

const editWindow = folder('05 Edit and delete while pending (EF-02.5, RG-08)', 'The seeded pending submissions are never queued for the model.', [
  request('Find the pending submissions', 'GET', '/api/submissions/?search=pending&status=submitted', {
    as: 'farmer',
    tests: [
      status(200),
      json,
      `const edit = body.results.find((s) => s.description === 'E2E pending edit api'); const del = body.results.find((s) => s.description === 'E2E pending delete api');`,
      `pm.test('both seeded cases are found', () => { pm.expect(edit).to.be.an('object'); pm.expect(del).to.be.an('object'); });`,
      save('pending_edit_id', 'edit.id'),
      save('pending_delete_id', 'del.id'),
    ],
  }),
  request('RG-08 the owner edits a pending submission', 'PATCH', '/api/submissions/{{pending_edit_id}}/', {
    as: 'farmer',
    json: { description: 'Edited through the API', region: null },
    pre: [`pm.request.body.raw = JSON.stringify({ description: 'Edited through the API', crop: Number(pm.collectionVariables.get('tomato_id')), region: null });`],
    tests: [status(200), json, `pm.test('the changes are saved', () => { pm.expect(body.description).to.eql('Edited through the API'); pm.expect(body.crop_name).to.eql('Tomato'); });`, `pm.test('still submitted', () => pm.expect(body.status).to.eql('submitted'));`],
  }),
  request('Read-only fields are ignored (status, farmer)', 'PATCH', '/api/submissions/{{pending_edit_id}}/', {
    as: 'farmer',
    json: { status: 'closed', farmer: 1 },
    tests: [status(200), json, `pm.test('status and owner unchanged', () => { pm.expect(body.status).to.eql('submitted'); pm.expect(body.farmer).to.eql(Number(pm.collectionVariables.get('user_id_farmer'))); });`],
  }),
  request('RG-08 an agronomist cannot edit it (403)', 'PATCH', '/api/submissions/{{pending_edit_id}}/', {
    as: 'agronomist',
    json: { description: 'x' },
    tests: [status(403)],
  }),
  request('RG-01 another farmer cannot edit it (404)', 'PATCH', '/api/submissions/{{pending_edit_id}}/', {
    as: 'other',
    json: { description: 'x' },
    tests: [status(404)],
  }),
  request('RG-08 a diagnosed submission can no longer be edited', 'PATCH', '/api/submissions/{{submission_id}}/', {
    as: 'farmer',
    json: { description: 'too late' },
    tests: [status(400), detailIs('waiting for the model')],
  }),
  request('RG-08 a diagnosed submission can no longer be deleted by its farmer', 'DELETE', '/api/submissions/{{submission_id}}/', {
    as: 'farmer',
    tests: [status(400)],
  }),
  request('RG-08 the owner deletes a pending submission', 'DELETE', '/api/submissions/{{pending_delete_id}}/', {
    as: 'farmer',
    tests: [status(204)],
  }),
  request('The deleted submission is gone', 'GET', '/api/submissions/{{pending_delete_id}}/', { as: 'farmer', tests: [status(404)] }),
]);

// ---------------------------------------------------------------------------------------------
// 6. Workflow and chat (EF-03, EF-08, RG-02, RG-03, RG-04).

const workflow = folder('06 Workflow, review and chat (EF-03, EF-08, RG-02/03/04)', 'From diagnosed to closed, with the conversation.', [
  request('EF-08.1 the farmer asks a question', 'POST', '/api/submissions/{{submission_id}}/messages/', {
    as: 'farmer',
    json: { body: '  Should I spray today?  ' },
    tests: [status(201), json, `pm.test('the text is trimmed and attributed', () => { pm.expect(body.body).to.eql('Should I spray today?'); pm.expect(body.sender_role).to.eql('farmer'); });`, save('first_message_id', 'body.id')],
  }),
  request('EF-08.1 the agronomist answers', 'POST', '/api/submissions/{{submission_id}}/messages/', {
    as: 'agronomist',
    json: { body: 'Wait until the leaves are dry.' },
    tests: [status(201), save('second_message_id', 'pm.response.json().id')],
  }),
  request('EF-08.4 the thread, oldest first', 'GET', '/api/submissions/{{submission_id}}/messages/', {
    as: 'farmer',
    tests: [status(200), `pm.test('both messages in order', () => pm.expect(pm.response.json().map((m) => m.body)).to.eql(['Should I spray today?', 'Wait until the leaves are dry.']));`],
  }),
  request('EF-08.4 ?after= returns only newer messages', 'GET', '/api/submissions/{{submission_id}}/messages/?after={{first_message_id}}', {
    as: 'farmer',
    tests: [status(200), `pm.test('only the answer', () => pm.expect(pm.response.json().map((m) => m.id)).to.eql([Number(pm.collectionVariables.get('second_message_id'))]));`],
  }),
  request('EF-08.3 ?after= must be a number', 'GET', '/api/submissions/{{submission_id}}/messages/?after=abc', { as: 'farmer', tests: [status(400)] }),
  request('EF-08.3 an empty message is refused', 'POST', '/api/submissions/{{submission_id}}/messages/', { as: 'farmer', json: { body: '   ' }, tests: [status(400)] }),
  request('EF-08.3 a message over 2000 characters is refused', 'POST', '/api/submissions/{{submission_id}}/messages/', {
    as: 'farmer',
    json: { body: 'x'.repeat(2001) },
    tests: [status(400)],
  }),
  request('EF-08.2 another farmer cannot read the thread', 'GET', '/api/submissions/{{submission_id}}/messages/', { as: 'other', tests: [status(404)] }),
  request('RG-02 a farmer cannot review', 'POST', '/api/submissions/{{submission_id}}/review/', {
    as: 'farmer',
    json: { corrected_class: 0 },
    pre: [`pm.request.body.raw = JSON.stringify({ corrected_class: Number(pm.collectionVariables.get('powdery_id')) });`],
    tests: [status(403)],
  }),
  request('EF-03.3 a farmer cannot re-run the model', 'POST', '/api/submissions/{{submission_id}}/prediction/', { as: 'farmer', tests: [status(403)] }),
  request('RG-04 a diagnosed case cannot be closed before review', 'POST', '/api/submissions/{{submission_id}}/close/', {
    as: 'agronomist',
    tests: [status(400), detailIs('cannot move to closed')],
  }),
  request('RG-02 the agronomist corrects the diagnosis', 'POST', '/api/submissions/{{submission_id}}/review/', {
    as: 'agronomist',
    json: { corrected_class: 0, notes: 'White coating, not rust.' },
    pre: [`pm.request.body.raw = JSON.stringify({ corrected_class: Number(pm.collectionVariables.get('powdery_id')), notes: '  White coating, not rust.  ' });`],
    tests: [
      status(200),
      json,
      `pm.test('RG-04 status advanced to reviewed', () => pm.expect(body.status).to.eql('reviewed'));`,
      `pm.test('the verified label is Powdery', () => pm.expect(body.verified_label).to.eql('Powdery'));`,
      `pm.test('the correction names the agronomist and trims the notes', () => { const c = body.diagnosis.correction; pm.expect(c.agronomist_name).to.eql('e2e_agronomist'); pm.expect(c.notes).to.eql('White coating, not rust.'); });`,
    ],
  }),
  request('RG-03 a second review of the same case is refused', 'POST', '/api/submissions/{{submission_id}}/review/', {
    as: 'admin',
    json: { corrected_class: 0 },
    pre: [`pm.request.body.raw = JSON.stringify({ corrected_class: Number(pm.collectionVariables.get('rust_id')) });`],
    tests: [status(400)],
  }),
  request('A review needs an existing disease', 'POST', '/api/submissions/{{submission_id}}/review/', {
    as: 'agronomist',
    json: { corrected_class: 999999 },
    tests: [status(400)],
  }),
  request('RG-04 the reviewed case is closed', 'POST', '/api/submissions/{{submission_id}}/close/', {
    as: 'agronomist',
    tests: [status(200), json, `pm.test('closed with a date', () => { pm.expect(body.status).to.eql('closed'); pm.expect(body.closed_at).to.be.a('string'); });`],
  }),
  request('RG-04 a closed case cannot be closed again', 'POST', '/api/submissions/{{submission_id}}/close/', { as: 'agronomist', tests: [status(400)] }),
  request('EF-08.3 a closed case’s chat is read-only', 'POST', '/api/submissions/{{submission_id}}/messages/', {
    as: 'agronomist',
    json: { body: 'After closing' },
    tests: [status(400)],
  }),
  request('EF-09.1 the closed case is in the training-set export', 'GET', '/api/training-set/', {
    as: 'agronomist',
    tests: [
      status(200),
      `pm.test('CSV with the expected header', () => { pm.expect(pm.response.headers.get('Content-Type')).to.include('text/csv'); pm.expect(pm.response.text().split('\\n')[0].trim()).to.eql('submission_id,image_url,crop,verified_label,predicted_class,confidence,model_version,closed_at'); });`,
      `pm.test('our case is exported with its verified label', () => pm.expect(pm.response.text()).to.match(new RegExp('^' + pm.collectionVariables.get('submission_id') + ',.*,Bean,Powdery,', 'm')));`,
    ],
  }),
]);

// ---------------------------------------------------------------------------------------------
// 7. Search, filters, ordering, pagination (EF-05).

const search = folder('07 Search, filters, ordering, pagination (EF-05)', 'On the submission list, as an agronomist (who sees every case).', [
  request('EF-05.3 pagination: 20 per page with a next link', 'GET', '/api/submissions/', {
    as: 'agronomist',
    tests: [status(200), json, matchesSchema('the page', PAGE_SCHEMA), `pm.test('20 results and more pages', () => { pm.expect(body.results.length).to.eql(20); pm.expect(body.count).to.be.above(20); pm.expect(body.next).to.include('page=2'); });`, fast()],
  }),
  request('EF-05.3 page 2 continues the list', 'GET', '/api/submissions/?page=2', {
    as: 'agronomist',
    tests: [status(200), `pm.test('has a previous link', () => pm.expect(pm.response.json().previous).to.be.a('string'));`],
  }),
  request('EF-05.3 a page past the end is a 404', 'GET', '/api/submissions/?page=999', { as: 'agronomist', tests: [status(404)] }),
  request('EF-05.3 free-text search on the description', 'GET', '/api/submissions/?search=API bulk case 07', {
    as: 'agronomist',
    tests: [status(200), `pm.test('exactly the matching case', () => { const r = pm.response.json().results; pm.expect(r.length).to.eql(1); pm.expect(r[0].description).to.eql('API bulk case 07'); });`],
  }),
  request('EF-05.3 search on the farmer’s username', 'GET', '/api/submissions/?search=e2e_other_farmer', {
    as: 'agronomist',
    tests: [status(200), `pm.test('only that farmer', () => pm.response.json().results.forEach((s) => pm.expect(s.farmer_name).to.eql('e2e_other_farmer')));`],
  }),
  request('EF-05.1 filter by status', 'GET', '/api/submissions/?status=closed', {
    as: 'agronomist',
    tests: [status(200), `pm.test('only closed cases', () => { const r = pm.response.json().results; pm.expect(r.length).to.be.above(0); r.forEach((s) => pm.expect(s.status).to.eql('closed')); });`],
  }),
  request('EF-05.1 an unknown status is refused', 'GET', '/api/submissions/?status=lost', { as: 'agronomist', tests: [status(400)] }),
  request('EF-05.3 ordering: newest first', 'GET', '/api/submissions/?ordering=-submitted_at', {
    as: 'agronomist',
    tests: [status(200), `pm.test('dates go down', () => { const d = pm.response.json().results.map((s) => s.submitted_at); pm.expect(d).to.eql([...d].sort().reverse()); });`],
  }),
  request('EF-05.3 ordering: oldest first', 'GET', '/api/submissions/?ordering=submitted_at', {
    as: 'agronomist',
    tests: [status(200), `pm.test('dates go up', () => { const d = pm.response.json().results.map((s) => s.submitted_at); pm.expect(d).to.eql([...d].sort()); });`],
  }),
  request('EF-04.2 a date range in the future matches nothing', 'GET', '/api/submissions/?submitted_after=2999-01-01', {
    as: 'agronomist',
    tests: [status(200), `pm.test('empty', () => pm.expect(pm.response.json().count).to.eql(0));`],
  }),
]);

// ---------------------------------------------------------------------------------------------
// 8. Dashboard, map, model performance, audit, users (EF-04, EF-06, EF-01.10).

const staff = folder('08 Dashboard, audit and users (EF-04, EF-06, EF-01.10)', 'Response structure of the staff endpoints.', [
  request('EF-04.1 stats structure', 'GET', '/api/stats/', {
    as: 'agronomist',
    tests: [
      status(200),
      json,
      `pm.test('has every indicator', () => pm.expect(body).to.include.all.keys('total', 'by_status', 'by_crop', 'by_label', 'trend', 'reviewed', 'model_agreement', 'average_confidence'));`,
      `pm.test('status counts add up to the total', () => pm.expect(Object.values(body.by_status).reduce((a, b) => a + b, 0)).to.eql(body.total));`,
      fast(),
    ],
  }),
  request('EF-04.2 stats honour the filters', 'GET', '/api/stats/?submitted_after=2999-01-01', {
    as: 'agronomist',
    tests: [status(200), `pm.test('nothing in the future', () => pm.expect(pm.response.json().total).to.eql(0));`],
  }),
  request('EF-04.3 map points', 'GET', '/api/map/', {
    as: 'agronomist',
    tests: [status(200), json, `pm.test('structure', () => pm.expect(body).to.include.all.keys('points', 'total', 'truncated'));`, `pm.test('our located case is on the map with its verified label', () => { const p = body.points.find((x) => x.id === Number(pm.collectionVariables.get('submission_id'))); pm.expect(p.label).to.eql('Powdery'); pm.expect(p.verified).to.be.true; });`],
  }),
  request('EF-04.3 model performance', 'GET', '/api/model-performance/', {
    as: 'agronomist',
    tests: [status(200), json, `pm.test('confusion matrix is classes x classes', () => { pm.expect(body.matrix.length).to.eql(body.classes.length); body.matrix.forEach((row) => pm.expect(row.length).to.eql(body.classes.length)); });`, `pm.test('at least one reviewed case', () => pm.expect(body.reviewed).to.be.above(0));`],
  }),
  request('EF-06.1 the audit log records the review, with its actor', 'GET', '/api/audit-log/?content_type__model=submission&search=submission%20%23{{submission_id}}', {
    as: 'admin',
    tests: [status(200), json, `pm.test('entries name who acted', () => { pm.expect(body.results.length).to.be.above(0); pm.expect(body.results.map((e) => e.actor)).to.include('e2e_agronomist'); });`],
  }),
  request('EF-01.10 users can be filtered by role', 'GET', '/api/users/?role=agronomist', {
    as: 'admin',
    tests: [status(200), `pm.test('only agronomists', () => pm.response.json().results.forEach((u) => pm.expect(u.role).to.eql('agronomist')));`],
  }),
  request('EF-01.10 an admin cannot demote themselves', 'PATCH', '/api/users/{{user_id_admin}}/', {
    as: 'admin',
    json: { role: 'farmer' },
    tests: [status(400), detailIs('your own admin access')],
  }),
  request('EF-01.10 an admin promotes another user', 'PATCH', '/api/users/{{user_id_other}}/', {
    as: 'admin',
    json: { role: 'agronomist' },
    tests: [status(200), `pm.test('role changed', () => pm.expect(pm.response.json().role).to.eql('agronomist'));`],
  }),
  request('EF-01.10 ... and back', 'PATCH', '/api/users/{{user_id_other}}/', {
    as: 'admin',
    json: { role: 'farmer' },
    tests: [status(200)],
  }),
  request('EF-01.10 the username cannot be changed', 'PATCH', '/api/users/{{user_id_other}}/', {
    as: 'admin',
    json: { username: 'renamed' },
    tests: [status(200), `pm.test('username unchanged', () => pm.expect(pm.response.json().username).to.eql('e2e_other_farmer'));`],
  }),
]);

// ---------------------------------------------------------------------------------------------
// 9. Web sign-in with cookies and CSRF (EF-01.4, ISO 6.3: the second client of the same API).
// Runs after every Bearer request: Newman keeps cookies, and a cookie session would otherwise
// apply to the later requests.

// pm.cookies only holds the cookies of the current response; the jar holds the session's. Django
// rotates the CSRF token at sign-in, so it is read from the jar just before each write.
const CSRF_FROM_JAR = [
  `const jar = pm.cookies.jar(); const url = pm.variables.replaceIn('{{baseUrl}}');`,
  `jar.get(url, 'csrftoken', (error, token) => { pm.request.headers.upsert({ key: 'X-CSRFToken', value: token }); });`,
];

const cookies = folder('09 Web client: cookies and CSRF (EF-01.4, ISO 6.3)', 'The dashboard’s sign-in flow on the same API.', [
  request('Get a CSRF cookie', 'GET', '/api/auth/csrf/', { tests: [status(200), `pm.test('csrftoken cookie set', () => pm.expect(pm.cookies.has('csrftoken')).to.be.true);`] }),
  request('Cookie sign-in', 'POST', '/api/auth/login/', {
    json: { identifier: 'e2e_farmer', password: 'E2e-Farmer-Pass-2026' },
    tests: [
      status(200),
      `pm.test('tokens are HttpOnly cookies, not in the body', () => { pm.expect(pm.response.json().access).to.be.undefined; const c = pm.response.headers.filter((h) => h.key.toLowerCase() === 'set-cookie').map((h) => h.value).join(' | '); pm.expect(c).to.match(/access=[^;]+;.*HttpOnly/i); });`,
    ],
  }),
  request('/me works with the cookie alone', 'GET', '/api/auth/me/', {
    tests: [status(200), `pm.test('farmer session', () => pm.expect(pm.response.json().username).to.eql('e2e_farmer'));`],
  }),
  request('A cookie write without the CSRF header is refused', 'POST', '/api/submissions/{{pending_edit_id}}/messages/', {
    json: { body: 'no csrf' },
    tests: [status(403), detailIs('CSRF')],
  }),
  request('The same write with the CSRF header is accepted', 'POST', '/api/submissions/{{pending_edit_id}}/messages/', {
    json: { body: 'with csrf' },
    pre: CSRF_FROM_JAR,
    tests: [status(201)],
  }),
  request('Cookie sign-out', 'POST', '/api/auth/logout/', {
    pre: CSRF_FROM_JAR,
    tests: [statusIn([200, 204])],
  }),
  request('After sign-out, /me is refused', 'GET', '/api/auth/me/', { tests: [status(401)] }),
  request('EF-01.6 Bearer sign-out revokes the refresh token', 'POST', '/api/auth/token/logout/', {
    json: { refresh: '{{refresh_other}}' },
    tests: [status(204)],
  }),
  request('EF-01.6 the revoked refresh token no longer works', 'POST', '/api/auth/token/refresh/', {
    json: { refresh: '{{refresh_other}}' },
    tests: [status(401)],
  }),
]);

// ---------------------------------------------------------------------------------------------
// 10. The OpenAPI schema documents every path this collection calls (ISO 6.3 contract).

const collectionPaths = new Set();
for (const group of [setup, auth, rights, reference, submissions, editWindow, workflow, search, staff, cookies]) {
  for (const item of group.item) {
    const path = item.request.url.replace('{{baseUrl}}', '').split('?')[0];
    collectionPaths.add(path.replace(/\{\{[a-z_]+\}\}/g, '{id}'));
  }
}

const schema = folder('10 OpenAPI contract (ISO 6.3)', 'The published schema must describe every path the clients use.', [
  request('The schema is valid OpenAPI 3 and lists every path tested here', 'GET', '/api/schema/?format=json', {
    as: 'admin',
    tests: [
      status(200),
      json,
      `pm.test('OpenAPI 3', () => pm.expect(body.openapi).to.match(/^3\\./));`,
      `const documented = Object.keys(body.paths).map((p) => p.replace(/\\{[^}]+\\}/g, '{id}'));`,
      `const used = ${JSON.stringify([...collectionPaths].sort())};`,
      `pm.test('every path used by the clients is documented', () => pm.expect(used.filter((p) => !documented.includes(p))).to.eql([]));`,
    ],
  }),
]);

// ---------------------------------------------------------------------------------------------

const collection = {
  info: {
    name: 'AgriSense API contract tests',
    description:
      'API contract tests for AgriSense (ISO 25010 testing project). Generated by testing/api/build-collection.mjs; run with testing/run.sh api. Requirement IDs refer to testing/TRACEABILITY.md.',
    schema: 'https://schema.getpostman.com/json/collection/v2.1.0/collection.json',
  },
  variable: [{ key: 'baseUrl', value: 'http://127.0.0.1:8200' }],
  item: [setup, auth, rights, reference, submissions, editWindow, workflow, search, staff, cookies, schema],
};

writeFileSync(OUT, `${JSON.stringify(collection, null, 2)}\n`);
const count = collection.item.reduce((n, f) => n + f.item.length, 0);
console.log(`Wrote ${OUT}: ${collection.item.length} folders, ${count} requests.`);
