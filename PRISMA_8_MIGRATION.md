# Prisma 7 → 8 Migration Plan

## Overview

Prisma 8 introduces a fundamentally new architecture. `prisma generate` is removed
and replaced by `prisma contract emit`, which generates `contract.json` and
`contract.d.ts` files. The ORM reads these contract files to know the data model.

## Key Changes Required

### 1. Package Updates
- `prisma` CLI: 7.10.1 → 8.0.2
- `@prisma/client`: 7.10.1 → (needs 8.x, check npm)
- `@prisma/config`: 7.10.1 → (needs 8.x, check npm)
- `@prisma/adapter-pg`: 7.10.1 → (adapter pattern changed in v8)

### 2. Schema Changes
- Generator provider: `prisma-client-js` → `prisma-client`
- Add `output` path for generated contract files
- Remove `earlyAccess` from prisma.config.ts

### 3. Script Changes
- `prisma generate` → `prisma contract emit`
- Update `install:all` and `typecheck` scripts

### 4. Client Instantiation Changes
- Remove `@prisma/adapter-pg` usage (adapter pattern changed)
- Use direct connection string in PrismaClient constructor
- Update type imports from `@prisma/client` to new contract types

### 5. Code Changes
- Update all `@prisma/client` type imports to use generated contract types
- Update PrismaClient instantiation
- Update `$extends` calls (API may change)
- Update all query methods (API may change)

## Status

This migration is in progress. The `@prisma/adapter-pg` package does not have a v8
release yet, and `@prisma/client` v8 is not yet available on npm. The migration
will be completed when:
1. `@prisma/client` v8 is published
2. `@prisma/adapter-pg` v8 is published (or adapter pattern is finalized)
3. All code changes are tested

## References

- Prisma 8 CLI: `npm view prisma version` → 8.0.2
- Error: `prisma generate` is a Prisma 7 command, not available in Prisma 8
- Replacement: `prisma contract emit`
- Generated files: `contract.json`, `contract.d.ts`
