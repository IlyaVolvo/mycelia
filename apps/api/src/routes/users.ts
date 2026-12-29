import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";

import { ensureUserForClerk, getClerkUserId } from "../auth.js";

const bootstrapUserSchema = z
  .object({
    displayName: z.string().trim().min(1).max(120).optional()
  })
  .default({});

const usersRoute: FastifyPluginAsync = async (app) => {
  app.post("/v1/users/bootstrap", async (request, reply) => {
    const clerkUserId = getClerkUserId(request.headers);
    if (!clerkUserId) {
      return reply.code(401).send({
        code: "UNAUTHORIZED",
        message: "Missing Clerk identity header"
      });
    }

    const body = bootstrapUserSchema.parse(request.body ?? {});
    const userId = await ensureUserForClerk(app, clerkUserId, body.displayName ?? null);

    if (!userId) {
      return reply.code(500).send({
        code: "INTERNAL_ERROR",
        message: "Unable to bootstrap user record"
      });
    }

    return { userId };
  });
};

export default usersRoute;
