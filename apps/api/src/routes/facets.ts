import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";

const groupParamsSchema = z.object({
  groupId: z.string().uuid()
});

const placeParamsSchema = groupParamsSchema.extend({
  placeId: z.string().uuid()
});

const captureFacetItemSchema = z.object({
  key: z.string().min(1).max(80),
  value: z.union([z.string(), z.number(), z.boolean(), z.null()]),
  source: z.enum(["device", "server_enrichment", "import"]).default("device")
});

const captureSchema = z.object({
  items: z.array(captureFacetItemSchema).min(1)
});

const isValidFacetValue = (valueType: string, enumValues: unknown, value: unknown) => {
  if (value === null) {
    return true;
  }

  switch (valueType) {
    case "date":
      return typeof value === "string" && z.string().date().safeParse(value).success;
    case "time":
      return typeof value === "string" && /^(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?$/.test(value);
    case "number":
      return typeof value === "number" && Number.isFinite(value);
    case "enum":
      return Array.isArray(enumValues) && enumValues.includes(value);
    case "string":
      return typeof value === "string";
    case "boolean":
      return typeof value === "boolean";
    default:
      return false;
  }
};

const facetsRoute: FastifyPluginAsync = async (app) => {
  app.get("/v1/system/facets/definitions", async () => {
    const rows = (await app.sql`
      select
        key,
        value_type,
        unit,
        enum_values,
        display_label,
        is_searchable,
        validation_json,
        is_user_editable,
        is_active
      from system_facet_definitions
      where is_active = true
      order by key asc
    `) as {
      key: string;
      value_type: string;
      unit: string | null;
      enum_values: unknown;
      display_label: string | null;
      is_searchable: boolean;
      validation_json: unknown;
      is_user_editable: boolean;
      is_active: boolean;
    }[];

    return {
      items: rows.map((row) => ({
        key: row.key,
        valueType: row.value_type,
        unit: row.unit,
        enumValues: row.enum_values,
        displayLabel: row.display_label,
        searchable: row.is_searchable,
        validation: row.validation_json,
        isUserEditable: row.is_user_editable,
        isActive: row.is_active
      }))
    };
  });

  app.get("/v1/groups/:groupId/places/:placeId/facets", async (request) => {
    const params = placeParamsSchema.parse(request.params);

    const placeRows = (await app.sql`
      select id::text
      from places
      where id = ${params.placeId}::uuid
        and group_id = ${params.groupId}::uuid
        and deleted_at is null
    `) as { id: string }[];

    if (placeRows.length === 0) {
      return {
        items: [],
        missing: [],
        required: [],
        missingRequired: []
      };
    }

    const requiredRows = (await app.sql`
      select distinct required.required_key as key
      from place_taxonomy_tags ptt
      join taxonomy_nodes tn on tn.id = ptt.taxonomy_node_id
      cross join lateral unnest(tn.required_facet_keys) as required(required_key)
      where ptt.place_id = ${params.placeId}::uuid
        and ptt.deleted_at is null
        and tn.group_id = ${params.groupId}::uuid
        and tn.deleted_at is null
    `) as { key: string }[];
    const required = requiredRows.map((row) => row.key);

    const rows = (await app.sql`
      select
        d.key,
        d.value_type,
        d.unit,
        d.display_label,
        d.is_searchable,
        v.value_json,
        v.captured_at,
        v.source
      from system_facet_definitions d
      left join place_system_facet_values v
        on v.facet_definition_id = d.id
       and v.place_id = ${params.placeId}::uuid
      where d.is_active = true
      order by d.key asc
    `) as {
      key: string;
      value_type: string;
      unit: string | null;
      display_label: string | null;
      is_searchable: boolean;
      value_json: unknown | null;
      captured_at: string | null;
      source: string | null;
    }[];

    const items = rows
      .filter((row) => row.value_json !== null)
      .map((row) => ({
        key: row.key,
        valueType: row.value_type,
        unit: row.unit,
        displayLabel: row.display_label,
        searchable: row.is_searchable,
        value: row.value_json,
        capturedAt: row.captured_at,
        source: row.source
      }));

    const missing = rows.filter((row) => row.value_json === null).map((row) => row.key);
    const presentKeys = new Set(rows.filter((row) => row.value_json !== null).map((row) => row.key));
    const missingRequired = required.filter((key) => !presentKeys.has(key));

    return {
      items,
      missing,
      required,
      missingRequired
    };
  });

  app.post("/v1/groups/:groupId/places/:placeId/facets/system-capture", async (request, reply) => {
    const params = placeParamsSchema.parse(request.params);
    const body = captureSchema.parse(request.body);

    const placeRows = (await app.sql`
      select id::text
      from places
      where id = ${params.placeId}::uuid
        and group_id = ${params.groupId}::uuid
        and deleted_at is null
    `) as { id: string }[];

    if (placeRows.length === 0) {
      return reply.code(404).send({
        code: "NOT_FOUND",
        message: "Place not found in group"
      });
    }

    const definitionsByKey = new Map<
      string,
      { id: string; value_type: string; enum_values: unknown }
    >();

    for (const item of body.items) {
      if (definitionsByKey.has(item.key)) {
        continue;
      }

      const definitions = (await app.sql`
        select id::text, value_type, enum_values, is_active
        from system_facet_definitions
        where key = ${item.key}
      `) as { id: string; value_type: string; enum_values: unknown; is_active: boolean }[];

      if (definitions.length > 0 && definitions[0].is_active) {
        definitionsByKey.set(item.key, definitions[0]);
      }
    }

    const invalidKeys = Array.from(
      new Set(
        body.items
          .filter((item) => {
            const definition = definitionsByKey.get(item.key);
            return definition && !isValidFacetValue(definition.value_type, definition.enum_values, item.value);
          })
          .map((item) => item.key)
      )
    );

    if (invalidKeys.length > 0) {
      return reply.code(400).send({
        code: "VALIDATION_ERROR",
        message: "Facet values must match their system definition",
        invalidKeys
      });
    }

    for (const item of body.items) {
      const definition = definitionsByKey.get(item.key);
      if (!definition) {
        continue;
      }

      await app.sql`
        insert into place_system_facet_values (
          place_id,
          facet_definition_id,
          value_json,
          captured_at,
          source,
          updated_at
        )
        values (
          ${params.placeId}::uuid,
          ${definition.id}::uuid,
          ${JSON.stringify(item.value)}::jsonb,
          now(),
          ${item.source},
          now()
        )
        on conflict (place_id, facet_definition_id)
        do update set
          value_json = excluded.value_json,
          captured_at = excluded.captured_at,
          source = excluded.source,
          updated_at = now()
      `;
    }

    return reply.code(202).send({
      accepted: true
    });
  });
};

export default facetsRoute;
