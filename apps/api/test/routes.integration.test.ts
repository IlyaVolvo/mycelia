import assert from "node:assert/strict";
import test from "node:test";

import type { SqlClient } from "../src/db.js";
import { createApp } from "../src/app.js";

const makeMockSql = (): SqlClient => {
  const fn: SqlClient = async (strings, ...values) => {
    const text = strings.join("$");

    if (text.includes("from users u") && text.includes("join group_memberships")) {
      const clerkUserId = values[1]?.toString();
      if (clerkUserId === "clerk-owner") {
        return [
          {
            user_id: "99999999-9999-4999-8999-999999999999",
            role: "owner"
          }
        ];
      }

      if (clerkUserId === "clerk-viewer") {
        return [
          {
            user_id: "88888888-8888-4888-8888-888888888888",
            role: "viewer"
          }
        ];
      }

      return [];
    }

    if (text.includes("insert into users") || text.includes("on conflict (clerk_user_id)")) {
      return [{ id: "44444444-4444-4444-8444-444444444444" }];
    }

    if (text.includes("from system_facet_definitions") && text.includes("where is_active = true")) {
      return [
        {
          key: "altitude_m",
          value_type: "number",
          unit: "meters",
          enum_values: null,
          display_label: "Elevation",
          is_searchable: false,
          validation_json: { type: "number" },
          is_user_editable: false,
          is_active: true
        },
        {
          key: "gps_accuracy_m",
          value_type: "number",
          unit: "meters",
          enum_values: null,
          display_label: "GPS accuracy",
          is_searchable: false,
          validation_json: { type: "number" },
          is_user_editable: false,
          is_active: true
        },
        {
          key: "observed_date",
          value_type: "date",
          unit: null,
          enum_values: null,
          display_label: "Observed date",
          is_searchable: false,
          validation_json: { format: "date" },
          is_user_editable: false,
          is_active: true
        },
        {
          key: "observed_time",
          value_type: "time",
          unit: null,
          enum_values: null,
          display_label: "Observed time",
          is_searchable: false,
          validation_json: { format: "time" },
          is_user_editable: false,
          is_active: true
        },
        {
          key: "searchable_description",
          value_type: "string",
          unit: null,
          enum_values: null,
          display_label: "Description",
          is_searchable: true,
          validation_json: { type: "string" },
          is_user_editable: false,
          is_active: true
        },
        {
          key: "temperature_c",
          value_type: "number",
          unit: "celsius",
          enum_values: null,
          display_label: "Temperature",
          is_searchable: false,
          validation_json: { type: "number" },
          is_user_editable: false,
          is_active: true
        },
        {
          key: "weather_condition",
          value_type: "enum",
          unit: null,
          enum_values: ["sunny", "cloudy", "rain", "snow", "fog", "windy", "unknown"],
          display_label: "Weather",
          is_searchable: false,
          validation_json: { type: "enum" },
          is_user_editable: false,
          is_active: true
        }
      ];
    }

    if (text.includes("select count(*)::int as count")) {
      return [{ count: 0 }];
    }

    if (text.includes("select ip.place_id::text as id")) {
      return [];
    }

    if (text.includes("select id::text, parent_id::text") && text.includes("from taxonomy_nodes")) {
      return [{ id: "22222222-2222-4222-8222-222222222222", parent_id: null }];
    }

    if (text.includes("insert into taxonomy_nodes") && text.includes("returning id::text")) {
      return [{ id: "11111111-1111-4111-8111-111111111111" }];
    }

    if (text.includes("update taxonomy_nodes") && text.includes("returning id::text")) {
      return [{ id: "33333333-3333-4333-8333-333333333333" }];
    }

    if (text.includes("select descendant_id::text as id") && text.includes("from taxonomy_closure")) {
      return [{ id: "33333333-3333-4333-8333-333333333333" }];
    }

    void values;
    return [];
  };

  return fn;
};

test("POST /v1/users/bootstrap returns a bootstrap user for the Clerk identity", async () => {
  const app = await createApp({ sql: makeMockSql(), logger: false });

  const res = await app.inject({
    method: "POST",
    url: "/v1/users/bootstrap",
    headers: {
      "x-clerk-user-id": "new-user"
    },
    payload: {
      displayName: "Ada"
    }
  });

  assert.equal(res.statusCode, 200);
  const body = res.json() as { userId: string };
  assert.equal(body.userId, "44444444-4444-4444-8444-444444444444");

  await app.close();
});

test("POST /v1/groups/:groupId/filters/preview rejects non-members", async () => {
  const app = await createApp({ sql: makeMockSql(), logger: false });

  const res = await app.inject({
    method: "POST",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/filters/preview",
    headers: {
      "x-clerk-user-id": "unknown-user"
    },
    payload: {
      includeNodeIds: [],
      excludeNodeIds: [],
      closureEdges: []
    }
  });

  assert.equal(res.statusCode, 403);
  const body = res.json() as { code: string };
  assert.equal(body.code, "FORBIDDEN");

  await app.close();
});

test("POST /v1/groups/:groupId/filters/preview applies parent-child dedup semantics", async () => {
  const app = await createApp({ sql: makeMockSql(), logger: false });

  const res = await app.inject({
    method: "POST",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/filters/preview",
    headers: {
      "x-clerk-user-id": "clerk-owner"
    },
    payload: {
      includeNodeIds: [
        "11111111-1111-4111-8111-111111111111",
        "22222222-2222-4222-8222-222222222222"
      ],
      excludeNodeIds: [],
      closureEdges: [
        {
          ancestorId: "11111111-1111-4111-8111-111111111111",
          descendantId: "22222222-2222-4222-8222-222222222222"
        }
      ]
    }
  });

  assert.equal(res.statusCode, 200);
  const body = res.json() as {
    normalized: { includeNodeIds: string[] };
    effective: { includeNodeIds: string[] };
  };

  assert.deepEqual(body.normalized.includeNodeIds, ["11111111-1111-4111-8111-111111111111"]);
  assert.deepEqual(
    new Set(body.effective.includeNodeIds),
    new Set(["11111111-1111-4111-8111-111111111111", "22222222-2222-4222-8222-222222222222"])
  );

  await app.close();
});

test("POST /v1/groups/:groupId/taxonomy/nodes rejects viewer membership", async () => {
  const app = await createApp({ sql: makeMockSql(), logger: false });

  const res = await app.inject({
    method: "POST",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/taxonomy/nodes",
    headers: {
      "x-clerk-user-id": "clerk-viewer"
    },
    payload: {
      name: "chanterelle",
      category: "species"
    }
  });

  assert.equal(res.statusCode, 403);
  const body = res.json() as { code: string };
  assert.equal(body.code, "FORBIDDEN");

  await app.close();
});

test("POST /v1/groups/:groupId/taxonomy/nodes creates node for owner membership", async () => {
  const app = await createApp({ sql: makeMockSql(), logger: false });

  const res = await app.inject({
    method: "POST",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/taxonomy/nodes",
    headers: {
      "x-clerk-user-id": "clerk-owner"
    },
    payload: {
      name: "chanterelle",
      category: "species",
      parentId: "22222222-2222-4222-8222-222222222222"
    }
  });

  assert.equal(res.statusCode, 201);
  const body = res.json() as { id: string };
  assert.equal(body.id, "11111111-1111-4111-8111-111111111111");

  await app.close();
});

test("POST /v1/groups/:groupId/taxonomy/nodes persists required facet keys", async () => {
  let requiredFacetKeysPersisted = false;
  const sql: SqlClient = async (strings, ...values) => {
    const text = strings.join("$");

    if (text.includes("from users u") && text.includes("join group_memberships")) {
      return [{ user_id: "99999999-9999-4999-8999-999999999999", role: "owner" }];
    }

    if (text.includes("from system_facet_definitions")) {
      return [{ key: "observed_date" }];
    }

    if (text.includes("insert into taxonomy_nodes")) {
      assert.match(text, /required_facet_keys/);
      assert.ok(values.some((value) => Array.isArray(value) && value.includes("observed_date")));
      requiredFacetKeysPersisted = true;
      return [{ id: "11111111-1111-4111-8111-111111111111" }];
    }

    return [];
  };

  const app = await createApp({ sql, logger: false });
  const res = await app.inject({
    method: "POST",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/taxonomy/nodes",
    headers: {
      "x-clerk-user-id": "clerk-owner"
    },
    payload: {
      name: "dated observation",
      category: "condition",
      requiredFacetKeys: ["observed_date"]
    }
  });

  assert.equal(res.statusCode, 201);
  assert.equal(requiredFacetKeysPersisted, true);
  await app.close();
});

test("PATCH /v1/groups/:groupId/taxonomy/nodes/:nodeId updates node for owner membership", async () => {
  const app = await createApp({ sql: makeMockSql(), logger: false });

  const res = await app.inject({
    method: "PATCH",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/taxonomy/nodes/33333333-3333-4333-8333-333333333333",
    headers: {
      "x-clerk-user-id": "clerk-owner"
    },
    payload: {
      name: "updated"
    }
  });

  assert.equal(res.statusCode, 200);
  const body = res.json() as { id: string };
  assert.equal(body.id, "33333333-3333-4333-8333-333333333333");

  await app.close();
});

test("DELETE /v1/groups/:groupId/taxonomy/nodes/:nodeId deletes node for owner membership", async () => {
  const app = await createApp({ sql: makeMockSql(), logger: false });

  const res = await app.inject({
    method: "DELETE",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/taxonomy/nodes/33333333-3333-4333-8333-333333333333",
    headers: {
      "x-clerk-user-id": "clerk-owner"
    }
  });

  assert.equal(res.statusCode, 204);

  await app.close();
});

test("GET /v1/system/facets/definitions returns active definitions", async () => {
  const app = await createApp({ sql: makeMockSql(), logger: false });

  const res = await app.inject({
    method: "GET",
    url: "/v1/system/facets/definitions"
  });

  assert.equal(res.statusCode, 200);
  const body = res.json() as {
    items: Array<{ key: string; displayLabel: string; searchable: boolean }>;
  };
  assert.deepEqual(body.items.map((item) => item.key), [
    "altitude_m",
    "gps_accuracy_m",
    "observed_date",
    "observed_time",
    "searchable_description",
    "temperature_c",
    "weather_condition"
  ]);
  assert.equal(body.items.find((item) => item.key === "searchable_description")?.searchable, true);

  await app.close();
});

test("GET place facets reports missing required values separately", async () => {
  const sql: SqlClient = async (strings) => {
    const text = strings.join("$");

    if (text.includes("select id::text") && text.includes("from places")) {
      return [{ id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb" }];
    }

    if (text.includes("cross join lateral unnest")) {
      return [{ key: "observed_date" }, { key: "weather_condition" }];
    }

    if (text.includes("from system_facet_definitions d")) {
      return [
        {
          key: "observed_date",
          value_type: "date",
          unit: null,
          display_label: "Observed date",
          is_searchable: false,
          value_json: "2026-11-04",
          captured_at: "2026-11-04T10:11:12Z",
          source: "device"
        },
        {
          key: "weather_condition",
          value_type: "enum",
          unit: null,
          display_label: "Weather",
          is_searchable: false,
          value_json: null,
          captured_at: null,
          source: null
        },
        {
          key: "temperature_c",
          value_type: "number",
          unit: "celsius",
          display_label: "Temperature",
          is_searchable: false,
          value_json: null,
          captured_at: null,
          source: null
        }
      ];
    }

    return [];
  };
  const app = await createApp({ sql, logger: false });
  const res = await app.inject({
    method: "GET",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/places/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/facets"
  });

  assert.equal(res.statusCode, 200);
  const body = res.json() as { missing: string[]; required: string[]; missingRequired: string[] };
  assert.deepEqual(body.missing, ["weather_condition", "temperature_c"]);
  assert.deepEqual(body.required, ["observed_date", "weather_condition"]);
  assert.deepEqual(body.missingRequired, ["weather_condition"]);
  await app.close();
});

test("GET /v1/places/nearby applies optional searchable facet text", async () => {
  let searchPattern: unknown;
  let searchableFacetQuery = false;
  const sql: SqlClient = async (strings, ...values) => {
    const text = strings.join("$");

    if (text.includes("from users u") && text.includes("join group_memberships")) {
      return [{ user_id: "99999999-9999-4999-8999-999999999999", role: "owner" }];
    }

    if (text.includes("from places p") && text.includes("ST_DWithin")) {
      searchableFacetQuery = text.includes("d.is_searchable = true");
      searchPattern = values.find((value) => value === "%lichen%");
    }

    return [];
  };
  const app = await createApp({ sql, logger: false });
  const res = await app.inject({
    method: "GET",
    url: "/v1/places/nearby?groupId=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa&latitude=45&longitude=-122&search=lichen",
    headers: {
      "x-clerk-user-id": "clerk-owner"
    }
  });

  assert.equal(res.statusCode, 200);
  assert.equal(searchableFacetQuery, true);
  assert.equal(searchPattern, "%lichen%");
  await app.close();
});

test("POST system facet capture rejects values that do not match the definition", async () => {
  let valuePersisted = false;
  const sql: SqlClient = async (strings) => {
    const text = strings.join("$");

    if (text.includes("select id::text") && text.includes("from places")) {
      return [{ id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb" }];
    }

    if (text.includes("from system_facet_definitions") && text.includes("where key")) {
      return [{ id: "cccccccc-cccc-4ccc-8ccc-cccccccccccc", value_type: "number", enum_values: null, is_active: true }];
    }

    if (text.includes("insert into place_system_facet_values")) {
      valuePersisted = true;
    }

    return [];
  };
  const app = await createApp({ sql, logger: false });
  const res = await app.inject({
    method: "POST",
    url: "/v1/groups/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/places/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/facets/system-capture",
    payload: {
      items: [{ key: "temperature_c", value: "warm" }]
    }
  });

  assert.equal(res.statusCode, 400);
  assert.equal(valuePersisted, false);
  await app.close();
});
