#!/usr/bin/env bash
set -e

# ============================================================
# PHASE 1: ASK QUESTIONS (nothing is installed or created yet)
# ============================================================

name="$1"
if [ -z "$name" ]; then
  echo "Usage: mkbackend-setup <project-name | .>"
  exit 1
fi

PS3="Enter a number: "

# --- single choice: setup type ---
echo "Choose a setup type:"
select mode in "Simple (Express + dotenv)" "Custom (choose everything)"; do
  [ -n "$mode" ] && break
  echo "Pick a number from the list."
done

if [[ "$mode" == Simple* ]]; then
  simple=1
else
  simple=0
fi

if [ "$simple" = 1 ]; then
  framework="Express"
  database="None"
  picks=""
else
  # --- single choice: framework ---
  echo "Choose a framework:"
  select framework in "Express" "Fastify"; do
    [ -n "$framework" ] && break
    echo "Pick a number from the list."
  done

  # --- single choice: database ---
  echo "Choose a database setup:"
  select database in "PostgreSQL + Prisma 7" "PostgreSQL + Drizzle" "MongoDB + Mongoose" "None"; do
    [ -n "$database" ] && break
    echo "Pick a number from the list."
  done

  # --- multiple choice: extra packages ---
  # The three arrays line up by position: item 1 in each belongs together.
  # To add an option, add one item to ALL THREE arrays at the same position.
  extras=("bcryptjs (password hashing)" "jose (JWT)" "Stripe" "Cloudinary + Multer (uploads)" "CORS + cookie-parser")
  pkgs=("bcryptjs" "jose" "stripe" "cloudinary multer" "cors cookie-parser")
  types=("" "" "" "@types/multer" "@types/cors @types/cookie-parser")

  echo "Extra packages (type numbers separated by spaces, or press Enter to skip):"
  for i in "${!extras[@]}"; do
    echo "  $((i + 1))) ${extras[$i]}"
  done
  read -rp "Your choice: " picks
fi

deps=""
devdeps=""
for n in $picks; do
  if [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le "${#extras[@]}" ]; then
    deps="$deps ${pkgs[$((n - 1))]}"
    devdeps="$devdeps ${types[$((n - 1))]}"
  fi
done

# Fastify uses its own plugins instead of cors / cookie-parser
if [ "$framework" = "Fastify" ]; then
  deps="${deps//cors cookie-parser/@fastify/cors @fastify/cookie}"
  devdeps="${devdeps//@types\/cors @types\/cookie-parser/}"
fi

# ============================================================
# PHASE 2: TURN ANSWERS INTO PACKAGE LISTS
# ============================================================

# zod is installed in Custom mode because normalizeError.ts uses it
if [ "$simple" = 1 ]; then
  base_deps="dotenv"
else
  base_deps="dotenv zod"
fi
base_dev="typescript tsx @types/node @biomejs/biome"

case "$framework" in
  "Express") fw_deps="express"; fw_dev="@types/express" ;;
  "Fastify") fw_deps="fastify"; fw_dev="" ;;
esac

case "$database" in
  "PostgreSQL + Prisma 7") db_deps="@prisma/client@7 @prisma/adapter-pg@7 pg"; db_dev="prisma@7 @types/pg" ;;
  "PostgreSQL + Drizzle")  db_deps="drizzle-orm pg";                          db_dev="drizzle-kit @types/pg" ;;
  "MongoDB + Mongoose")    db_deps="mongoose";                                db_dev="" ;;
  "None")                  db_deps="";                                        db_dev="" ;;
esac

# ============================================================
# PHASE 3: CREATE THE PROJECT
# ============================================================

if [ "$name" != "." ]; then
  mkdir "$name" && cd "$name"
fi

npm init -y
npm pkg set type=module
npm pkg set scripts.dev="tsx watch src/server.ts"

# variables are unquoted on purpose so each package becomes its own argument
# shellcheck disable=SC2086
npm install $base_deps $fw_deps $db_deps $deps
# shellcheck disable=SC2086
npm install -D $base_dev $fw_dev $db_dev $devdeps

npx tsc --init

# ------------------------------------------------------------
# SIMPLE MODE: minimal Express + dotenv, then stop
# ------------------------------------------------------------
if [ "$simple" = 1 ]; then
  mkdir -p src

  cat > src/app.ts << 'EOF'
import express from "express";

const app = express();
app.use(express.json());

app.get("/", (_req, res) => {
  res.json({ ok: true });
});

export default app;
EOF

  cat > src/server.ts << 'EOF'
import "dotenv/config";
import app from "./app.js";

const port = process.env.PORT || 5000;

app.listen(port, () => {
  console.log(`Server is running at http://localhost:${port}`);
});
EOF

  printf 'PORT=5000\n' > .env
  printf 'node_modules\n.env\ndist\n' > .gitignore
  git init

  echo ""
  echo "Done. Simple Express setup."
  echo "Next: npm run dev"
  exit 0
fi

# ------------------------------------------------------------
# folder structure
# ------------------------------------------------------------
mkdir -p src/{routes,modules,middleware,lib,utils,config,db,shared,types}
mkdir -p src/shared/{errors,utils}

# ------------------------------------------------------------
# config (every framework needs these)
# ------------------------------------------------------------
cat > src/config/env.ts << 'EOF'
import dotenv from "dotenv";
import path from "path";

dotenv.config({
  path: path.resolve(process.cwd(), ".env"),
});
EOF

cat > src/config/index.ts << 'EOF'
import "./env.js";

const config = {
  port: process.env.PORT || 5000,
  connecting_string: process.env.DATABASE_URL,
  JWT_SECRET: process.env.JWT_SECRET,
  FRONTEND_URL: process.env.FRONTEND_URL,
};

export default config;
EOF

# ------------------------------------------------------------
# shared error + response types (framework independent)
# ------------------------------------------------------------
cat > src/shared/errors/appError.ts << 'EOF'
export type ErrorCode =
  | "VALIDATION_ERROR"
  | "AUTHENTICATION_ERROR"
  | "AUTHORIZATION_ERROR"
  | "NOT_FOUND"
  | "CONFLICT"
  | "DATABASE_ERROR"
  | "RATE_LIMIT_ERROR"
  | "INTERNAL_SERVER_ERROR"
  | "BAD_REQUEST";

export class AppError extends Error {
  public readonly statusCode: number;
  public readonly code: ErrorCode;
  public readonly details?: unknown;

  constructor(
    statusCode: number,
    message: string,
    code: ErrorCode = "INTERNAL_SERVER_ERROR",
    details?: unknown,
  ) {
    super(message);
    this.name = "AppError";
    this.statusCode = statusCode;
    this.code = code;
    this.details = details;
    Object.setPrototypeOf(this, new.target.prototype);
  }
}

export function createAppError(
  statusCode: number,
  message: string,
  code?: ErrorCode,
  details?: unknown,
): AppError {
  return new AppError(
    statusCode,
    message,
    code ?? inferCode(statusCode),
    details,
  );
}

function inferCode(statusCode: number): ErrorCode {
  switch (statusCode) {
    case 400:
      return "BAD_REQUEST";
    case 401:
      return "AUTHENTICATION_ERROR";
    case 403:
      return "AUTHORIZATION_ERROR";
    case 404:
      return "NOT_FOUND";
    case 409:
      return "CONFLICT";
    case 429:
      return "RATE_LIMIT_ERROR";
    default:
      return statusCode >= 500 ? "INTERNAL_SERVER_ERROR" : "BAD_REQUEST";
  }
}

export const AppErrors = {
  badRequest: (message: string, details?: unknown) =>
    createAppError(400, message, "BAD_REQUEST", details),

  validation: (message: string, details?: unknown) =>
    createAppError(400, message, "VALIDATION_ERROR", details),

  unauthorized: (message = "Please login ") =>
    createAppError(401, message, "AUTHENTICATION_ERROR"),

  forbidden: (message = "You don't have permission to perform this action") =>
    createAppError(403, message, "AUTHORIZATION_ERROR"),

  notFound: (resource = "data") =>
    createAppError(404, `${resource} Not found`, "NOT_FOUND"),

  conflict: (message: string, details?: unknown) =>
    createAppError(409, message, "CONFLICT", details),

  database: (message = "Data storing failed", details?: unknown) =>
    createAppError(500, message, "DATABASE_ERROR", details),

  tooManyRequests: (message = "Too many request. Try again later.") =>
    createAppError(429, message, "RATE_LIMIT_ERROR"),

  internal: (message = "Internal server error") =>
    createAppError(500, message, "INTERNAL_SERVER_ERROR"),
};
EOF

cat > src/shared/errors/normalizeError.ts << 'EOF'
import { ZodError } from "zod";
import { AppError, type ErrorCode } from "./appError.js";

export interface NormalizedError {
  statusCode: number;
  code: ErrorCode;
  message: string;
  details?: unknown;
}

function formatZodDetails(error: ZodError): Record<string, string[]> {
  const details: Record<string, string[]> = {};

  for (const issue of error.issues) {
    const path = issue.path.length > 0 ? issue.path.join(".") : "_root";
    if (!details[path]) details[path] = [];
    details[path].push(issue.message);
  }
  return details;
}

export function normalizeError(err: unknown): NormalizedError {
  if (err instanceof AppError) {
    return {
      statusCode: err.statusCode,
      code: err.code,
      message: err.message,
      details: err.details,
    };
  }

  if (err instanceof ZodError) {
    return {
      statusCode: 400,
      code: "VALIDATION_ERROR",
      message: "Invalid user input",
      details: formatZodDetails(err),
    };
  }

  /*
   if (err instanceof Prisma.PrismaClientKnownRequestError) {
     return normalizePrismaError(err);
   }

   if (err instanceof Prisma.PrismaClientValidationError) {
     return normalizePrismaValidationError(err);
   }
   */

  if (err instanceof SyntaxError && err.message.includes("JSON")) {
    return {
      statusCode: 400,
      code: "VALIDATION_ERROR",
      message: "The requested information is not in the correct JSON format.",
    };
  }

  if (err instanceof Error) {
    return {
      statusCode: 500,
      code: "INTERNAL_SERVER_ERROR",
      message: "Internal server error",
      details:
        process.env.NODE_ENV === "development"
          ? { name: err.name, stack: err.stack }
          : undefined,
    };
  }

  return {
    statusCode: 500,
    code: "INTERNAL_SERVER_ERROR",
    message: "Internal server error",
  };
}
EOF

cat > src/shared/utils/apiInterface.ts << 'EOF'
import type { ErrorCode } from "../errors/appError.js";

export interface ApiSuccessResponse<T> {
  success: true;
  message: string;
  data: T;
  meta?: Record<string, unknown>;
}

export interface ApiErrorResponse {
  success: false;
  message: string;
  error: {
    code: ErrorCode;
    details?: unknown;
  };
}
EOF

# ------------------------------------------------------------
# framework specific files
# ------------------------------------------------------------
case "$framework" in

  "Express")
    # optional cors / cookie-parser wiring, built from what the user picked
    app_imports=""
    app_uses=""
    case " $deps " in
      *" cors "*)
        app_imports+='import cors from "cors";'$'\n'
        app_uses+='app.use(cors({ origin: process.env.FRONTEND_URL, credentials: true }));'$'\n'
        ;;
    esac
    case " $deps " in
      *" cookie-parser "*)
        app_imports+='import cookieParser from "cookie-parser";'$'\n'
        app_uses+='app.use(cookieParser());'$'\n'
        ;;
    esac

    # NOTE: this heredoc is NOT quoted, so the two variables above get filled in.
    # Do not put $ or backticks in this file's code.
    cat > src/app.ts << EOF
import express from "express";
${app_imports}import routeNotFoundHandler from "./middleware/routeNotFound.js";
import { errorHandler } from "./middleware/globalError.js";

const app = express();
${app_uses}app.use(express.json());

app.get("/", (_req, res) => {
  res.json({ ok: true });
});

app.use(routeNotFoundHandler);
app.use(errorHandler);

export default app;
EOF

    cat > src/server.ts << 'EOF'
import app from "./app.js";
import config from "./config/index.js";

const main = async () => {
  app.listen(config.port, () => {
    console.log(`Server is running at http://localhost:${config.port}`);
  });
};

main();
EOF

    cat > src/middleware/asyncHandler.ts << 'EOF'
import type { RequestHandler } from "express";

export function asyncHandler(handler: RequestHandler): RequestHandler {
  return (req, res, next) => {
    Promise.resolve()
      .then(() => handler(req, res, next))
      .catch(next);
  };
}
EOF

    cat > src/shared/utils/sendErrors.ts << 'EOF'
import type { Response } from "express";
import type { ErrorCode } from "../errors/appError.js";
import type { ApiErrorResponse } from "./apiInterface.js";

export function sendError(
  res: Response,
  statusCode: number,
  code: ErrorCode,
  message: string,
  details?: unknown,
): Response {
  const body: ApiErrorResponse = {
    success: false,
    message,
    error: { code, ...(details !== undefined && { details }) },
  };
  return res.status(statusCode).json(body);
}
EOF

    cat > src/shared/utils/sendResponse.ts << 'EOF'
import type { Response } from "express";
import type { ApiSuccessResponse } from "./apiInterface.js";

export function sendSuccess<T>(
  res: Response,
  data: T,
  message: string,
  statusCode = 200,
  meta?: Record<string, unknown>,
): Response {
  const body: ApiSuccessResponse<T> = { success: true, message, data };
  if (meta) body.meta = meta;
  return res.status(statusCode).json(body);
}
EOF

    cat > src/middleware/globalError.ts << 'EOF'
import type { NextFunction, Request, Response } from "express";
import { sendError } from "../shared/utils/sendErrors.js";
import { normalizeError } from "../shared/errors/normalizeError.js";

export function errorHandler(
  err: unknown,
  _req: Request,
  res: Response,
  _next: NextFunction,
): Response {
  const normalized = normalizeError(err);

  if (normalized.statusCode >= 500) {
    console.error(
      "[Server error]",
      normalized.code,
      normalized.message,
      normalized.details,
      err,
    );
  }

  return sendError(
    res,
    normalized.statusCode,
    normalized.code,
    normalized.message,
    normalized.details,
  );
}
EOF

    cat > src/middleware/routeNotFound.ts << 'EOF'
import type { NextFunction, Request, Response } from "express";
import { AppErrors } from "../shared/errors/appError.js";

const routeNotFoundHandler = (
  req: Request,
  res: Response,
  next: NextFunction,
): void => {
  void req;
  void res;
  next(AppErrors.notFound("Route"));
};

export default routeNotFoundHandler;
EOF
    ;;

  "Fastify")
    cat > src/app.ts << 'EOF'
import Fastify from "fastify";
import { normalizeError } from "./shared/errors/normalizeError.js";

const app = Fastify({ logger: true });

app.get("/", async () => ({ ok: true }));

app.setNotFoundHandler((_req, reply) => {
  reply.status(404).send({
    success: false,
    message: "Route Not found",
    error: { code: "NOT_FOUND" },
  });
});

app.setErrorHandler((err, _req, reply) => {
  const normalized = normalizeError(err);
  reply.status(normalized.statusCode).send({
    success: false,
    message: normalized.message,
    error: { code: normalized.code, details: normalized.details },
  });
});

export default app;
EOF

    cat > src/server.ts << 'EOF'
import app from "./app.js";
import config from "./config/index.js";

const main = async () => {
  await app.listen({ port: Number(config.port), host: "0.0.0.0" });
};

main();
EOF
    ;;
esac

# ------------------------------------------------------------
# database specific files
# ------------------------------------------------------------
case "$database" in

  "PostgreSQL + Prisma 7")
    mkdir -p prisma

    cat > prisma/schema.prisma << 'EOF'
generator client {
  provider = "prisma-client"
  output   = "../src/generated/prisma"
}

datasource db {
  provider = "postgresql"
}
EOF

    cat > prisma.config.ts << 'EOF'
import "dotenv/config";
import { defineConfig, env } from "prisma/config";

export default defineConfig({
  schema: "prisma/schema.prisma",
  migrations: { path: "prisma/migrations" },
  datasource: { url: env("DATABASE_URL") },
});
EOF

    cat > src/db/prisma.ts << 'EOF'
import { PrismaPg } from "@prisma/adapter-pg";
import { PrismaClient } from "../generated/prisma/client.js";
import config from "../config/index.js";

const adapter = new PrismaPg({ connectionString: config.connecting_string! });

export const prisma = new PrismaClient({ adapter });
EOF
    ;;

  "PostgreSQL + Drizzle")
    cat > drizzle.config.ts << 'EOF'
import "dotenv/config";
import { defineConfig } from "drizzle-kit";

export default defineConfig({
  out: "./drizzle",
  schema: "./src/db/schema.ts",
  dialect: "postgresql",
  dbCredentials: { url: process.env.DATABASE_URL! },
});
EOF

    touch src/db/schema.ts

    cat > src/db/index.ts << 'EOF'
import { drizzle } from "drizzle-orm/node-postgres";
import config from "../config/index.js";

export const db = drizzle(config.connecting_string!);
EOF
    ;;

  "MongoDB + Mongoose")
    cat > src/db/connect.ts << 'EOF'
import mongoose from "mongoose";
import config from "../config/index.js";

export async function connectDB() {
  await mongoose.connect(config.connecting_string!);
}
EOF

    # make server.ts call connectDB() before starting
    # (-i.bak works on Git Bash, Linux and macOS)
    sed -i.bak '2a import { connectDB } from "./db/connect.js";' src/server.ts
    sed -i.bak 's/^const main = async () => {$/&\n  await connectDB();/' src/server.ts
    rm -f src/server.ts.bak
    ;;
esac

# ------------------------------------------------------------
# .env and .gitignore
# ------------------------------------------------------------
printf 'PORT=5000\nFRONTEND_URL=""\n' > .env

if [ "$database" != "None" ]; then
  echo 'DATABASE_URL=""' >> .env
fi

case " $deps " in *" jose "*)       echo 'JWT_SECRET=""' >> .env ;; esac
case " $deps " in *" stripe "*)     echo 'STRIPE_SECRET_KEY=""' >> .env ;; esac
case " $deps " in *" cloudinary "*) echo 'CLOUDINARY_URL=""' >> .env ;; esac

printf 'node_modules\n.env\ndist\n' > .gitignore
if [ "$database" = "PostgreSQL + Prisma 7" ]; then
  echo 'src/generated' >> .gitignore
fi

git init

echo ""
echo "Done. Setup: $framework + $database"
echo "Next: fill in .env, then run: npm run dev"