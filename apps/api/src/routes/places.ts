import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";

import { ensureUserForClerk, getClerkUserId, isMutationRole, resolveGroupMembership } from "../auth.js";

const createGroupSchema = z.object({
  name: z.string().min(2).max(80),
  createdByUserId: z.string().uuid().optional()
});

const createPlaceSchema = z.object({
  groupId: z.string().uuid(),
  createdByUserId: z.string().uuid().optional(),
  name: z.string().min(1).max(120),
  description: z.string().max(4000).optional(),
  observedDate: z.string().date().optional(),
  sourceType: z.enum(["gps", "tap", "exif", "import"]).default("tap"),
  latitude: z.number().gte(-90).lte(90),
  longitude: z.number().gte(-180).lte(180)
});

const getNearbySchema = z.object({
  groupId: z.string().uuid(),
  latitude: z.coerce.number().gte(-90).lte(90),
  longitude: z.coerce.number().gte(-180).lte(180),
  radiusMeters: z.coerce.number().int().positive().max(10000).default(1000),
  search: z.string().trim().min(1).max(200).optional()
});

const placesRoute: FastifyPluginAsync = async (app) => {
  app.post("/v1/groups", async (request, reply) => {
    const clerkUserId = getClerkUserId(request.headers);
    if (!clerkUserId) {
      return reply.code(401).send({
        code: "UNAUTHORIZED",
        message: "Missing Clerk identity header"
      });
    }

    const body = createGroupSchema.parse(request.body);
    const userId = body.createdByUserId ?? (await ensureUserForClerk(app, clerkUserId, null));

    if (!userId) {
      return reply.code(401).send({
        code: "UNAUTHORIZED",
        message: "User identity could not be resolved"
      });
    }

    const created = (await app.sql`
      insert into groups (name, created_by_user_id)
      values (${body.name}, ${userId}::uuid)
      returning id::text
    `) as { id: string }[];

    const groupId = created[0].id;

    await app.sql`
      insert into group_memberships (group_id, user_id, role)
      values (${groupId}::uuid, ${userId}::uuid, 'owner')
      on conflict do nothing
    `;

    return reply.code(201).send({ id: groupId });
  });

  app.post("/v1/places", async (request, reply) => {
    const body = createPlaceSchema.parse(request.body);
    const membership = await resolveGroupMembership(app, body.groupId, request.headers["x-clerk-user-id"]);

    if (!membership || !isMutationRole(membership.role)) {
      return reply.code(403).send({
        code: "FORBIDDEN",
        message: "Insufficient role to create a place"
      });
    }

    const createdByUserId = membership.userId;

    const inserted = (await app.sql`
      insert into places (
        group_id,
        name,
        description,
        observed_date,
        latitude,
        longitude,
        source_type,
        created_by_user_id
      )
      values (
        ${body.groupId}::uuid,
        ${body.name},
        ${body.description ?? null},
        ${body.observedDate ?? null}::date,
        ${body.latitude},
        ${body.longitude},
        ${body.sourceType},
        ${createdByUserId}::uuid
      )
      returning id::text
    `) as { id: string }[];

    return reply.code(201).send({ id: inserted[0].id });
  });

  app.get("/v1/places/nearby", async (request, reply) => {
    const query = getNearbySchema.parse(request.query);
    const membership = await resolveGroupMembership(app, query.groupId, request.headers["x-clerk-user-id"]);

    if (!membership) {
      return reply.code(403).send({
        code: "FORBIDDEN",
        message: "User is not a group member"
      });
    }

    const rows = (await app.sql`
      select
        p.id::text,
        p.name,
        p.description,
        p.latitude,
        p.longitude,
        p.source_type,
        p.observed_date::text,
        ST_Distance(
          p.geom,
          ST_SetSRID(ST_MakePoint(${query.longitude}, ${query.latitude}), 4326)::geography
        ) as distance_meters
      from places p
      where p.group_id = ${query.groupId}::uuid
        and p.deleted_at is null
        and ST_DWithin(
          p.geom,
          ST_SetSRID(ST_MakePoint(${query.longitude}, ${query.latitude}), 4326)::geography,
          ${query.radiusMeters}
        )
        and (
          ${query.search ?? null}::text is null
          or p.name ilike ${query.search ? `%${query.search}%` : null}
          or p.description ilike ${query.search ? `%${query.search}%` : null}
          or exists (
            select 1
            from place_system_facet_values v
            join system_facet_definitions d on d.id = v.facet_definition_id
            where v.place_id = p.id
              and d.is_active = true
              and d.is_searchable = true
              and lower(v.search_text) like lower(${query.search ? `%${query.search}%` : null})
          )
        )
      order by distance_meters asc
      limit 300
    `) as
      {
        id: string;
        name: string;
        description: string | null;
        latitude: number;
        longitude: number;
        source_type: string;
        observed_date: string | null;
        distance_meters: number;
      }[]
      ;

    return { items: rows };
  });
};

export default placesRoute;
