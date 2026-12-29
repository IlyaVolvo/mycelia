import type { FastifyInstance } from "fastify";

export type GroupMembershipRole = "owner" | "editor" | "viewer";

export type GroupMembership = {
  userId: string;
  role: GroupMembershipRole;
};

export const getClerkUserId = (
  headersOrValue: Record<string, string | string[] | undefined> | string | string[] | undefined
): string | null => {
  const value = Array.isArray(headersOrValue)
    ? headersOrValue[0]
    : typeof headersOrValue === "string"
      ? headersOrValue
      : headersOrValue?.["x-clerk-user-id"];

  const clerkUserId = Array.isArray(value)
    ? value[0]?.toString()
    : value?.toString();

  if (!clerkUserId) {
    return null;
  }

  const trimmed = clerkUserId.trim();
  return trimmed.length > 0 ? trimmed : null;
};

export const isMutationRole = (role: GroupMembershipRole) => role === "owner" || role === "editor";

export const ensureUserForClerk = async (
  app: FastifyInstance,
  clerkUserId: string,
  displayName?: string | null
): Promise<string | null> => {
  const existingRows = (await app.sql`
    select id::text as user_id
    from users
    where clerk_user_id = ${clerkUserId}
    limit 1
  `) as Array<{ user_id?: string; id?: string }>;

  if (existingRows.length > 0) {
    return existingRows[0].user_id ?? existingRows[0].id ?? null;
  }

  const inserted = (await app.sql`
    insert into users (clerk_user_id, display_name)
    values (${clerkUserId}, ${displayName ?? null})
    on conflict (clerk_user_id) do update
      set display_name = coalesce(excluded.display_name, users.display_name),
          updated_at = now()
    returning id::text as user_id
  `) as Array<{ user_id?: string; id?: string }>;

  return inserted[0]?.user_id ?? inserted[0]?.id ?? null;
};

export const resolveGroupMembership = async (
  app: FastifyInstance,
  groupId: string,
  clerkUserIdHeader: unknown
): Promise<GroupMembership | null> => {
  const clerkUserId = getClerkUserId(clerkUserIdHeader as
    | Record<string, string | string[] | undefined>
    | string
    | string[]
    | undefined
  );

  if (!clerkUserId) {
    return null;
  }

  const rows = (await app.sql`
    select
      u.id::text as user_id,
      gm.role::text as role
    from users u
    join group_memberships gm on gm.user_id = u.id
    where gm.group_id = ${groupId}::uuid
      and u.clerk_user_id = ${clerkUserId}
    limit 1
  `) as { user_id: string; role: GroupMembershipRole }[];

  if (rows.length === 0) {
    return null;
  }

  return {
    userId: rows[0].user_id,
    role: rows[0].role
  };
};
