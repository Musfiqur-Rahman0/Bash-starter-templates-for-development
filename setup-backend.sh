#!/usr/bin/env bash
set -e

name="$1"
if [ -z "$name" ]; then
  echo "Usage: mkbackend-setup <project-name | .>"
  exit 1
fi

if [ "$name" != "." ]; then
  mkdir "$name" && cd "$name"
fi


# installing all the dependencies and initializing the project
npm init -y
npm pkg set type=module
npm pkg set scripts.dev="tsx watch src/server.ts"

npm install \
  @prisma/adapter-pg@7 @prisma/client@7 bcryptjs cookie-parser cors dotenv express pg zod
npm install -D \
  @biomejs/biome @types/cookie-parser @types/cors @types/pg prisma@7 typescript tsx @types/node @types/express
npx tsc --init

# creating the folder structure
mkdir -p src/{routes,modules,middleware,lib,utils,config,db,shared,types}
mkdir -p src/shared/{errors,utils}
touch src/{app,server}.ts
touch src/config/{env,index}.ts

# initializing the app and exporting it
cat > src/app.ts << 'EOF'
import express from "express";
import routeNotFoundHandler from "./middleware/routeNotFound.js";
import { errorHandler } from "./middleware/globalError.js";

const app = express();
app.use(express.json());

app.get("/", (_req, res) => {
  res.json({ ok: true });
});

app.use(routeNotFoundHandler);
app.use(errorHandler);

export default app;
EOF

# running the server from env port or default 5000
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

# configuring env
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

touch src/middleware/asyncHandler.ts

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

touch src/shared/errors/{appError,normalizeError}.ts
touch src/shared/utils/{sendErrors,sendResponse,apiInterface}.ts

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

touch  src/middleware/{globalError,routeNotFound}.ts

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


printf 'PORT=5000\nDATABASE_URL=""\nJWT_SECRET=""\nFRONTEND_URL=""\n' > .env
printf 'node_modules\n.env\ndist\n' > .gitignore

git init